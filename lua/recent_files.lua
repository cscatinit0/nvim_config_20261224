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
local max_files = 200      -- older files are forgotten
local width_part = 0.9     -- part of the screen the window covers
local height_part = 0.25
-- ============================================================

local state_folder = vim.fs.normalize(vim.fn.stdpath("state"))
local list_file = state_folder .. "/recent_files.txt"
local last_added   -- the file on line 1, so going back to it doesn't write again
local view         -- the open window: see open()

local function warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

-- ==================== The saved list ====================

-- Windows ignores case in paths
local function key_of(path)
  return vim.fn.has("win32") == 1 and vim.fn.tolower(path) or path
end

-- Not for addresses such as treefile://, and not for files of Git, such as a commit message
local function is_wanted(path)
  return path ~= "" and not path:find("://", 1, true) and not path:find("/.git/", 1, true)
end

local function read_list()
  if vim.fn.filereadable(list_file) == 1 then return vim.fn.readfile(list_file) end
  local help = vim.fs.normalize(vim.env.VIMRUNTIME)
  local paths = vim.tbl_map(function(path) return vim.fs.normalize(path, { expand_env = false }) end, vim.v.oldfiles)
  return vim.tbl_filter(function(path) return is_wanted(path) and not vim.startswith(path, help) end, paths)
end

-- Write a new file and rename it, so another Neovim never reads half a list
local function write_list(paths)
  vim.fn.mkdir(state_folder, "p")
  local new = list_file .. "." .. vim.fn.getpid()
  vim.fn.writefile(vim.list_slice(paths, 1, max_files), new)
  local ok, err = vim.uv.fs_rename(new, list_file)
  if ok then return end
  vim.uv.fs_unlink(new)
  warn("Can't save the recent files: " .. err)
end

-- The list without these files
local function without(paths, removed)
  local keys = {}
  for _, path in ipairs(removed) do keys[key_of(path)] = true end
  return vim.tbl_filter(function(path) return not keys[key_of(path)] end, paths)
end

-- Put the file of a buffer on line 1
local function add(buf)
  if vim.bo[buf].buftype ~= "" then return end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" or name == last_added then return end
  local path = vim.fs.normalize(name, { expand_env = false })
  if not is_wanted(path) or vim.fn.filereadable(path) == 0 then return end
  last_added = name
  local old = read_list()
  if old[1] == path and vim.fn.filereadable(list_file) == 1 then return end
  write_list(vim.list_extend({ path }, without(old, { path })))
end

-- ==================== The window ====================

-- Show the files that have all words of the filter
local function show()
  local filter = vim.api.nvim_buf_get_lines(view.bufs.input, 0, 1, false)[1]
  view.filter = filter
  local ignore_case = filter == vim.fn.tolower(filter)
  local words = vim.split(filter, "%s+", { trimempty = true })
  local lines = {}
  view.shown = {}
  for _, path in ipairs(view.paths) do
    local line = vim.fn.fnamemodify(path, ":~:.")
    if vim.fn.has("win32") == 1 then line = line:gsub("/", "\\") end
    local text = ignore_case and vim.fn.tolower(line) or line
    if vim.iter(words):all(function(word) return text:find(word, 1, true) end) then
      table.insert(view.shown, path)
      table.insert(lines, " " .. line)
    end
  end

  local list, win = view.bufs.list, view.wins.list
  vim.bo[list].modifiable = true
  vim.api.nvim_buf_set_lines(list, 0, -1, false, lines)
  vim.bo[list].modifiable = false
  vim.fn.clearmatches(win)
  for _, word in ipairs(words) do
    local pattern = (ignore_case and [[\V\c]] or [[\V\C]]) .. vim.fn.escape(word, [[\]])
    vim.fn.matchadd("Search", pattern, 10, -1, { window = win })
  end
  vim.api.nvim_win_set_cursor(win, { 1, 0 })
  vim.api.nvim_win_set_config(win, { title = " Recent files: " .. #lines .. " " })
end

-- After fast typing, the list can still be behind the filter
local function update()
  if vim.api.nvim_buf_get_lines(view.bufs.input, 0, 1, false)[1] ~= view.filter then show() end
end

local function close()
  if not view then return end
  local old = view
  view = nil
  local win = vim.api.nvim_get_current_win()
  if (win == old.wins.input or win == old.wins.list) and vim.api.nvim_win_is_valid(old.win) then
    vim.api.nvim_set_current_win(old.win)
  end
  for _, part in pairs(old.wins) do
    if vim.api.nvim_win_is_valid(part) then vim.api.nvim_win_close(part, true) end
  end
end

-- After :q in one part, or after going to another window
local function after_leave()
  if not view then return end
  local wins, win = view.wins, vim.api.nvim_get_current_win()
  local both_open = vim.api.nvim_win_is_valid(wins.input) and vim.api.nvim_win_is_valid(wins.list)
  if not both_open or (win ~= wins.input and win ~= wins.list) then close() end
end

-- The buffer for the file on the line of the cursor, or nil when there is none
local function selected_buffer()
  local path = view.shown[vim.api.nvim_win_get_cursor(view.wins.list)[1]]
  if not path then return end
  if vim.fn.filereadable(path) == 0 then return warn("File not found: " .. path) end
  local buf = vim.fn.bufadd(path)
  vim.bo[buf].buflisted = true
  return buf
end

-- Open the selected file in the window the list was opened from, and stay in the list
local function open_file()
  update()
  local buf = selected_buffer()
  if not buf then return end
  if not vim.api.nvim_win_is_valid(view.win) then return warn("The window for the file is closed") end
  vim.api.nvim_win_call(view.win, function() vim.cmd("normal! m'") end)   -- Ctrl-o goes back to this place
  vim.api.nvim_win_set_buf(view.win, buf)
  add(buf)   -- the cursor doesn't go there, so BufEnter doesn't add it
end

-- Open the selected file in a split on the right, and stay in the list
local function open_right()
  local buf = selected_buffer()
  if not buf then return end
  -- The next split goes to the right of the last one
  local left = view.split and vim.api.nvim_win_is_valid(view.split) and view.split or view.win
  local ok, win = pcall(vim.api.nvim_open_win, buf, false, { split = "right", win = left })
  if not ok then return warn(tostring(win)) end   -- for example, no room for another split
  view.split = win
  add(buf)   -- the cursor doesn't go there, so BufEnter doesn't add it
end

-- Remove the file on the line of the cursor, or all selected files, from the list
local function remove()
  local first, last = vim.fn.line("v"), vim.fn.line(".")   -- the same line without a selection
  if vim.fn.mode() ~= "n" then vim.cmd("normal! \27") end   -- end the selection
  first, last = math.min(first, last), math.max(first, last)
  local removed = vim.list_slice(view.shown, first, last)
  if #removed == 0 then return end
  write_list(without(read_list(), removed))
  view.paths = read_list()
  show()
  local line = math.min(first, vim.api.nvim_buf_line_count(view.bufs.list))
  vim.api.nvim_win_set_cursor(view.wins.list, { line, 0 })
end

-- Pick another file from the filter
local function move(step)
  local line = vim.api.nvim_win_get_cursor(view.wins.list)[1] + step
  line = math.max(1, math.min(line, vim.api.nvim_buf_line_count(view.bufs.list)))
  vim.api.nvim_win_set_cursor(view.wins.list, { line, 0 })
end

-- Open the window of one part
local function open_part(name, row, height, border, title)
  local width = math.max(1, math.floor(vim.o.columns * width_part) - 2)
  local win = vim.api.nvim_open_win(view.bufs[name], name == "list", {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = math.floor((vim.o.columns - width) / 2) - 1,
    border = border,
    title = title,
    style = "minimal",
  })
  vim.wo[win][0].wrap = false
  vim.wo[win][0].winfixbuf = true   -- never show another file in here
  -- Keep lua/word_highlight.lua from coloring words in here
  vim.wo[win][0].eventignorewin = "CursorMoved,InsertLeave,WinEnter"
  vim.wo[win][0].winhighlight = "NormalFloat:Normal,FloatBorder:Normal,FloatTitle:Normal"
  view.wins[name] = win
end

-- Create the text of the two parts, with their keys
local function create_parts()
  for _, name in ipairs({ "input", "list" }) do
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, callback = function() vim.schedule(after_leave) end })
    view.bufs[name] = buf
  end
  local input, list = view.bufs.input, view.bufs.list
  -- Also after a mouse click: no insert mode in the list
  vim.api.nvim_create_autocmd("BufEnter", { buffer = list, callback = function() vim.cmd.stopinsert() end })

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = input,
    callback = function()
      -- Keep the filter on one line, also after pasting several lines
      if vim.api.nvim_buf_line_count(input) > 1 then vim.api.nvim_buf_set_lines(input, 1, -1, false, {}) end
      update()
    end,
  })

  require("keymaps").recent_files(input, list, {
    open = open_file,
    open_right = open_right,
    remove = remove,
    move = move,
    close = close,
    go_to_list = function()
      update()
      vim.api.nvim_set_current_win(view.wins.list)
    end,
    go_to_filter = function()
      vim.api.nvim_set_current_win(view.wins.input)
      vim.cmd("startinsert!")   -- "!" types at the end of the filter
    end,
  })
end

local function open()
  if view then return vim.api.nvim_set_current_win(view.wins.list) end
  view = {
    win = require("code_window")(),   -- where the file opens
    paths = read_list(),                    -- all files
    shown = {},                             -- the files in the list
    bufs = {},                              -- the two parts: input, list
    wins = {},
  }
  create_parts()

  -- At the bottom, above the status line. 4 lines go to the filter and the borders.
  local height = math.max(1, math.floor(vim.o.lines * height_part) - 4)
  local status_line = vim.o.laststatus > 0 and 1 or 0
  local row = math.max(0, vim.o.lines - vim.o.cmdheight - status_line - height - 4)
  open_part("input", row, 1, { "┌", "─", "┐", "│", "", "", "", "│" },
    " /: filter | Enter: open | s: open right | dd, or d on a selection: remove from list | q: close ")
  open_part("list", row + 2, height, { "├", "─", "┤", "│", "┘", "─", "└", "│" }, " Recent files ")
  vim.wo[view.wins.list][0].cursorline = true
  show()
end

-- BufWritePost is for a new file, which exists only after the first save
vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost" }, { callback = function(ev) add(ev.buf) end })
vim.api.nvim_create_user_command("RecentFiles", open, {})
