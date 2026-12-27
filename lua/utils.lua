-- Functions that several modules use: messages, paths, buffers, windows and filters.
-- Loaded by the modules that need them. A function that only one module needs stays in that module.

local Result = require("result")

local Utils = {
  IS_WINDOWS = vim.fn.has("win32") == 1,
  -- Borders of windows that are stacked and share their lines
  BORDER_TOP = { "┌", "─", "┐", "│", "", "", "", "│" },
  BORDER_MIDDLE = { "├", "─", "┤", "│", "", "", "", "│" },
  BORDER_BOTTOM = { "├", "─", "┤", "│", "┘", "─", "└", "│" },
}

---@param text string
function Utils.warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

-- Set custom colors now, and again after a theme is loaded, because that clears them
---@param setColors fun()
function Utils.keepColors(setColors)
  setColors()
  vim.api.nvim_create_autocmd("ColorScheme", { callback = setColors })
end

-- Lower case. Much faster than tolower() for plain ASCII text, which most paths are.
---@param text string
---@return string
function Utils.lower(text)
  local result
  if text:find("[\128-\255]") then
    result = vim.fn.tolower(text)
  else
    result = text:lower()
  end

  return result
end

-- ==================== Paths ====================

-- "/" as separator. A name with "$" or "~" stays as it is.
---@param path string
---@return string
function Utils.normalize(path)
  local result = vim.fs.normalize(path, { expand_env = false })

  return result
end

-- The path as the system writes it, to show it
---@param path string
---@return string
function Utils.toSystemPath(path)
  local result = path
  if Utils.IS_WINDOWS then
    result = path:gsub("/", "\\")
  end

  return result
end

-- To compare paths: Windows ignores their case
---@param path string
---@return string
function Utils.keyOf(path)
  local result = path
  if Utils.IS_WINDOWS then
    result = Utils.lower(path)
  end

  return result
end

---@param a string
---@param b string
---@return boolean
function Utils.isSamePath(a, b)
  local result = a == b or Utils.keyOf(a) == Utils.keyOf(b)

  return result
end

---@param path string
---@param folder string
---@return boolean
function Utils.isInside(path, folder)
  local result
  local start = folder:gsub("/$", "") .. "/"
  result = Utils.isSamePath(path:sub(1, #start), start)

  return result
end

-- The lines of a file, or an empty list when it can't be read
---@param path string
---@param max integer? Read only this many lines.
---@return string[]
function Utils.readLines(path, max)
  local result = {}
  if vim.fn.filereadable(path) == 1 then
    result = max and vim.fn.readfile(path, "", max) or vim.fn.readfile(path)
  end

  return result
end

-- Folder of the current file, or the folder that this window shows, or else Neovim's own
---@return string
function Utils.currentDir()
  local result
  local name = vim.api.nvim_buf_get_name(0)
  if name ~= "" and vim.fn.isdirectory(name) == 1 then
    result = name
  elseif vim.bo.buftype == "" and name ~= "" then
    result = vim.fs.dirname(name)
  end
  if not result or vim.fn.isdirectory(result) == 0 then
    result = vim.fn.getcwd()
  end
  result = Utils.normalize(result)

  return result
end

-- ==================== Buffers ====================

-- Full path of a normal file buffer
---@param buf integer
---@return Result # value: string
function Utils.fileOf(buf)
  local result
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype == "" and name ~= "" and vim.fn.isdirectory(name) == 0 then
    result = Result.success(Utils.normalize(name), "Found the file of the buffer.")
  else
    result = Result.failure(Result.ErrorCode.NotFound, "This buffer is not a file")
  end

  return result
end

-- Text of a buffer, also when it is not loaded
---@param buf integer
---@return string[]
function Utils.bufferLines(buf)
  local result
  if vim.api.nvim_buf_is_loaded(buf) then
    result = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  else
    result = Utils.readLines(vim.api.nvim_buf_get_name(buf))
  end

  return result
end

-- The buffer for a file. It is in the list of buffers from now on.
---@param path string
---@return integer
function Utils.addBuffer(path)
  local result = vim.fn.bufadd(path)
  vim.bo[result].buflisted = true

  return result
end

-- Replace all lines of a buffer that can't be edited
---@param buf integer
---@param lines string[]
function Utils.setLines(buf, lines)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
end

-- First and last line of the selection, or the current line twice
---@return { first: integer, last: integer }
function Utils.selectedLines()
  local result
  local start, cursor = vim.fn.line("v"), vim.fn.line(".")
  result = { first = math.min(start, cursor), last = math.max(start, cursor) }

  return result
end

-- The same, and end the selection
---@return { first: integer, last: integer }
function Utils.takeSelectedLines()
  local result = Utils.selectedLines()
  if vim.fn.mode() ~= "n" then
    vim.cmd("normal! \27")
  end

  return result
end

-- ==================== Windows ====================

-- Width and column of a window in the middle that covers this part of the screen
---@param part number
---@return { width: integer, col: integer }
function Utils.centerColumns(part)
  local result
  local width = math.max(1, math.floor(vim.o.columns * part) - 2)
  result = { width = width, col = math.floor((vim.o.columns - width) / 2) - 1 }

  return result
end

-- Open a floating window for a list, a filter or scopes
---@param buf integer
---@param isEntered boolean
---@param config vim.api.keyset.win_config
---@return integer
function Utils.openFloat(buf, isEntered, config)
  local result = vim.api.nvim_open_win(buf, isEntered,
    vim.tbl_extend("keep", config, { relative = "editor", style = "minimal" }))
  -- [0] means: only this window, new windows keep the normal settings
  local options = vim.wo[result][0]
  options.wrap = false
  options.winfixbuf = true   -- never show another file in here
  -- Keep lua/word_highlight.lua from coloring words in here
  options.eventignorewin = "CursorMoved,InsertLeave,WinEnter"
  options.winhighlight = "NormalFloat:Normal,FloatBorder:Normal,FloatTitle:Normal"

  return result
end

-- Close these windows. When the cursor is in one of them, it goes to targetWin.
---@param wins table<string, integer>
---@param targetWin integer
function Utils.closeWindows(wins, targetWin)
  local current = vim.api.nvim_get_current_win()
  if vim.tbl_contains(vim.tbl_values(wins), current) and vim.api.nvim_win_is_valid(targetWin) then
    vim.api.nvim_set_current_win(targetWin)
  end
  for _, win in pairs(wins) do
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end
end

-- Move the cursor of a list up or down
---@param win integer
---@param step integer
function Utils.moveCursor(win, step)
  local last = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
  local line = vim.api.nvim_win_get_cursor(win)[1] + step
  vim.api.nvim_win_set_cursor(win, { math.max(1, math.min(line, last)), 0 })
end

-- Show a buffer in a window. Ctrl-o there goes back to the place before.
---@param win integer
---@param buf integer
function Utils.showBuffer(win, buf)
  vim.api.nvim_win_call(win, function() vim.cmd("normal! m'") end)
  vim.api.nvim_win_set_buf(win, buf)
end

-- Put the cursor on the first letter of a line, in the middle of the window
---@param win integer
---@param line integer
function Utils.goToLine(win, line)
  vim.api.nvim_win_call(win, function()
    vim.fn.cursor(line, 1)
    vim.cmd("normal! ^zvzz")
  end)
end

-- Show a buffer in a new split. The cursor stays where it is.
---@param buf integer
---@param win integer
---@param split "right"|"below"
---@return Result # value: integer, the new window
function Utils.openSplit(buf, win, split)
  local result
  local isOpened, new = pcall(vim.api.nvim_open_win, buf, false, { split = split, win = win })
  if isOpened then
    result = Result.success(new, "Opened a split.")
  else
    result = Result.failure(Result.ErrorCode.Unknown, tostring(new))   -- for example, no room for another split
  end

  return result
end

-- Also after a mouse click: no insert mode in this buffer
---@param buf integer
function Utils.stopInsertIn(buf)
  vim.api.nvim_create_autocmd("BufEnter", { buffer = buf, callback = function() vim.cmd.stopinsert() end })
end

-- ==================== Filters and scopes ====================

---@class Filter
---@field words string[]
---@field ignoreCase boolean

-- The text of a filter or search phrase
---@param buf integer
---@return string
function Utils.firstLine(buf)
  local result = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]

  return result
end

-- Go to the filter, and type at its end
---@param win integer
function Utils.typeIn(win)
  vim.api.nvim_set_current_win(win)
  vim.cmd("startinsert!")
end

-- Call onChange after each change of a filter. It stays one line, also after pasting several lines.
---@param buf integer
---@param onChange fun()
function Utils.onFilterChange(buf, onChange)
  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = buf,
    callback = function()
      if vim.api.nvim_buf_line_count(buf) > 1 then
        vim.api.nvim_buf_set_lines(buf, 1, -1, false, {})
      end
      onChange()
    end,
  })
end

-- The words of a filter, in any order. A capital letter makes it match case.
---@param text string
---@return Filter
function Utils.parseFilter(text)
  local result = {
    words = vim.split(text, "%s+", { trimempty = true }),
    ignoreCase = text == Utils.lower(text),
  }

  return result
end

-- This runs for each line of a list while you type, so it is a plain loop
---@param text string
---@param words string[]
---@return boolean
function Utils.hasWords(text, words)
  local result = true
  for _, word in ipairs(words) do
    if not text:find(word, 1, true) then
      result = false
      break
    end
  end

  return result
end

-- Color the words of the filter in a list
---@param win integer
---@param filter Filter
function Utils.highlightWords(win, filter)
  local start = filter.ignoreCase and [[\V\c]] or [[\V\C]]
  for _, word in ipairs(filter.words) do
    vim.fn.matchadd("Search", start .. vim.fn.escape(word, [[\]]), 10, -1, { window = win })
  end
end

-- The names of the scopes in one row, with a box around the selected one
---@param scopes { name: string }[]
---@param selected integer
---@return string[]
function Utils.scopeLines(scopes, selected)
  local result
  local top, middle, bottom = "", "", ""
  for i, scope in ipairs(scopes) do
    local label = " " .. i .. " - " .. scope.name .. " "
    if i == selected then
      local line = ("─"):rep(#label)
      top = top .. "┌" .. line .. "┐"
      middle = middle .. "│" .. label .. "│"
      bottom = bottom .. "└" .. line .. "┘"
    else
      local blank = (" "):rep(#label + 2)
      top, middle, bottom = top .. blank, middle .. " " .. label .. " ", bottom .. blank
    end
  end
  result = { top, middle, bottom }

  return result
end

return Utils
