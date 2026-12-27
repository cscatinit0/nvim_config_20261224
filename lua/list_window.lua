-- A window with a filter and a list below it, for :Buffers, :RecentFiles and :Keymaps.
-- Loaded by the modules with such a list. Each one gives the lines, the keys and their actions.

local Utils = require("utils")

---@class ListWindowOptions
---@field title string Shown above the list, with the number of lines.
---@field hint string Shown above the filter.
---@field widthPart number Part of the screen the window covers.
---@field heightPart number
---@field isAtBottom boolean Above the status line, or else in the middle.
---@field setKeys fun(input: integer, list: integer, actions: table<string, function>)
---@field actions table<string, function> The functions for the keys that only this list has.
---@field buildLines fun(filter: Filter): string[] The lines that have all words of the filter.
---@field onClose fun()

---@class ListWindow
---@field state_options ListWindowOptions
---@field state_targetWin integer The window the list was opened from, where files open.
---@field state_wins table<string, integer> The two parts: input, list.
---@field state_bufs table<string, integer>
---@field state_filterText string? The filter that the list shows now.
---@field state_isOpen boolean
local ListWindow = {}
ListWindow.__index = ListWindow

---@param options ListWindowOptions
---@return ListWindow
function ListWindow.new(options)
  local result = setmetatable({}, ListWindow)
  result.state_options = options
  result.state_targetWin = require("code_window")()
  result.state_wins = {}
  result.state_bufs = {}
  result.state_isOpen = false

  return result
end

-- Show the lines that have all words of the filter
function ListWindow:show()
  local list, win = self.state_bufs.list, self.state_wins.list
  self.state_filterText = Utils.firstLine(self.state_bufs.input)
  local filter = Utils.parseFilter(self.state_filterText)
  local lines = self.state_options.buildLines(filter)
  Utils.setLines(list, lines)
  vim.fn.clearmatches(win)
  Utils.highlightWords(win, filter)
  vim.api.nvim_win_set_cursor(win, { 1, 0 })
  vim.api.nvim_win_set_config(win, { title = (" %s: %d "):format(self.state_options.title, #lines) })
end

-- After fast typing, the list can still be behind the filter
function ListWindow:update()
  if Utils.firstLine(self.state_bufs.input) ~= self.state_filterText then
    self:show()
  end
end

function ListWindow:close()
  if not self.state_isOpen then
    return
  end
  self.state_isOpen = false
  self.state_options.onClose()
  Utils.closeWindows(self.state_wins, self.state_targetWin)
end

-- After :q in one part, or after going to another window
function ListWindow:closeAfterLeave()
  if not self.state_isOpen then
    return
  end
  local wins, current = self.state_wins, vim.api.nvim_get_current_win()
  local areBothOpen = vim.api.nvim_win_is_valid(wins.input) and vim.api.nvim_win_is_valid(wins.list)
  if not areBothOpen or (current ~= wins.input and current ~= wins.list) then
    self:close()
  end
end

-- Number of the line with the cursor
---@return integer
function ListWindow:line()
  local result = vim.api.nvim_win_get_cursor(self.state_wins.list)[1]

  return result
end

-- Go to this line, or to the last one when the list is shorter
---@param line integer
function ListWindow:goToLine(line)
  local last = vim.api.nvim_buf_line_count(self.state_bufs.list)
  vim.api.nvim_win_set_cursor(self.state_wins.list, { math.min(line, last), 0 })
end

function ListWindow:focus()
  vim.api.nvim_set_current_win(self.state_wins.list)
end

-- The functions for the keys: those of every list, and those of this one
---@return table<string, function>
function ListWindow:actions()
  local result
  local shared = {
    move = function(step) Utils.moveCursor(self.state_wins.list, step) end,
    movePage = function(step)
      Utils.moveCursor(self.state_wins.list, step * vim.api.nvim_win_get_height(self.state_wins.list))
    end,
    close = function() self:close() end,
    goToList = function()
      self:update()
      self:focus()
    end,
    goToFilter = function() Utils.typeIn(self.state_wins.input) end,
  }
  result = vim.tbl_extend("error", shared, self.state_options.actions)

  return result
end

-- Create the text of the two parts, with their keys
function ListWindow:createParts()
  for _, name in ipairs({ "input", "list" }) do
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    vim.api.nvim_create_autocmd("WinLeave", {
      buffer = buf,
      callback = function() vim.schedule(function() self:closeAfterLeave() end) end,
    })
    self.state_bufs[name] = buf
  end
  local input, list = self.state_bufs.input, self.state_bufs.list
  Utils.stopInsertIn(list)
  Utils.onFilterChange(input, function() self:update() end)
  self.state_options.setKeys(input, list, self:actions())
end

function ListWindow:open()
  local options = self.state_options
  self.state_isOpen = true
  self:createParts()

  -- 4 lines go to the filter and the borders
  local height = math.max(1, math.floor(vim.o.lines * options.heightPart) - 4)
  local row
  if options.isAtBottom then
    local statusLine = vim.o.laststatus > 0 and 1 or 0
    row = vim.o.lines - vim.o.cmdheight - statusLine - height - 4
  else
    row = math.floor((vim.o.lines - height - 4) / 2) - 1
  end
  row = math.max(0, row)
  local place = Utils.centerColumns(options.widthPart)
  self.state_wins.input = Utils.openFloat(self.state_bufs.input, false, vim.tbl_extend("error", place,
    { row = row, height = 1, border = Utils.BORDER_TOP, title = options.hint }))
  self.state_wins.list = Utils.openFloat(self.state_bufs.list, true, vim.tbl_extend("error", place,
    { row = row + 2, height = height, border = Utils.BORDER_BOTTOM, title = " " .. options.title .. " " }))
  vim.wo[self.state_wins.list][0].cursorline = true
  self:show()
end

return ListWindow
