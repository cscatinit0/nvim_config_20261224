-- Remembers recent project folders in a text file, newest first.
-- Opening a file adds its project. :AddMyProject adds it by hand.
-- :MyProjects shows the list: Enter opens a project, q or Esc closes.
-- With unsaved edits they only warn: use :wq to save, or :q! to drop the edits.
--
-- Each project has a unique id, in the list and in the .root file of the project (id=1a2b3c4d).
-- A project that moved or got another name is found again by the id in its .root file, as soon
-- as you open a file in it. A copy of a project gets an id of its own.
-- main_folder has a folder name_id for each project. lua/bookmarks.lua keeps the bookmarks there.
--
-- Loaded by require("my_projects") in init.lua.

-- ==================== EDIT SETTINGS HERE ====================
local path_color = "#999900"           -- dark yellow
local background = "#1c1c1c"           -- dark gray, inside the list window
local main_folder = "~/MyProjects"     -- has the list, and one folder for each project
local max_up = 15                      -- how many folders to go up when looking for a project
-- A folder with one of these is a project (Lua patterns, lower case)
local markers = { "%.sln$", "^%.git$", "^package%.json$", "^makefile$", "%.root$" }
-- ============================================================

main_folder = vim.fs.normalize(main_folder)
local list_file = vim.fn.fnamemodify(main_folder .. "/MyProjects.txt", ":p")
local float   -- the open list window

local function set_color()
  vim.api.nvim_set_hl(0, "MyProjectPath", { fg = path_color, ctermfg = 100, bold = true, underline = true })
  vim.api.nvim_set_hl(0, "MyProjectFloat", { bg = background, ctermbg = 234 })
end
set_color()
-- Loading a theme clears custom colors, so set them again
vim.api.nvim_create_autocmd("ColorScheme", { callback = set_color })

-- Read the list. Create the file if it is missing.
local function read_list()
  if vim.fn.filereadable(list_file) == 0 then
    vim.fn.mkdir(main_folder, "p")
    vim.fn.writefile({}, list_file, "a")   -- "a" never erases an existing file
  end
  return vim.fn.readfile(list_file)
end

local function is_project(dir)
  for name in vim.fs.dir(dir) do
    for _, marker in ipairs(markers) do
      if name:lower():find(marker) then return true end
    end
  end
  return false
end

-- Go up from dir to the nearest project folder
local function find_root(dir)
  for _ = 0, max_up do
    if is_project(dir) then return dir end
    local parent = vim.fs.dirname(dir)
    if parent == dir then return end   -- top of the drive
    dir = parent
  end
end

-- Same style for every path: one separator at the end, and only "\" on Windows
local separator = vim.fn.has("win32") == 1 and "\\" or "/"
local function clean(path)
  path = vim.trim(path):gsub("/", separator):gsub(separator .. "+$", "")
  return path == "" and "" or path .. separator
end

-- ==================== Project ids ====================

-- The id in the .root file of a project, or nil
local function read_id(path)
  local file = path .. ".root"
  for _, line in ipairs(vim.fn.filereadable(file) == 1 and vim.fn.readfile(file) or {}) do
    local id = line:match("^%s*id%s*=%s*([%w-]+)%s*$")
    if id then return id end
  end
end

-- Put the id in the .root file, and keep its other lines
local function write_id(path, id)
  local file = path .. ".root"
  local lines = vim.fn.filereadable(file) == 1 and vim.fn.readfile(file) or {}
  lines = vim.tbl_filter(function(line) return not line:find("^%s*id%s*=") end, lines)
  table.insert(lines, 1, "id=" .. id)
  -- A folder may be read-only. The project then has its id only in the list.
  if not pcall(vim.fn.writefile, lines, file) then
    vim.notify("Can't write " .. file, vim.log.levels.WARN)
  end
end

-- The folder in main_folder that ends with this id, or nil
local function find_folder(id)
  for name, kind in vim.fs.dir(main_folder) do
    if kind == "directory" and vim.endswith(name, "_" .. id) then return main_folder .. "/" .. name end
  end
end

local function new_id(path, projects)
  local id = path
  repeat
    id = vim.fn.sha256(id .. vim.uv.hrtime()):sub(1, 8)
  until not find_folder(id) and not vim.iter(projects):any(function(project) return project.id == id end)
  return id
end

local function same_path(a, b)
  return vim.fn.tolower(a) == vim.fn.tolower(b)
end

-- Give the project the id of its .root file, or a new one
local function set_id(project, projects)
  local id = read_id(project.path)
  local copied = id and vim.iter(projects):any(function(other)
    return other.id == id and not same_path(other.path, project.path) and read_id(other.path) == id
  end)
  if id and not copied then
    project.id = id
    return
  end
  -- The folder is a copy of another project, or it has no id yet
  if copied or not project.id then project.id = new_id(project.path, projects) end
  write_id(project.path, project.id)
end

-- A line of the list is: path  id=1a2b3c4d
local function parse(line)
  local path, id = line:match("^(.-)%s+id=([%w-]+)%s*$")
  return { path = clean(path or line), id = id }
end

local function format(project)
  return project.path .. (project.id and "  id=" .. project.id or "")
end

-- Add a project to the list and give it an id. Returns the project.
-- With to_top it also goes to line 1, when it is already in the list.
local function add(root, to_top)
  local old = read_list()
  local projects, seen, project = {}, {}, nil
  root = clean(root)
  for _, line in ipairs(old) do
    local item = parse(line)
    local key = vim.fn.tolower(item.path)
    if item.path ~= "" and item.path ~= "." .. separator and not seen[key] then
      seen[key] = true
      if same_path(item.path, root) then project = item end
      table.insert(projects, item)
    end
  end
  local is_new = not project
  project = project or { path = root }
  if is_new or to_top then
    projects = vim.tbl_filter(function(item) return item ~= project end, projects)
    table.insert(projects, 1, project)
  end

  set_id(project, projects)
  for _, item in ipairs(projects) do
    if not item.id and vim.fn.isdirectory(item.path) == 1 then set_id(item, projects) end
  end
  -- Another path with this id is where the project was before it moved
  projects = vim.tbl_filter(function(item) return item == project or item.id ~= project.id end, projects)

  local new = vim.tbl_map(format, projects)
  -- Don't change the file while the list has unsaved edits
  local buf = vim.fn.bufnr(list_file)
  if vim.deep_equal(old, new) or buf ~= -1 and vim.bo[buf].modified then return project end
  vim.fn.writefile(new, list_file)
  if buf ~= -1 then vim.cmd("checktime " .. buf) end   -- show the new list if it is open
  if is_new then print("Project Added to " .. list_file) end
  return project
end

-- The folder of a project in main_folder, named name_id. After a rename of the project,
-- the folder gets the new name too.
local function folder(project)
  local name = vim.fs.normalize(project.path, { expand_env = false }):gsub("/$", ""):match("[^/]+$") or "root"
  local path = main_folder .. "/" .. name:gsub(":", "") .. "_" .. project.id
  if vim.fn.isdirectory(path) == 1 then return path end
  local old = find_folder(project.id)
  if old and not vim.uv.fs_rename(old, path) then return old end   -- in use: rename it another time
  return path
end

-- ==================== For lua/bookmarks.lua ====================

-- The folder in main_folder for the project at root
local function folder_of(root)
  return folder(add(root))
end

-- All projects in the list that have an id: their path, and their folder in main_folder
local function list()
  local result = {}
  for _, line in ipairs(read_list()) do
    local project = parse(line)
    if project.id then
      table.insert(result, { root = vim.fs.normalize(project.path, { expand_env = false }), folder = folder(project) })
    end
  end
  return result
end

-- ==================== The commands ====================

local function add_project()
  local file = vim.fs.normalize(vim.api.nvim_buf_get_name(0))
  if vim.bo.buftype == "terminal" or file:lower() == vim.fs.normalize(list_file):lower() then return end

  local dir = vim.fn.getcwd()
  if file ~= "" and vim.fn.isdirectory(file) == 1 then
    dir = file   -- this window shows a folder
  elseif vim.bo.buftype == "" and file ~= "" then
    dir = vim.fs.dirname(file)
  end
  if vim.fn.isdirectory(dir) == 0 then return end

  local root = find_root((vim.fs.normalize(dir)))
  if root then add(root, true) end
end

-- Close the list. With unsaved edits, only warn and return false.
local function close_list()
  if vim.bo.modified then
    vim.notify("Unsaved changes. :wq saves and closes, :q! closes without saving", vim.log.levels.WARN)
    return false
  end
  vim.api.nvim_win_close(float, false)
  return true
end

local function show_projects()
  if float and vim.api.nvim_win_is_valid(float) then
    return vim.api.nvim_set_current_win(float)
  end
  read_list()   -- creates the file if missing
  local previous = require("code_window")()

  local buf = vim.fn.bufadd(list_file)
  vim.bo[buf].buflisted = false
  vim.bo[buf].bufhidden = "wipe"   -- forget the buffer when the window closes
  vim.bo[buf].swapfile = false

  local height = math.max(1, math.floor(vim.o.lines * 0.3))
  float = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = math.min(math.floor(vim.o.columns * 0.98), vim.o.columns - 3),   -- leave room for the border
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = 1,
    border = "single",
    style = "minimal",
  })
  -- [0] means: only this window, new windows keep the normal settings
  vim.wo[float][0].cursorline = true
  vim.wo[float][0].signcolumn = "no"
  vim.wo[float][0].winhighlight = "NormalFloat:MyProjectFloat"
  vim.fn.matchadd("MyProjectPath", [[^\s*\zs\S.\{-}\ze\(\s\+id=[0-9A-Za-z-]\+\)\?\s*$]])
  vim.fn.matchadd("Comment", [[\sid=[0-9A-Za-z-]\+\s*$]])

  require("keymaps").projects(buf, close_list, function()
    local path = parse(vim.api.nvim_get_current_line()).path
    if vim.fn.isdirectory(path) == 0 then return print("Invalid project format!") end
    if not close_list() then return end
    if vim.api.nvim_win_is_valid(previous) then vim.api.nvim_set_current_win(previous) end
    -- "hide" keeps unsaved changes of the file that was in this window
    vim.cmd("hide edit " .. vim.fn.fnameescape(path))
    require("tree_file").open(path)
  end)
end

-- Files only, not help pages or other special buffers
vim.api.nvim_create_autocmd("BufRead", {
  callback = function()
    if vim.bo.buftype == "" then add_project() end
  end,
})
vim.api.nvim_create_user_command("AddMyProject", add_project, {})
vim.api.nvim_create_user_command("MyProjects", show_projects, {})

-- lua/module_search.lua and lua/tree_file.lua use find_root, lua/bookmarks.lua uses all of them
return { find_root = find_root, folder_of = folder_of, list = list, main_folder = main_folder }
