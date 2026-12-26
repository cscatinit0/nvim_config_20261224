-- Open buffers: go to one, close it, or find it by its name or its text.
-- Loaded by require("buffers") in init.lua. The keys are in lua/keymaps.lua.
--
-- ======================= HOW TO USE =========================
-- :Buffers   open the list at the bottom, with the last used buffer first
--
-- In the list:
--   Enter      show the buffer; the list stays open
--   s          open the buffer in a split on the right; the list stays open
--   dd         close the buffer; one with unsaved changes stays open
--   d          with selected lines (V): close all these buffers
--   /          go to the filter
--   q or Esc   close the list
-- In the filter, type words in any order. A capital letter makes it match case:
--   Up, Down   pick a buffer
--   Enter      show it; the list stays open
--   Esc        go to the list
--
-- The filter searches the names and the text of the buffers, also text that is not saved yet.
-- The list then shows the first line that has the words, and Enter goes to that line.
-- "+" is a buffer with unsaved changes, and ">" is the one you came from.
-- ============================================================

-- ==================== EDIT SETTINGS HERE ====================
local width_part = 0.9    -- part of the screen the window covers
local height_part = 0.25
local max_name = 60       -- longer names push their text to the right
local max_text = 300      -- cut a longer line of text
-- ============================================================

local view   -- the open window: see open()

local function warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

-- ==================== The buffers ====================

-- All listed buffers, the last used one first
local function read_buffers()
  local infos = vim.fn.getbufinfo({ buflisted = 1 })
  table.sort(infos, function(a, b)
    if a.lastused ~= b.lastused then return a.lastused > b.lastused end
    return a.bufnr > b.bufnr
  end)
  local current = vim.api.nvim_win_get_buf(view.win)
  local rows = {}
  for _, info in ipairs(infos) do
    local name = info.name == "" and "[No Name]" or vim.fn.fnamemodify(info.name, ":~:.")
    local row = {
      buf = info.bufnr,
      file = info.name,
      name = name,
      name_lower = vim.fn.tolower(name),
      flags = (info.bufnr == current and ">" or " ") .. (info.changed == 1 and "+" or " "),
    }
    -- "lastused" counts in seconds, so put the current buffer first here
    if info.bufnr == current then table.insert(rows, 1, row) else table.insert(rows, row) end
  end
  return rows
end

-- Read the text of a buffer once, when the filter first needs it
local function read_text(row)
  if row.lines then return end
  local lines = {}
  if vim.api.nvim_buf_is_loaded(row.buf) then
    lines = vim.api.nvim_buf_get_lines(row.buf, 0, -1, false)
  elseif vim.fn.filereadable(row.file) == 1 then
    lines = vim.fn.readfile(row.file)
  end
  -- A zero byte is a line break here, which would change the line numbers
  row.lines = vim.tbl_map(function(line) return (line:gsub("\n", " ")) end, lines)
  row.text = table.concat(row.lines, "\n")
  row.text_lower = vim.fn.tolower(row.text)
  row.lines_lower = vim.split(row.text_lower, "\n", { plain = true })
end

-- Has the buffer all words, in its name and one line together?
-- Also returns the number of that line, or nil when the name has all words.
local function find_words(row, words, ignore_case)
  local name = ignore_case and row.name_lower or row.name
  local missing = vim.tbl_filter(function(word) return not name:find(word, 1, true) end, words)
  if #missing == 0 then return true end
  read_text(row)
  local text = ignore_case and row.text_lower or row.text
  for _, word in ipairs(missing) do   -- fast check, before going through the lines
    if not text:find(word, 1, true) then return false end
  end
  for number, line in ipairs(ignore_case and row.lines_lower or row.lines) do
    local all = true
    for _, word in ipairs(missing) do
      if not line:find(word, 1, true) then all = false break end
    end
    if all then return true, number end
  end
  return false
end

-- ==================== The window ====================

-- Show the buffers that have all words of the filter
local function show()
  local filter = vim.api.nvim_buf_get_lines(view.bufs.input, 0, 1, false)[1]
  view.filter = filter
  local ignore_case = filter == vim.fn.tolower(filter)
  local words = vim.split(filter, "%s+", { trimempty = true })
  view.shown = {}
  local width = 0
  for _, row in ipairs(view.rows) do
    local found, number = find_words(row, words, ignore_case)
    if found then
      table.insert(view.shown, { row = row, line = number })
      width = math.max(width, math.min(max_name, vim.fn.strdisplaywidth(row.name)))
    end
  end
  local lines = vim.tbl_map(function(item)
    local line = item.row.flags .. " " .. item.row.name
    if not item.line then return line end
    local text = vim.trim((item.row.lines[item.line]:gsub("%c", " ")))
    local pad = (" "):rep(width - vim.fn.strdisplaywidth(item.row.name))
    return line .. pad .. "  " .. item.line .. ": " .. vim.fn.strcharpart(text, 0, max_text)
  end, view.shown)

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
  vim.api.nvim_win_set_config(win, { title = " Buffers: " .. #lines .. " " })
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

-- The buffer on the line of the cursor, or nil when the list is empty
local function selected()
  return view.shown[vim.api.nvim_win_get_cursor(view.wins.list)[1]]
end

-- Go to the found line in this window, when the filter found one
local function go_to_line(win, line)
  if not line then return end
  vim.api.nvim_win_call(win, function()
    vim.fn.cursor(line, 1)
    vim.cmd("normal! ^zvzz")
  end)
end

-- Show the selected buffer in the window the list was opened from, and stay in the list
local function open_buffer()
  update()
  local item = selected()
  if not item then return end
  if not vim.api.nvim_buf_is_valid(item.row.buf) then return warn("This buffer is closed already") end
  if not vim.api.nvim_win_is_valid(view.win) then return warn("The window for the buffer is closed") end
  vim.api.nvim_win_call(view.win, function() vim.cmd("normal! m'") end)   -- Ctrl-o goes back to this place
  vim.api.nvim_win_set_buf(view.win, item.row.buf)
  go_to_line(view.win, item.line)
end

-- Open the selected buffer in a split on the right, and stay in the list
local function open_right()
  local item = selected()
  if not item then return end
  if not vim.api.nvim_buf_is_valid(item.row.buf) then return warn("This buffer is closed already") end
  -- The next split goes to the right of the last one
  local left = view.split and vim.api.nvim_win_is_valid(view.split) and view.split or view.win
  local ok, win = pcall(vim.api.nvim_open_win, item.row.buf, false, { split = "right", win = left })
  if not ok then return warn(tostring(win)) end   -- for example, no room for another split
  view.split = win
  go_to_line(win, item.line)
end

-- Close one buffer. Its windows stay open and show another buffer, if possible one that is
-- not in "closing". Returns the reason when the buffer has to stay open.
local function close_buffer(buf, closing)
  if not vim.api.nvim_buf_is_valid(buf) then return end
  if vim.bo[buf].buftype == "terminal" then
    if vim.fn.jobwait({ vim.bo[buf].channel }, 0)[1] == -1 then return "terminal is still running" end
  elseif vim.bo[buf].modified then
    return "unsaved changes"
  end

  local wins = vim.fn.win_findbuf(buf)
  if #wins > 0 then
    local other
    for _, row in ipairs(view.rows) do
      if not closing[row.buf] and vim.fn.buflisted(row.buf) == 1 then other = row.buf break end
    end
    if not other then
      other = vim.api.nvim_create_buf(true, false)
      table.insert(view.rows, { buf = other })   -- the next closed buffer can use it too
    end
    for _, win in ipairs(wins) do vim.api.nvim_win_set_buf(win, other) end
  end
  local ok, err = pcall(vim.cmd.bdelete, { count = buf })
  if not ok then return tostring(err) end
end

-- Close the buffers on these lines of the list
local function close_lines(first, last)
  local items, closing, open_still = vim.list_slice(view.shown, first, last), {}, {}
  for _, item in ipairs(items) do closing[item.row.buf] = true end
  for _, item in ipairs(items) do
    local reason = close_buffer(item.row.buf, closing)
    if reason then table.insert(open_still, item.row.name .. " (" .. reason .. ")") end
  end
  view.rows = read_buffers()
  show()
  local line = math.min(first, vim.api.nvim_buf_line_count(view.bufs.list))
  vim.api.nvim_win_set_cursor(view.wins.list, { line, 0 })
  if #open_still > 0 then warn("Not closed: " .. table.concat(open_still, ", ")) end
end

-- Close the buffer on the line of the cursor, or all buffers of the selected lines
local function close_selected()
  local first, last = vim.fn.line("v"), vim.fn.line(".")   -- the same line without a selection
  if vim.fn.mode() ~= "n" then vim.cmd("normal! \27") end   -- end the selection
  close_lines(math.min(first, last), math.max(first, last))
end

-- Pick another buffer from the filter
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

  require("keymaps").buffers(input, list, {
    open = open_buffer,
    open_right = open_right,
    close_buffers = close_selected,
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
    win = require("code_window")(),   -- where the buffer opens
    shown = {},                             -- the buffers in the list, with the line that was found
    bufs = {},                              -- the two parts: input, list
    wins = {},
  }
  view.rows = read_buffers()                -- all buffers
  create_parts()

  -- At the bottom, above the status line. 4 lines go to the filter and the borders.
  local height = math.max(1, math.floor(vim.o.lines * height_part) - 4)
  local status_line = vim.o.laststatus > 0 and 1 or 0
  local row = math.max(0, vim.o.lines - vim.o.cmdheight - status_line - height - 4)
  open_part("input", row, 1, { "┌", "─", "┐", "│", "", "", "", "│" },
    " /: filter names and text | Enter: show | s: open right | dd, or d on a selection: close buffer | q: close ")
  open_part("list", row + 2, height, { "├", "─", "┤", "│", "┘", "─", "└", "│" }, " Buffers ")
  vim.wo[view.wins.list][0].cursorline = true
  show()
end

vim.api.nvim_create_user_command("Buffers", open, {})
