-- Recent files: the files you used last, also after Neovim restarts.
-- Loaded by require("recent_files") in init.lua. The keys are in lua/keymaps.lua.
--
-- ======================= HOW TO USE =========================
-- :RecentFiles   open the list at the bottom, with the last used file first
--
-- In the list:
--   Enter      open the file; the list stays open
--   s          open the file in a split on the right; the list stays open
--   dd         remove the file from the list; the file itself stays
--   d          with selected lines (V): remove all these files from the list
--   /          go to the filter
--   q or Esc   close the list
-- In the filter, type words in any order. A capital letter makes it match case:
--   Up, Down   pick a file
--   Enter      open it; the list stays open
--   Esc        go to the list
--
-- The list is saved each time you go to another file, and all open Neovims share it.
-- The first time, it starts with the old files that Neovim itself remembers.
-- ============================================================

-- ==================== EDIT SETTINGS HERE ====================
local MAX_FILES = 200      -- older files are forgotten
local WIDTH_PART = 0.9     -- part of the screen the window covers
local HEIGHT_PART = 0.25
-- ============================================================

local ListWindow = require("list_window")
local Result = require("result")
local Utils = require("utils")

local STATE_FOLDER = vim.fs.normalize(vim.fn.stdpath("state"))
local LIST_FILE = STATE_FOLDER .. "/recent_files.txt"
local g_lastAdded     -- the file on line 1, so going back to it doesn't write again
local g_window        -- the open window, or nil
local g_paths = {}    -- all files
local g_shown = {}    -- the files in the list
local g_splitWin      -- the last split that "s" opened

-- ==================== The saved list ====================

-- Not for addresses such as explorer://, and not for files of Git, such as a commit message
---@param path string
---@return boolean
local function isWanted(path)
  local result = path ~= "" and not path:find("://", 1, true) and not path:find("/.git/", 1, true)

  return result
end

---@return string[]
local function readList()
  local result
  if vim.fn.filereadable(LIST_FILE) == 1 then
    result = vim.fn.readfile(LIST_FILE)
  else
    local help = vim.fs.normalize(vim.env.VIMRUNTIME)
    result = vim.tbl_filter(function(path)
      return isWanted(path) and not vim.startswith(path, help)
    end, vim.tbl_map(Utils.normalize, vim.v.oldfiles))
  end

  return result
end

-- Write a new file and rename it, so another Neovim never reads half a list
---@param paths string[]
local function writeList(paths)
  vim.fn.mkdir(STATE_FOLDER, "p")
  local new = LIST_FILE .. "." .. vim.fn.getpid()
  vim.fn.writefile(vim.list_slice(paths, 1, MAX_FILES), new)
  local isRenamed, problem = vim.uv.fs_rename(new, LIST_FILE)
  if not isRenamed then
    vim.uv.fs_unlink(new)
    Utils.warn("Can't save the recent files: " .. problem)
  end
end

-- The list without these files
---@param paths string[]
---@param removed string[]
---@return string[]
local function without(paths, removed)
  local result
  local keys = {}
  for _, path in ipairs(removed) do
    keys[Utils.keyOf(path)] = true
  end
  result = vim.tbl_filter(function(path) return not keys[Utils.keyOf(path)] end, paths)

  return result
end

-- Put the file of a buffer on line 1
---@param buf integer
local function add(buf)
  if vim.bo[buf].buftype ~= "" then
    return
  end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" or name == g_lastAdded then
    return
  end
  local path = Utils.normalize(name)
  if not isWanted(path) or vim.fn.filereadable(path) == 0 then
    return
  end
  g_lastAdded = name
  local old = readList()
  if old[1] ~= path or vim.fn.filereadable(LIST_FILE) == 0 then
    writeList(vim.list_extend({ path }, without(old, { path })))
  end
end

-- ==================== The window ====================

-- The files that have all words of the filter, one line for each
---@param filter Filter
---@return string[]
local function buildLines(filter)
  local result = {}
  g_shown = {}
  for _, path in ipairs(g_paths) do
    local line = Utils.toSystemPath(vim.fn.fnamemodify(path, ":~:."))
    if Utils.hasWords(filter.ignoreCase and vim.fn.tolower(line) or line, filter.words) then
      table.insert(g_shown, path)
      table.insert(result, " " .. line)
    end
  end

  return result
end

-- The buffer for the file on the line of the cursor. Warns when the file is gone.
---@return Result # value: integer
local function selectedBuffer()
  local result
  local path = g_shown[g_window:line()]
  if not path then
    result = Result.failure(Result.ErrorCode.NotFound, "The list is empty")
  elseif vim.fn.filereadable(path) == 0 then
    result = Result.failure(Result.ErrorCode.NotFound, "File not found: " .. path)
    Utils.warn(result.message)
  else
    result = Result.success(Utils.addBuffer(path), "Found the selected file.")
  end

  return result
end

-- Open the selected file in the window the list was opened from, and stay in the list
local function openFile()
  g_window:update()
  local buf = selectedBuffer()
  if not buf.isSuccess then
    return
  end
  if not vim.api.nvim_win_is_valid(g_window.state_targetWin) then
    Utils.warn("The window for the file is closed")
    return
  end
  Utils.showBuffer(g_window.state_targetWin, buf.value)
  add(buf.value)   -- the cursor doesn't go there, so BufEnter doesn't add it
end

-- Open the selected file in a split on the right, and stay in the list
local function openRight()
  local buf = selectedBuffer()
  if not buf.isSuccess then
    return
  end
  -- The next split goes to the right of the last one
  local left = g_splitWin and vim.api.nvim_win_is_valid(g_splitWin) and g_splitWin or g_window.state_targetWin
  local split = Utils.openSplit(buf.value, left, "right")
  if split.isSuccess then
    g_splitWin = split.value
    add(buf.value)   -- the cursor doesn't go there, so BufEnter doesn't add it
  else
    Utils.warn(split.message)
  end
end

-- Remove the file on the line of the cursor, or all selected files, from the list
local function remove()
  local lines = Utils.takeSelectedLines()
  local removed = vim.list_slice(g_shown, lines.first, lines.last)
  if #removed == 0 then
    return
  end
  writeList(without(readList(), removed))
  g_paths = readList()
  g_window:show()
  g_window:goToLine(lines.first)
end

local function open()
  if g_window then
    g_window:focus()
    return
  end
  g_paths = readList()
  g_window = ListWindow.new({
    title = "Recent files",
    hint = " /: filter | Enter: open | s: open right | dd, or d on a selection: remove from list | q: close ",
    widthPart = WIDTH_PART,
    heightPart = HEIGHT_PART,
    isAtBottom = true,
    setKeys = require("keymaps").recentFiles,
    actions = { open = openFile, openRight = openRight, remove = remove },
    buildLines = buildLines,
    onClose = function() g_window, g_paths, g_shown, g_splitWin = nil, {}, {}, nil end,
  })
  g_window:open()
end

-- BufWritePost is for a new file, which exists only after the first save
vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost" }, { callback = function(ev) add(ev.buf) end })
vim.api.nvim_create_user_command("RecentFiles", open, {})
