-- Creates, renames, moves, copies and deletes files after the project tree was edited.
-- Loaded by lua/tree_file.lua, when you save the tree.
-- Deleted files go to the Recycle Bin, or to the trash on Linux.
--
-- plan() compares the lines with the files, and changes nothing. apply() makes the changes.
-- Moved files first go to a temporary folder in the project, so two files can swap their names.
-- When a step fails, all steps before it are undone. Files in the trash stay there.

local M = {}
local windows = vim.fn.has("win32") == 1

-- Windows ignores case in paths
local function key_of(path)
  return windows and vim.fn.tolower(path) or path
end

local function exists(path)
  return vim.uv.fs_lstat(path) ~= nil
end

local function is_inside(path, folder)
  return vim.startswith(key_of(path), key_of(folder) .. "/")
end

local function depth(path)
  return select(2, path:gsub("/", ""))
end

-- ==================== Plan ====================

-- Why a name can't be used, or nil
local function name_error(name)
  for part in (name:gsub("/$", "") .. "/"):gmatch("([^/]*)/") do
    if part == "" or part == "." or part == ".." then return "is not a name" end
    if part:find("%c") then return "has a special character" end
    if windows and part:find('[<>:"|?*\\]') then return 'has one of these characters: < > : " | ? * \\' end
    if windows and part:find("[. ]$") then return "ends with a dot or a space" end
  end
end

-- "lines" are the parsed lines of the tree. "known" has the path of each id. "base" has the
-- files that the tree showed: id -> id of the folder, or "" at the top.
-- Returns a list of changes, or nil and an error.
function M.plan(root, lines, known, base)
  local top = { id = "", path = root, is_open = true }
  local folders = { [0] = top }   -- the open folder for each level
  local places, seen = {}, {}
  for number, line in ipairs(lines) do
    local function failed(text) return nil, ("Line %d: %s"):format(number, text) end
    if line.broken then return failed("its hidden part was changed. Press u to undo") end
    if line.id or line.name ~= "" then
      local file = known[line.id]
      local wrong = name_error(line.name)
      if wrong then return failed(('"%s" %s'):format(line.name, wrong)) end
      if not folders[line.level] then
        return failed("the folder of " .. line.name .. " is missing")
      end
      line.is_dir = file and file.is_dir or not file and line.name:find("/$") ~= nil
      if file and not file.is_dir and line.name:find("/$") then return failed(line.name .. " is a file, not a folder") end
      line.name = line.name:gsub("/$", "")
      line.parent = folders[line.level]
      -- Only a paste moves a file. Other keys can shift a line by accident, for example X or :m.
      if file and not line.pasted and (not base[line.id] or line.parent.id ~= base[line.id]) then
        return failed(line.name .. " is not in its folder any more. Press u. To move it, use dd and p")
      end
      line.path = line.parent.path:gsub("/$", "") .. "/" .. line.name
      if seen[key_of(line.path)] then return failed(line.path .. " is there twice") end
      seen[key_of(line.path)] = true
      for level in pairs(folders) do
        if level > line.level then folders[level] = nil end
      end
      folders[line.level + 1] = line.holds and line or nil
      if line.id then
        places[line.id] = places[line.id] or {}
        table.insert(places[line.id], line)
      end
    end
  end

  -- A file with several lines: one of them is the file itself, the others are copies
  local main = {}
  for id, found in pairs(places) do
    local function score(line)
      return (line.is_open and 4 or 0) + (line.parent.id == base[id] and 2 or 0) + (line.name == known[id].name and 1 or 0)
    end
    for _, line in ipairs(found) do
      if base[id] and (not main[id] or score(line) > score(main[id])) then main[id] = line end
    end
  end

  local changes, left = {}, {}   -- "left": paths that get free
  for number, line in ipairs(lines) do
    local file = known[line.id]
    if line.path and not file then
      table.insert(changes, { kind = "create", to = line.path, is_dir = line.is_dir })
    elseif line.path and main[line.id] ~= line then
      if line.is_open then return nil, ("Line %d: close the copied folder first"):format(number) end
      table.insert(changes, { kind = "copy", from = file.path, to = line.path })
    elseif line.path then
      -- In its old folder with its old name, it needs nothing, also when that folder moves
      local folder = line.parent == top and "" or main[line.parent.id] == line.parent and line.parent.id
      if folder ~= base[line.id] or line.name ~= file.name then
        table.insert(changes, { kind = "move", from = file.path, to = line.path })
        left[key_of(file.path)] = true
      end
    end
  end
  -- Lines that are gone. Files in a closed or missing folder go with that folder.
  for id, folder in pairs(base) do
    if not places[id] and (folder == "" or main[folder] and main[folder].is_open) then
      table.insert(changes, { kind = "delete", from = known[id].path })
      left[key_of(known[id].path)] = true
    end
  end

  local function gets_free(path)
    if left[key_of(path)] then return true end
    for folder in vim.fs.parents(path) do
      if left[key_of(folder)] then return true end
    end
    return false
  end
  for _, change in ipairs(changes) do
    if change.to and exists(change.to) and not gets_free(change.to) then
      return nil, change.to .. " exists already"
    end
    if change.from and not exists(change.from) then return nil, change.from .. " is gone. Ctrl-l reads the files again" end
  end
  local order = { create = 1, move = 2, copy = 3, delete = 4 }
  table.sort(changes, function(a, b)
    if a.kind ~= b.kind then return order[a.kind] < order[b.kind] end
    return (a.from or a.to) .. (a.to or "") < (b.from or b.to) .. (b.to or "")
  end)
  return changes
end

-- ==================== Trash ====================

local function trash_windows(paths)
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
  local function run(list)
    local result = vim.system({ "powershell", "-NoProfile", "-NonInteractive", "-Command", script },
      { env = { NVIM_TRASH = table.concat(list, "\n") }, text = true }):wait()
    if result.code ~= 0 then error("Can't delete: " .. vim.trim(result.stderr), 0) end
  end
  local list, size = {}, 0
  for _, path in ipairs(paths) do
    if size + #path > 20000 then   -- the longest text Windows can pass on is 32767
      run(list)
      list, size = {}, 0
    end
    table.insert(list, (path:gsub("/", "\\")))
    size = size + #path + 1
  end
  run(list)
end

-- The trash of Linux desktops: the file, and a small text file that says where it was
local function trash_linux(paths)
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

M.trash = windows and trash_windows or trash_linux

-- ==================== Apply ====================

local function check(ok, err)
  if not ok then error(err or "unknown error", 0) end
  return ok
end

-- fs_rename replaces files without asking, so look first
local function move(from, to)
  if exists(to) then error(to .. " exists already", 0) end
  check(vim.uv.fs_rename(from, to))
end

local function copy(from, to)
  local stat = check(vim.uv.fs_lstat(from))
  if stat.type == "link" then
    check(vim.uv.fs_symlink(check(vim.uv.fs_readlink(from)), to))
  elseif stat.type == "directory" then
    check(vim.uv.fs_mkdir(to, 493))   -- 493 is 0755
    for name in vim.fs.dir(from) do copy(from .. "/" .. name, to .. "/" .. name) end
  else
    check(vim.uv.fs_copyfile(from, to, { excl = true }))
  end
end

-- Returns true, or false and an error
function M.apply(root, changes)
  local undo = {}
  local temp = ("%s/.tree-file-%d-%d"):format(root:gsub("/$", ""), vim.fn.getpid(), vim.uv.hrtime())

  local function make_folder(path)
    check(vim.uv.fs_mkdir(path, 493))
    table.insert(undo, function() vim.uv.fs_rmdir(path) end)
  end
  local function make_parents(path)
    local folder = vim.fs.dirname(path)
    if exists(folder) then return end
    make_parents(folder)
    make_folder(folder)
  end
  local function move_with_undo(from, to)
    move(from, to)
    table.insert(undo, function() move(to, from) end)
  end

  local moves, copies, deletes, results = {}, {}, {}, {}
  for number, change in ipairs(changes) do
    change.temp = temp .. "/" .. number
    if change.kind == "move" then table.insert(moves, change) end
    if change.kind == "copy" then table.insert(copies, change) end
    if change.kind == "delete" then table.insert(deletes, change.from) else table.insert(results, change) end
  end
  table.sort(moves, function(a, b) return depth(a.from) > depth(b.from) end)   -- the deepest first
  table.sort(results, function(a, b) return depth(a.to) < depth(b.to) end)     -- folders before their files

  local ok, err = pcall(function()
    if #moves + #copies > 0 then make_folder(temp) end
    for _, change in ipairs(copies) do
      table.insert(undo, function()
        if exists(change.temp) then vim.fs.rm(change.temp, { recursive = true, force = true }) end
      end)
      copy(change.from, change.temp)
    end
    -- What leaves a deleted folder must go first, the folders with deleted files last
    local function in_deleted(change)
      return vim.iter(deletes):any(function(folder) return is_inside(change.from, folder) end)
    end
    for _, change in ipairs(moves) do
      if in_deleted(change) then move_with_undo(change.from, change.temp) end
    end
    if #deletes > 0 then M.trash(deletes) end
    for _, change in ipairs(moves) do
      if not exists(change.temp) then move_with_undo(change.from, change.temp) end
    end
    for _, change in ipairs(results) do
      make_parents(change.to)
      if change.kind ~= "create" then
        move_with_undo(change.temp, change.to)
      elseif change.is_dir then
        make_folder(change.to)
      else
        vim.uv.fs_close(check(vim.uv.fs_open(change.to, "wx", 420)))   -- 420 is 0644, "x" never replaces a file
        table.insert(undo, function() vim.uv.fs_unlink(change.to) end)
      end
    end
  end)
  if ok then
    vim.uv.fs_rmdir(temp)
    return true
  end

  local problems = {}
  for i = #undo, 1, -1 do
    local undone, problem = pcall(undo[i])
    if not undone then table.insert(problems, tostring(problem)) end
  end
  if #problems > 0 then
    err = err .. "\nNot everything could be undone. Look in " .. temp .. "\n" .. table.concat(problems, "\n")
  end
  return false, err
end

-- ==================== Open files ====================

-- Open buffers with a file at this path, or inside it
local function buffers_of(path)
  return vim.tbl_filter(function(buf)
    local name = vim.api.nvim_buf_get_name(buf)
    if name == "" or vim.bo[buf].buftype ~= "" then return false end
    name = vim.fs.normalize(name, { expand_env = false })
    return key_of(name) == key_of(path) or is_inside(name, path)
  end, vim.api.nvim_list_bufs())
end

-- A changed file with unsaved text in Neovim, or nil
function M.unsaved(changes)
  for _, change in ipairs(changes) do
    for _, buf in ipairs(change.from and buffers_of(change.from) or {}) do
      if vim.bo[buf].modified then return vim.api.nvim_buf_get_name(buf) end
    end
  end
end

-- Where a path is after the changes, when it was moved
function M.new_path(changes, path)
  local best
  for _, change in ipairs(changes) do
    if change.kind == "move" and (key_of(path) == key_of(change.from) or is_inside(path, change.from))
        and (not best or #change.from > #best.from) then
      best = change
    end
  end
  return best and best.to .. path:sub(#best.from + 1)
end

-- Windows with a moved file show it at its new place
function M.update_buffers(changes)
  for _, old in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.fs.normalize(vim.api.nvim_buf_get_name(old), { expand_env = false })
    local path = vim.bo[old].buftype == "" and name ~= "" and M.new_path(changes, name)
    if path then
      local listed = vim.bo[old].buflisted
      local new = vim.fn.bufadd(path)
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

return M
