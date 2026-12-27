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
local WIDTH_PART = 0.9    -- part of the screen the window covers
local HEIGHT_PART = 0.25
local MAX_NAME = 60       -- longer names push their text to the right
local MAX_TEXT = 300      -- cut a longer line of text
-- ============================================================

local ListWindow = require("list_window")
local Result = require("result")
local Utils = require("utils")

---@class BufferRow
---@field buf integer
---@field file string
---@field name string
---@field nameLower string
---@field flags string
---@field lines string[]? The text, after readText().
---@field linesLower string[]?
---@field text string?
---@field textLower string?

local g_window            -- the open window, or nil
local g_rows = {}         -- all buffers
local g_shown = {}        -- the buffers in the list, with the line that was found
local g_splitWin          -- the last split that "s" opened

-- ==================== The buffers ====================

-- All listed buffers, the last used one first
---@param current integer
---@return BufferRow[]
local function readBuffers(current)
  local result = {}
  local infos = vim.fn.getbufinfo({ buflisted = 1 })
  table.sort(infos, function(a, b)
    local isBefore
    if a.lastused ~= b.lastused then
      isBefore = a.lastused > b.lastused
    else
      isBefore = a.bufnr > b.bufnr
    end

    return isBefore
  end)
  for _, info in ipairs(infos) do
    local isCurrent = info.bufnr == current
    local name = info.name == "" and "[No Name]" or vim.fn.fnamemodify(info.name, ":~:.")
    -- "lastused" counts in seconds, so put the current buffer first here
    table.insert(result, isCurrent and 1 or #result + 1, {
      buf = info.bufnr,
      file = info.name,
      name = name,
      nameLower = vim.fn.tolower(name),
      flags = (isCurrent and ">" or " ") .. (info.changed == 1 and "+" or " "),
    })
  end

  return result
end

-- Read the text of a buffer once, when the filter first needs it
---@param row BufferRow
local function readText(row)
  if row.lines then
    return
  end
  -- A zero byte is a line break here, which would change the line numbers
  row.lines = vim.tbl_map(function(line) return (line:gsub("\n", " ")) end, Utils.bufferLines(row.buf))
  row.text = table.concat(row.lines, "\n")
  row.textLower = vim.fn.tolower(row.text)
  row.linesLower = vim.split(row.textLower, "\n", { plain = true })
end

-- Look for all words of the filter, in the name and one line together
---@param row BufferRow
---@param filter Filter
---@return Result # value: integer, the number of that line, or 0 when the name has all words
local function findWords(row, filter)
  local result = Result.failure(Result.ErrorCode.NotFound, "The buffer does not have these words")
  local name = filter.ignoreCase and row.nameLower or row.name
  local missing = vim.tbl_filter(function(word) return not name:find(word, 1, true) end, filter.words)
  if #missing == 0 then
    result = Result.success(0, "The name has all words.")
  else
    readText(row)
    -- Fast check, before going through the lines
    if Utils.hasWords(filter.ignoreCase and row.textLower or row.text, missing) then
      for number, line in ipairs(filter.ignoreCase and row.linesLower or row.lines) do
        if Utils.hasWords(line, missing) then
          result = Result.success(number, "A line has the other words.")
          break
        end
      end
    end
  end

  return result
end

-- ==================== The window ====================

-- The buffers that have all words of the filter, one line for each
---@param filter Filter
---@return string[]
local function buildLines(filter)
  local result
  g_shown = {}
  local width = 0
  for _, row in ipairs(g_rows) do
    local found = findWords(row, filter)
    if found.isSuccess then
      table.insert(g_shown, { row = row, line = found.value })
      width = math.max(width, math.min(MAX_NAME, vim.fn.strdisplaywidth(row.name)))
    end
  end
  result = vim.tbl_map(function(item)
    local line = item.row.flags .. " " .. item.row.name
    if item.line > 0 then
      local text = vim.trim((item.row.lines[item.line]:gsub("%c", " ")))
      local pad = (" "):rep(width - vim.fn.strdisplaywidth(item.row.name))
      line = line .. pad .. "  " .. item.line .. ": " .. vim.fn.strcharpart(text, 0, MAX_TEXT)
    end

    return line
  end, g_shown)

  return result
end

-- The buffer on the line of the cursor
---@return Result # value: { row: BufferRow, line: integer }
local function selected()
  local result
  local item = g_shown[g_window:line()]
  if not item then
    result = Result.failure(Result.ErrorCode.NotFound, "The list is empty")
  elseif not vim.api.nvim_buf_is_valid(item.row.buf) then
    result = Result.failure(Result.ErrorCode.InvalidInput, "This buffer is closed already")
  else
    result = Result.success(item, "Found the selected buffer.")
  end

  return result
end

-- Warn why there is no buffer, but not for an empty list
---@param failure Result
local function warnNotSelected(failure)
  if failure.code ~= Result.ErrorCode.NotFound then
    Utils.warn(failure.message)
  end
end

-- Show the buffer in this window, at the line that the filter found
---@param win integer
---@param line integer
local function goToFound(win, line)
  if line > 0 then
    Utils.goToLine(win, line)
  end
end

-- Show the selected buffer in the window the list was opened from, and stay in the list
local function openBuffer()
  g_window:update()
  local item = selected()
  local win = g_window.state_targetWin
  if not item.isSuccess then
    warnNotSelected(item)
  elseif not vim.api.nvim_win_is_valid(win) then
    Utils.warn("The window for the buffer is closed")
  else
    Utils.showBuffer(win, item.value.row.buf)
    goToFound(win, item.value.line)
  end
end

-- Open the selected buffer in a split on the right, and stay in the list
local function openRight()
  local item = selected()
  if not item.isSuccess then
    warnNotSelected(item)
    return
  end
  -- The next split goes to the right of the last one
  local left = g_splitWin and vim.api.nvim_win_is_valid(g_splitWin) and g_splitWin or g_window.state_targetWin
  local split = Utils.openSplit(item.value.row.buf, left, "right")
  if split.isSuccess then
    g_splitWin = split.value
    goToFound(g_splitWin, item.value.line)
  else
    Utils.warn(split.message)
  end
end

-- ==================== Close buffers ====================

-- A buffer to show instead of the closed ones: one of the list, or else a new one
---@param closing table<integer, boolean>
---@return integer
local function findOther(closing)
  local result
  for _, row in ipairs(g_rows) do
    if not closing[row.buf] and vim.fn.buflisted(row.buf) == 1 then
      result = row.buf
      break
    end
  end
  if not result then
    result = vim.api.nvim_create_buf(true, false)
    table.insert(g_rows, { buf = result })   -- the next closed buffer can use it too
  end

  return result
end

-- May this buffer be closed without losing something?
---@param buf integer
---@return Result # value: integer, the buffer
local function checkClosable(buf)
  local result
  local isTerminal = vim.bo[buf].buftype == "terminal"
  if isTerminal and vim.fn.jobwait({ vim.bo[buf].channel }, 0)[1] == -1 then
    result = Result.failure(Result.ErrorCode.UnsavedChanges, "terminal is still running")
  elseif not isTerminal and vim.bo[buf].modified then
    result = Result.failure(Result.ErrorCode.UnsavedChanges, "unsaved changes")
  else
    result = Result.success(buf, "The buffer has nothing to lose.")
  end

  return result
end

-- Close one buffer. Its windows stay open and show another buffer, if possible one that is
-- not in "closing".
---@param buf integer
---@param closing table<integer, boolean>
---@return Result # value: integer, the closed buffer
local function closeBuffer(buf, closing)
  local result
  if not vim.api.nvim_buf_is_valid(buf) then
    result = Result.success(buf, "The buffer was closed already.")
  else
    result = checkClosable(buf)
  end
  if result.isSuccess and vim.api.nvim_buf_is_valid(buf) then
    local wins = vim.fn.win_findbuf(buf)
    local other = #wins > 0 and findOther(closing)
    for _, win in ipairs(wins) do
      vim.api.nvim_win_set_buf(win, other)
    end
    local isClosed, problem = pcall(vim.cmd.bdelete, { count = buf })
    if not isClosed then
      result = Result.failure(Result.ErrorCode.Unknown, tostring(problem))
    end
  end

  return result
end

-- Close the buffer on the line of the cursor, or all buffers of the selected lines
local function closeSelected()
  local lines = Utils.takeSelectedLines()
  local items, closing, stillOpen = vim.list_slice(g_shown, lines.first, lines.last), {}, {}
  for _, item in ipairs(items) do
    closing[item.row.buf] = true
  end
  for _, item in ipairs(items) do
    local closed = closeBuffer(item.row.buf, closing)
    if not closed.isSuccess then
      table.insert(stillOpen, item.row.name .. " (" .. closed.message .. ")")
    end
  end
  g_rows = readBuffers(vim.api.nvim_win_get_buf(g_window.state_targetWin))
  g_window:show()
  g_window:goToLine(lines.first)
  if #stillOpen > 0 then
    Utils.warn("Not closed: " .. table.concat(stillOpen, ", "))
  end
end

local function open()
  if g_window then
    g_window:focus()
    return
  end
  g_window = ListWindow.new({
    title = "Buffers",
    hint = " /: filter names and text | Enter: show | s: open right | dd, or d on a selection: close buffer | q: close ",
    widthPart = WIDTH_PART,
    heightPart = HEIGHT_PART,
    isAtBottom = true,
    setKeys = require("keymaps").buffers,
    actions = { open = openBuffer, openRight = openRight, closeBuffers = closeSelected },
    buildLines = buildLines,
    onClose = function() g_window, g_rows, g_shown, g_splitWin = nil, {}, {}, nil end,
  })
  g_rows = readBuffers(vim.api.nvim_win_get_buf(g_window.state_targetWin))
  g_window:open()
end

vim.api.nvim_create_user_command("Buffers", open, {})
