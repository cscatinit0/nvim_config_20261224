-- Remembers recent project folders in a text file, newest first.
-- Opening a file adds its project. :AddMyProject adds it by hand.
-- :MyProjects shows the list: Enter opens a project, q or Esc closes.
-- With unsaved edits they only warn: use :wq to save, or :q! to drop the edits.
-- Loaded by require("my_projects") in init.lua.

-- ==================== EDIT SETTINGS HERE ====================
local path_color = "#999900"           -- dark yellow
local background = "#1c1c1c"           -- dark gray, inside the list window
local list_file = "~/MyProjects.txt"
local max_up = 15                      -- how many folders to go up when looking for a project
-- A folder with one of these is a project (Lua patterns, lower case)
local markers = { "%.sln$", "^%.git$", "^package%.json$", "^makefile$", "%.root$" }
-- ============================================================

list_file = vim.fn.fnamemodify(list_file, ":p")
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

local function add_project()
  local file = vim.fs.normalize(vim.api.nvim_buf_get_name(0))
  if vim.bo.buftype == "terminal" or file:lower() == vim.fs.normalize(list_file):lower() then return end

  local dir = vim.fn.getcwd()
  if vim.bo.filetype == "oil" then
    dir = require("oil").get_current_dir() or dir
  elseif vim.bo.buftype == "" and file ~= "" then
    dir = vim.fs.dirname(file)
  end
  if vim.fn.isdirectory(dir) == 0 then return end

  local root = find_root((vim.fs.normalize(dir)))
  if not root then return end
  root = clean(root)

  -- Put the project on line 1, then the other lines without duplicates
  local old = read_list()
  local new = { root }
  local seen = { [vim.fn.tolower(root)] = true }
  local is_new = true
  for _, line in ipairs(old) do
    local path = clean(line)
    local key = vim.fn.tolower(path)
    if key == vim.fn.tolower(root) then is_new = false end
    if path ~= "" and path ~= "." .. separator and not seen[key] then
      seen[key] = true
      table.insert(new, path)
    end
  end
  if vim.deep_equal(old, new) then return end   -- nothing changed, so don't write

  -- Don't change the file while the list has unsaved edits
  local buf = vim.fn.bufnr(list_file)
  if buf ~= -1 and vim.bo[buf].modified then return end
  vim.fn.writefile(new, list_file)
  if buf ~= -1 then vim.cmd("checktime " .. buf) end   -- show the new list if it is open
  if is_new then print("Project Added to " .. list_file) end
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
  local previous = vim.api.nvim_get_current_win()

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
  vim.fn.matchadd("MyProjectPath", [[\S.*]])

  local function map(key, action) vim.keymap.set("n", key, action, { buffer = buf, nowait = true }) end
  map("q", close_list)
  map("<Esc>", close_list)
  map("<CR>", function()
    local path = vim.trim(vim.api.nvim_get_current_line())
    if vim.fn.isdirectory(path) == 0 then return print("Invalid project format!") end
    if not close_list() then return end
    if vim.api.nvim_win_is_valid(previous) then vim.api.nvim_set_current_win(previous) end
    -- "hide" keeps unsaved changes of the file that was in this window
    vim.cmd("hide edit " .. vim.fn.fnameescape(path))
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

-- lua/module_search.lua uses this to find the project folder
return { find_root = find_root }
