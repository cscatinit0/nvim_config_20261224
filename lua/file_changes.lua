-- Creates, renames, moves, copies and deletes files after the project tree was edited.
-- Loaded by lua/tree_file.lua, when you save the tree.
-- Deleted files go to the Recycle Bin, or to the trash on Linux.
--
-- plan() compares the lines with the files, and changes nothing. apply() makes the changes.
-- Moved files first go to a temporary folder in the project, so two files can swap their names.
-- When a step fails, all steps before it are undone. Files in the trash stay there.

local Result = require("result")
local Utils = require("utils")

local FOLDER_MODE = 493   -- 0755
local FILE_MODE = 420     -- 0644
local MAX_ENV = 20000     -- the longest text Windows can pass on is 32767
local FileChanges = {}

---@param path string
---@return boolean
local function exists(path)
  local result = vim.uv.fs_lstat(path) ~= nil

  return result
end

---@param path string
---@return integer
local function depth(path)
  local result = select(2, path:gsub("/", ""))

  return result
end

-- ==================== Plan ====================

-- Can a file have this name?
---@param name string
---@return Result # value: string, the name
local function checkName(name)
  local result
  local problem
  for part in (name:gsub("/$", "") .. "/"):gmatch("([^/]*)/") do
    if part == "" or part == "." or part == ".." then
      problem = "is not a name"
    elseif part:find("%c") then
      problem = "has a special character"
    elseif Utils.IS_WINDOWS and part:find('[<>:"|?*\\]') then
      problem = 'has one of these characters: < > : " | ? * \\'
    elseif Utils.IS_WINDOWS and part:find("[. ]$") then
      problem = "ends with a dot or a space"
    end
    if problem then
      break
    end
  end
  if problem then
    result = Result.failure(Result.ErrorCode.InvalidInput, problem)
  else
    result = Result.success(name, "The name can be used.")
  end

  return result
end

-- Find the folder and the path of one line. "state" has what is known from the lines above it.
---@param line table
---@param state table
---@return Result # value: table, the line
local function placeLine(line, state)
  local result
  local file = state.known[line.id]
  local name = checkName(line.name)
  local parent = state.folders[line.level]
  local path = parent and parent.path:gsub("/$", "") .. "/" .. line.name:gsub("/$", "")
  local problem
  if line.broken then
    problem = "its hidden part was changed. Press u to undo"
  elseif not name.isSuccess then
    problem = ('"%s" %s'):format(line.name, name.message)
  elseif not parent then
    problem = "the folder of " .. line.name .. " is missing"
  elseif file and not file.isDir and line.name:find("/$") then
    problem = line.name .. " is a file, not a folder"
  elseif file and not line.pasted and (not state.base[line.id] or parent.id ~= state.base[line.id]) then
    -- Only a paste moves a file. Other keys can shift a line by accident, for example X or :m.
    problem = line.name:gsub("/$", "") .. " is not in its folder any more. Press u. To move it, use dd and p"
  elseif state.seen[Utils.keyOf(path)] then
    problem = path .. " is there twice"
  end

  if problem then
    result = Result.failure(Result.ErrorCode.InvalidInput, problem)
  else
    line.isDir = file and file.isDir or not file and line.name:find("/$") ~= nil
    line.name, line.parent, line.path = line.name:gsub("/$", ""), parent, path
    state.seen[Utils.keyOf(path)] = true
    for level in pairs(state.folders) do
      if level > line.level then
        state.folders[level] = nil
      end
    end
    state.folders[line.level + 1] = line.holds and line or nil
    if line.id then
      state.places[line.id] = state.places[line.id] or {}
      table.insert(state.places[line.id], line)
    end
    result = Result.success(line, "Found the place of the line.")
  end

  return result
end

-- Find the place of all lines
---@param top table
---@param lines table[]
---@param known table<string, table>
---@param base table<string, string>
---@return Result # value: table<string, table[]>, the lines of each id
local function placeLines(top, lines, known, base)
  local result
  local state = {
    known = known,
    base = base,
    folders = { [0] = top },   -- the open folder for each level
    places = {},               -- id -> its lines
    seen = {},
  }
  result = Result.success(state.places, "Found the place of all lines.")
  for number, line in ipairs(lines) do
    if line.broken or line.id or line.name ~= "" then
      local placed = placeLine(line, state)
      if not placed.isSuccess then
        result = Result.failure(placed.code, ("Line %d: %s"):format(number, placed.message))
        break
      end
    end
  end

  return result
end

-- A file with several lines: one of them is the file itself, the others are copies
---@param places table<string, table>
---@param known table<string, table>
---@param base table<string, string>
---@return table<string, table>
local function chooseMain(places, known, base)
  local result = {}
  for id, found in pairs(places) do
    local best = -1
    for _, line in ipairs(found) do
      local score = (line.isOpen and 4 or 0) + (line.parent.id == base[id] and 2 or 0)
          + (line.name == known[id].name and 1 or 0)
      if base[id] and score > best then
        result[id], best = line, score
      end
    end
  end

  return result
end

-- What to do for each line, and for the lines that are gone
---@param top table
---@param lines table[]
---@param known table<string, table>
---@param base table<string, string>
---@param places table<string, table>
---@return Result # value: table[], the changes
local function listChanges(top, lines, known, base, places)
  local result
  local changes = {}
  local problem
  local main = chooseMain(places, known, base)
  for number, line in ipairs(lines) do
    local file = known[line.id]
    if line.path and not file then
      table.insert(changes, { kind = "create", to = line.path, isDir = line.isDir })
    elseif line.path and main[line.id] ~= line then
      if line.isOpen then
        problem = ("Line %d: close the copied folder first"):format(number)
        break
      end
      table.insert(changes, { kind = "copy", from = file.path, to = line.path })
    elseif line.path then
      -- In its old folder with its old name, it needs nothing, also when that folder moves
      local folder = line.parent == top and "" or main[line.parent.id] == line.parent and line.parent.id
      if folder ~= base[line.id] or line.name ~= file.name then
        table.insert(changes, { kind = "move", from = file.path, to = line.path })
      end
    end
  end
  -- Lines that are gone. Files in a closed or missing folder go with that folder.
  for id, folder in pairs(base) do
    if not places[id] and (folder == "" or main[folder] and main[folder].isOpen) then
      table.insert(changes, { kind = "delete", from = known[id].path })
    end
  end
  if problem then
    result = Result.failure(Result.ErrorCode.InvalidInput, problem)
  else
    result = Result.success(changes, "Listed the changes.")
  end

  return result
end

-- Does this path, or a folder above it, move away or get deleted?
---@param path string
---@param left table<string, boolean>
---@return boolean
local function getsFree(path, left)
  local result = left[Utils.keyOf(path)] == true
  for folder in vim.fs.parents(path) do
    result = result or left[Utils.keyOf(folder)] == true
  end

  return result
end

-- Never write over a file, and never use one that is gone
---@param changes table[]
---@return Result # value: table[], the changes
local function checkFiles(changes)
  local result
  local left = {}   -- paths that get free
  for _, change in ipairs(changes) do
    if change.kind == "move" or change.kind == "delete" then
      left[Utils.keyOf(change.from)] = true
    end
  end
  result = Result.success(changes, "The changes can be made.")
  for _, change in ipairs(changes) do
    if change.to and exists(change.to) and not getsFree(change.to, left) then
      result = Result.failure(Result.ErrorCode.InvalidInput, change.to .. " exists already")
      break
    elseif change.from and not exists(change.from) then
      result = Result.failure(Result.ErrorCode.NotFound, change.from .. " is gone. Ctrl-l reads the files again")
      break
    end
  end

  return result
end

local KIND_ORDER = { create = 1, move = 2, copy = 3, delete = 4 }

-- "lines" are the parsed lines of the tree. "known" has the path of each id. "base" has the
-- files that the tree showed: id -> id of the folder, or "" at the top.
---@param root string
---@param lines table[]
---@param known table<string, table>
---@param base table<string, string>
---@return Result # value: table[], the changes
function FileChanges.plan(root, lines, known, base)
  local result
  local top = { id = "", path = root, isOpen = true }
  result = placeLines(top, lines, known, base)
  if result.isSuccess then
    result = listChanges(top, lines, known, base, result.value)
  end
  if result.isSuccess then
    result = checkFiles(result.value)
  end
  if result.isSuccess then
    table.sort(result.value, function(a, b)
      local isBefore
      if a.kind ~= b.kind then
        isBefore = KIND_ORDER[a.kind] < KIND_ORDER[b.kind]
      else
        isBefore = (a.from or a.to) .. (a.to or "") < (b.from or b.to) .. (b.to or "")
      end

      return isBefore
    end)
  end

  return result
end

-- ==================== Trash ====================

---@param paths string[]
local function trashWindows(paths)
  local script = [[
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName Microsoft.VisualBasic
foreach ($path in $env:NVIM_TRASH -split "`n") {
  if ([IO.Directory]::Exists($path)) {
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($path, 'OnlyErrorDialogs', 'SendToRecycleBin')
  } else {
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($path, 'OnlyErrorDialogs', 'SendToRecycleBin')
  }
}]]
  ---@param list string[]
  local function run(list)
    local result = vim.system({ "powershell", "-NoProfile", "-NonInteractive", "-Command", script },
      { env = { NVIM_TRASH = table.concat(list, "\n") }, text = true }):wait()
    if result.code ~= 0 then
      error("Can't delete: " .. vim.trim(result.stderr), 0)
    end
  end
  local list, size = {}, 0
  for _, path in ipairs(paths) do
    if size + #path > MAX_ENV then
      run(list)
      list, size = {}, 0
    end
    table.insert(list, (path:gsub("/", "\\")))
    size = size + #path + 1
  end
  run(list)
end

-- The trash of Linux desktops: the file, and a small text file that says where it was
---@param paths string[]
local function trashLinux(paths)
  local folder = (vim.env.XDG_DATA_HOME or vim.fs.normalize("~/.local/share")) .. "/Trash"
  vim.fn.mkdir(folder .. "/files", "p", "0700")
  vim.fn.mkdir(folder .. "/info", "p", "0700")
  for _, path in ipairs(paths) do
    local base = vim.fs.basename(path)
    local name, number = base, 1
    while exists(folder .. "/files/" .. name) or exists(folder .. "/info/" .. name .. ".trashinfo") do
      number = number + 1
      name = base .. "." .. number
    end
    local info = folder .. "/info/" .. name .. ".trashinfo"
    vim.fn.writefile({
      "[Trash Info]",
      "Path=" .. vim.uri_from_fname(path):gsub("^file://", ""),
      "DeletionDate=" .. os.date("%Y-%m-%dT%H:%M:%S"),
    }, info)
    local ok, err = vim.uv.fs_rename(path, folder .. "/files/" .. name)
    if not ok then
      vim.uv.fs_unlink(info)
      error("Can't move to the trash: " .. err, 0)
    end
  end
end

FileChanges.trash = Utils.IS_WINDOWS and trashWindows or trashLinux

-- ==================== Apply ====================

---@param ok any
---@param err? string
---@return any
local function check(ok, err)
  local result
  if not ok then
    error(err or "unknown error", 0)
  end
  result = ok

  return result
end

-- fs_rename replaces files without asking, so look first
---@param from string
---@param to string
local function move(from, to)
  if exists(to) then
    error(to .. " exists already", 0)
  end
  check(vim.uv.fs_rename(from, to))
end

---@param from string
---@param to string
local function copy(from, to)
  local stat = check(vim.uv.fs_lstat(from))
  if stat.type == "link" then
    check(vim.uv.fs_symlink(check(vim.uv.fs_readlink(from)), to))
  elseif stat.type == "directory" then
    check(vim.uv.fs_mkdir(to, FOLDER_MODE))
    for name in vim.fs.dir(from) do
      copy(from .. "/" .. name, to .. "/" .. name)
    end
  else
    check(vim.uv.fs_copyfile(from, to, { excl = true }))
  end
end

-- Undo the steps, the last one first. Returns the problems.
---@param undo function[]
---@return string[]
local function undoSteps(undo)
  local result = {}
  for i = #undo, 1, -1 do
    local isUndone, problem = pcall(undo[i])
    if not isUndone then
      table.insert(result, tostring(problem))
    end
  end

  return result
end

-- Sort the changes by what must happen first
---@param changes table[]
---@param temp string
---@return table
local function groupChanges(changes, temp)
  local result = { moves = {}, copies = {}, deletes = {}, results = {} }
  for number, change in ipairs(changes) do
    change.temp = temp .. "/" .. number
    if change.kind == "move" then
      table.insert(result.moves, change)
    elseif change.kind == "copy" then
      table.insert(result.copies, change)
    end
    if change.kind == "delete" then
      table.insert(result.deletes, change.from)
    else
      table.insert(result.results, change)
    end
  end
  table.sort(result.moves, function(a, b) return depth(a.from) > depth(b.from) end)   -- the deepest first
  table.sort(result.results, function(a, b) return depth(a.to) < depth(b.to) end)     -- folders before their files

  return result
end

-- Make the changes, and add a function to "undo" for each step. Raises an error when a step fails.
---@param groups table
---@param temp string
---@param undo function[]
local function runChanges(groups, temp, undo)
  ---@param path string
  local function makeFolder(path)
    check(vim.uv.fs_mkdir(path, FOLDER_MODE))
    table.insert(undo, function() vim.uv.fs_rmdir(path) end)
  end
  ---@param path string
  local function makeParents(path)
    local folder = vim.fs.dirname(path)
    if not exists(folder) then
      makeParents(folder)
      makeFolder(folder)
    end
  end
  ---@param from string
  ---@param to string
  local function moveWithUndo(from, to)
    move(from, to)
    table.insert(undo, function() move(to, from) end)
  end

  if #groups.moves + #groups.copies > 0 then
    makeFolder(temp)
  end
  for _, change in ipairs(groups.copies) do
    table.insert(undo, function()
      if exists(change.temp) then
        vim.fs.rm(change.temp, { recursive = true, force = true })
      end
    end)
    copy(change.from, change.temp)
  end
  -- What leaves a deleted folder must go first, the folders with deleted files last
  for _, change in ipairs(groups.moves) do
    for _, folder in ipairs(groups.deletes) do
      if Utils.isInside(change.from, folder) then
        moveWithUndo(change.from, change.temp)
        break
      end
    end
  end
  if #groups.deletes > 0 then
    FileChanges.trash(groups.deletes)
  end
  for _, change in ipairs(groups.moves) do
    if not exists(change.temp) then
      moveWithUndo(change.from, change.temp)
    end
  end
  for _, change in ipairs(groups.results) do
    makeParents(change.to)
    if change.kind ~= "create" then
      moveWithUndo(change.temp, change.to)
    elseif change.isDir then
      makeFolder(change.to)
    else
      vim.uv.fs_close(check(vim.uv.fs_open(change.to, "wx", FILE_MODE)))   -- "x" never replaces a file
      table.insert(undo, function() vim.uv.fs_unlink(change.to) end)
    end
  end
end

-- Make the changes. When a step fails, undo all steps before it.
---@param root string
---@param changes table[]
---@return Result # value: table[], the changes
function FileChanges.apply(root, changes)
  local result
  local undo = {}
  local temp = ("%s/.tree-file-%d-%d"):format(root:gsub("/$", ""), vim.fn.getpid(), vim.uv.hrtime())
  -- pcall: whatever goes wrong, the steps must be undone. The message goes to the caller.
  local isDone, problem = pcall(runChanges, groupChanges(changes, temp), temp, undo)
  if isDone then
    vim.uv.fs_rmdir(temp)
    result = Result.success(changes, "Made the changes.")
  else
    local message = tostring(problem)
    local problems = undoSteps(undo)
    if #problems > 0 then
      message = message .. "\nNot everything could be undone. Look in " .. temp .. "\n" .. table.concat(problems, "\n")
    end
    result = Result.failure(Result.ErrorCode.Unknown, message)
  end

  return result
end

-- ==================== Open files ====================

-- Open buffers with a file at this path, or inside it
---@param path string
---@return integer[]
local function buffersOf(path)
  local result = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(buf)
    if name ~= "" and vim.bo[buf].buftype == "" then
      name = Utils.normalize(name)
      if Utils.isSamePath(name, path) or Utils.isInside(name, path) then
        table.insert(result, buf)
      end
    end
  end

  return result
end

-- Look for a changed file with unsaved text in Neovim
---@param changes table[]
---@return Result # value: string, the name of the file
function FileChanges.findUnsaved(changes)
  local result = Result.failure(Result.ErrorCode.NotFound, "All files are saved")
  for _, change in ipairs(changes) do
    for _, buf in ipairs(change.from and buffersOf(change.from) or {}) do
      if vim.bo[buf].modified and not result.isSuccess then
        result = Result.success(vim.api.nvim_buf_get_name(buf), "Found an unsaved file.")
      end
    end
  end

  return result
end

-- Where a path is after the changes. Fails when it was not moved.
---@param changes table[]
---@param path string
---@return Result # value: string
function FileChanges.newPath(changes, path)
  local result
  local best
  for _, change in ipairs(changes) do
    if change.kind == "move" and (Utils.isSamePath(path, change.from) or Utils.isInside(path, change.from))
        and (not best or #change.from > #best.from) then
      best = change
    end
  end
  if best then
    result = Result.success(best.to .. path:sub(#best.from + 1), "Found the new path.")
  else
    result = Result.failure(Result.ErrorCode.NotFound, "This path was not moved")
  end

  return result
end

-- Windows with a moved file show it at its new place
---@param changes table[]
function FileChanges.updateBuffers(changes)
  for _, old in ipairs(vim.api.nvim_list_bufs()) do
    local name = Utils.normalize(vim.api.nvim_buf_get_name(old))
    local path = vim.bo[old].buftype == "" and name ~= "" and FileChanges.newPath(changes, name)
    if path and path.isSuccess then
      local listed = vim.bo[old].buflisted
      local new = vim.fn.bufadd(path.value)
      vim.bo[new].buflisted = listed
      for _, win in ipairs(vim.fn.win_findbuf(old)) do
        local place = vim.api.nvim_win_call(win, vim.fn.winsaveview)
        vim.api.nvim_win_set_buf(win, new)
        vim.api.nvim_win_call(win, function() vim.fn.winrestview(place) end)
      end
      vim.api.nvim_buf_delete(old, { force = true })
    end
  end
end

return FileChanges
