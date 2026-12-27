-- Remembers recent project folders in a text file, newest first.
-- Opening a file adds its project. :AddMyProject adds it by hand.
-- :MyProjects shows the list: Enter opens a project, q or Esc closes.
-- With unsaved edits they only warn: use :wq to save, or :q! to drop the edits.
--
-- Each project has a unique id, in the list and in the .root file of the project (id=1a2b3c4d).
-- A project that moved or got another name is found again by the id in its .root file, as soon
-- as you open a file in it. A copy of a project gets an id of its own.
-- MAIN_FOLDER has a folder name_id for each project. lua/bookmarks.lua keeps the bookmarks there.
--
-- Loaded by require("my_projects") in init.lua.

local Result = require("result")
local Utils = require("utils")

-- ==================== EDIT SETTINGS HERE ====================
local PATH_COLOR = "#999900"           -- dark yellow
local BACKGROUND = "#1c1c1c"           -- dark gray, inside the list window
local MAIN_FOLDER = "~/MyProjects"     -- has the list, and one folder for each project
local MAX_UP = 15                      -- how many folders to go up when looking for a project
-- A folder with one of these is a project (Lua patterns, lower case)
local MARKERS = { "%.sln$", "^%.git$", "^package%.json$", "^makefile$", "%.root$" }
-- ============================================================

MAIN_FOLDER = vim.fs.normalize(MAIN_FOLDER)
local LIST_FILE = vim.fn.fnamemodify(MAIN_FOLDER .. "/MyProjects.txt", ":p")
local g_float   -- the open list window

local function setColor()
  vim.api.nvim_set_hl(0, "MyProjectPath", { fg = PATH_COLOR, ctermfg = 100, bold = true, underline = true })
  vim.api.nvim_set_hl(0, "MyProjectFloat", { bg = BACKGROUND, ctermbg = 234 })
end
Utils.keepColors(setColor)

-- Read the list. Create the file if it is missing.
---@return string[]
local function readList()
  local result
  if vim.fn.filereadable(LIST_FILE) == 0 then
    vim.fn.mkdir(MAIN_FOLDER, "p")
    vim.fn.writefile({}, LIST_FILE, "a")   -- "a" never erases an existing file
  end
  result = vim.fn.readfile(LIST_FILE)

  return result
end

---@param name string
---@return boolean
local function isMarker(name)
  local result = false
  for _, marker in ipairs(MARKERS) do
    if name:lower():find(marker) then
      result = true
      break
    end
  end

  return result
end

---@param dir string
---@return boolean
local function isProject(dir)
  local result = false
  for name in vim.fs.dir(dir) do
    if isMarker(name) then
      result = true
      break
    end
  end

  return result
end

-- Go up from dir to the nearest project folder
---@param dir string
---@return Result # value: string, the project folder
local function findRoot(dir)
  local result = Result.failure(Result.ErrorCode.NotFound, "This folder is not in a project")
  for _ = 0, MAX_UP do
    if isProject(dir) then
      result = Result.success(dir, "Found the project folder.")
      break
    end
    local parent = vim.fs.dirname(dir)
    if parent == dir then
      break   -- top of the drive
    end
    dir = parent
  end

  return result
end

-- Same style for every path: one separator at the end, and only "\" on Windows
local SEPARATOR = Utils.IS_WINDOWS and "\\" or "/"
---@param path string
---@return string
local function clean(path)
  local result
  path = vim.trim(path):gsub("/", SEPARATOR):gsub(SEPARATOR .. "+$", "")
  result = path == "" and "" or path .. SEPARATOR

  return result
end

-- ==================== Project ids ====================

-- The id in the .root file of a project
---@param path string
---@return Result # value: string
local function readId(path)
  local result = Result.failure(Result.ErrorCode.NotFound, "The project has no id yet")
  for _, line in ipairs(Utils.readLines(path .. ".root")) do
    local id = line:match("^%s*id%s*=%s*([%w-]+)%s*$")
    if id then
      result = Result.success(id, "Read the id of the project.")
      break
    end
  end

  return result
end

-- Put the id in the .root file, and keep its other lines
---@param path string
---@param id string
local function writeId(path, id)
  local file = path .. ".root"
  local lines = vim.tbl_filter(function(line) return not line:find("^%s*id%s*=") end, Utils.readLines(file))
  table.insert(lines, 1, "id=" .. id)
  -- A folder may be read-only. The project then has its id only in the list.
  if not pcall(vim.fn.writefile, lines, file) then
    Utils.warn("Can't write " .. file)
  end
end

-- The folder in MAIN_FOLDER that ends with this id
---@param id string
---@return Result # value: string
local function findFolder(id)
  local result = Result.failure(Result.ErrorCode.NotFound, "No folder has this id")
  for name, kind in vim.fs.dir(MAIN_FOLDER) do
    if kind == "directory" and vim.endswith(name, "_" .. id) then
      result = Result.success(MAIN_FOLDER .. "/" .. name, "Found the folder of the project.")
      break
    end
  end

  return result
end

---@param path string
---@param projects table[]
---@return string
local function newId(path, projects)
  local result = path
  local isUsed
  repeat
    result = vim.fn.sha256(result .. vim.uv.hrtime()):sub(1, 8)
    isUsed = findFolder(result).isSuccess
    for _, project in ipairs(projects) do
      isUsed = isUsed or project.id == result
    end
  until not isUsed

  return result
end

---@param a string
---@param b string
---@return boolean
local function samePath(a, b)
  local result = vim.fn.tolower(a) == vim.fn.tolower(b)

  return result
end

-- Is there another project with this id, at a place that still has it?
---@param project table
---@param id string
---@param projects table[]
---@return boolean
local function isCopy(project, id, projects)
  local result = false
  for _, other in ipairs(projects) do
    if other.id == id and not samePath(other.path, project.path) and readId(other.path).value == id then
      result = true
      break
    end
  end

  return result
end

-- Give the project the id of its .root file, or a new one
---@param project table
---@param projects table[]
local function setId(project, projects)
  local id = readId(project.path)
  local isCopied = id.isSuccess and isCopy(project, id.value, projects)
  if id.isSuccess and not isCopied then
    project.id = id.value
    return
  end
  -- The folder is a copy of another project, or it has no id yet
  if isCopied or not project.id then
    project.id = newId(project.path, projects)
  end
  writeId(project.path, project.id)
end

-- A line of the list is: path  id=1a2b3c4d
---@param line string
---@return { path: string, id: string? }
local function parse(line)
  local result
  local path, id = line:match("^(.-)%s+id=([%w-]+)%s*$")
  result = { path = clean(path or line), id = id }

  return result
end

---@param project table
---@return string
local function format(project)
  local result = project.path .. (project.id and "  id=" .. project.id or "")

  return result
end

-- Add a project to the list and give it an id. Returns the project.
-- With toTop it also goes to line 1, when it is already in the list.
---@param root string
---@param toTop? boolean
---@return table
local function add(root, toTop)
  local result

  local old = readList()
  local projects, seen, project = {}, {}, nil
  root = clean(root)
  for _, line in ipairs(old) do
    local item = parse(line)
    local key = vim.fn.tolower(item.path)
    if item.path ~= "" and item.path ~= "." .. SEPARATOR and not seen[key] then
      seen[key] = true
      if samePath(item.path, root) then
        project = item
      end
      table.insert(projects, item)
    end
  end
  local isNew = not project
  project = project or { path = root }
  if isNew or toTop then
    projects = vim.tbl_filter(function(item) return item ~= project end, projects)
    table.insert(projects, 1, project)
  end

  setId(project, projects)
  for _, item in ipairs(projects) do
    if not item.id and vim.fn.isdirectory(item.path) == 1 then
      setId(item, projects)
    end
  end
  -- Another path with this id is where the project was before it moved
  projects = vim.tbl_filter(function(item) return item == project or item.id ~= project.id end, projects)

  local new = vim.tbl_map(format, projects)
  -- Don't change the file while the list has unsaved edits
  local buf = vim.fn.bufnr(LIST_FILE)
  if vim.deep_equal(old, new) or buf ~= -1 and vim.bo[buf].modified then
    result = project
  else
    vim.fn.writefile(new, LIST_FILE)
    if buf ~= -1 then
      vim.cmd("checktime " .. buf)   -- show the new list if it is open
    end
    if isNew then
      print("Project Added to " .. LIST_FILE)
    end
    result = project
  end

  return result
end

-- The folder of a project in MAIN_FOLDER, named name_id. After a rename of the project,
-- the folder gets the new name too.
---@param project table
---@return string
local function folder(project)
  local result
  local name = Utils.normalize(project.path):gsub("/$", ""):match("[^/]+$") or "root"
  result = MAIN_FOLDER .. "/" .. name:gsub(":", "") .. "_" .. project.id
  if vim.fn.isdirectory(result) == 0 then
    local old = findFolder(project.id)
    if old.isSuccess and not vim.uv.fs_rename(old.value, result) then
      result = old.value   -- in use: rename it another time
    end
  end

  return result
end

-- ==================== For lua/bookmarks.lua ====================

-- The folder in MAIN_FOLDER for the project at root
---@param root string
---@return string
local function folderOf(root)
  local result = folder(add(root))

  return result
end

-- All projects in the list that have an id: their path, and their folder in MAIN_FOLDER
---@return { root: string, folder: string }[]
local function list()
  local result = {}
  for _, line in ipairs(readList()) do
    local project = parse(line)
    if project.id then
      table.insert(result, { root = Utils.normalize(project.path), folder = folder(project) })
    end
  end
  return result
end

-- ==================== The commands ====================

local function addProject()
  local file = vim.fs.normalize(vim.api.nvim_buf_get_name(0))
  if vim.bo.buftype == "terminal" or file:lower() == vim.fs.normalize(LIST_FILE):lower() then
    return
  end

  local dir = vim.fn.getcwd()
  if file ~= "" and vim.fn.isdirectory(file) == 1 then
    dir = file   -- this window shows a folder
  elseif vim.bo.buftype == "" and file ~= "" then
    dir = vim.fs.dirname(file)
  end
  if vim.fn.isdirectory(dir) == 0 then
    return
  end

  local root = findRoot(vim.fs.normalize(dir))
  if root.isSuccess then
    add(root.value, true)
  end
end

-- Close the list. With unsaved edits, only warn and fail.
---@return Result # value: nil
local function closeList()
  local result
  if vim.bo.modified then
    result = Result.failure(Result.ErrorCode.UnsavedChanges,
      "Unsaved changes. :wq saves and closes, :q! closes without saving")
    Utils.warn(result.message)
  else
    vim.api.nvim_win_close(g_float, false)
    result = Result.success(nil, "Closed the list.")
  end

  return result
end

local function showProjects()
  if g_float and vim.api.nvim_win_is_valid(g_float) then
    vim.api.nvim_set_current_win(g_float)
    return
  end
  readList()   -- creates the file if missing
  local previous = require("code_window")()

  local buf = vim.fn.bufadd(LIST_FILE)
  vim.bo[buf].buflisted = false
  vim.bo[buf].bufhidden = "wipe"   -- forget the buffer when the window closes
  vim.bo[buf].swapfile = false

  local height = math.max(1, math.floor(vim.o.lines * 0.3))
  g_float = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = math.min(math.floor(vim.o.columns * 0.98), vim.o.columns - 3),   -- leave room for the border
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = 1,
    border = "single",
    style = "minimal",
  })
  -- [0] means: only this window, new windows keep the normal settings
  vim.wo[g_float][0].cursorline = true
  vim.wo[g_float][0].signcolumn = "no"
  vim.wo[g_float][0].winhighlight = "NormalFloat:MyProjectFloat"
  vim.fn.matchadd("MyProjectPath", [[^\s*\zs\S.\{-}\ze\(\s\+id=[0-9A-Za-z-]\+\)\?\s*$]])
  vim.fn.matchadd("Comment", [[\sid=[0-9A-Za-z-]\+\s*$]])

  require("keymaps").projects(buf, closeList, function()
    local path = parse(vim.api.nvim_get_current_line()).path
    if vim.fn.isdirectory(path) == 0 then
      print("Invalid project format!")
      return
    end
    if not closeList().isSuccess then
      return
    end
    if vim.api.nvim_win_is_valid(previous) then
      vim.api.nvim_set_current_win(previous)
    end
    -- "hide" keeps unsaved changes of the file that was in this window
    vim.cmd("hide edit " .. vim.fn.fnameescape(path))
    require("tree_file").open(path)
  end)
end

-- Files only, not help pages or other special buffers
vim.api.nvim_create_autocmd("BufRead", {
  callback = function()
    if vim.bo.buftype == "" then
      addProject()
    end
  end,
})
vim.api.nvim_create_user_command("AddMyProject", addProject, {})
vim.api.nvim_create_user_command("MyProjects", showProjects, {})

-- lua/module_search.lua and lua/tree_file.lua use findRoot, lua/bookmarks.lua uses all of them
return { findRoot = findRoot, folderOf = folderOf, list = list, mainFolder = MAIN_FOLDER }
