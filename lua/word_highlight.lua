-- Highlights every copy of the word under the cursor, in all splits.
-- Also inside longer words: "My" is highlighted in "MyMethod".
-- :WordHighlight turns it on or off.
-- Loaded by require("word_highlight") in init.lua.

local Utils = require("utils")

-- ==================== EDIT SETTINGS HERE ====================
local BACKGROUND = "#20cccc"   -- cyan
local TEXT = "#000000"         -- black
local PARTIAL_LENGTH = 2       -- shorter words (like "i") match whole words only
-- ============================================================

local function setColor()
  vim.api.nvim_set_hl(0, "SameWord", { bg = BACKGROUND, fg = TEXT, ctermbg = 218, ctermfg = 16 })
end
Utils.keepColors(setColor)

local g_enabled = true
local g_current = ""   -- the highlighted word
local g_matches = {}   -- window -> highlight id

-- Remove the highlight from all windows
local function clear()
  for win, id in pairs(g_matches) do
    pcall(vim.fn.matchdelete, id, win)   -- pcall: the window may be closed
  end
  g_matches = {}
  g_current = ""
end

local function highlight()
  if not g_enabled or vim.b.no_word_highlight then
    return
  end
  -- \k is a word character; \%5c means "at column 5"
  local col = vim.fn.col(".")
  local word = vim.fn.matchstr(vim.fn.getline("."), [[\k*\%]] .. col .. [[c\k\+]])
  -- Stop if this word is already highlighted here
  if word == g_current and (word == "" or g_matches[vim.api.nvim_get_current_win()]) then
    return
  end
  clear()
  if word == "" then
    return
  end

  -- \C: match case, \V: plain text, \< \>: whole words only
  local pattern = [[\C\V]] .. word
  if vim.fn.strchars(word) < PARTIAL_LENGTH then
    pattern = [[\C\V\<]] .. word .. [[\>]]
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    -- Priority -1 keeps search results visible on top
    g_matches[win] = vim.fn.matchadd("SameWord", pattern, -1, -1, { window = win })
  end
  g_current = word
end

vim.api.nvim_create_autocmd({ "CursorMoved", "InsertLeave", "WinEnter" }, { callback = highlight })
vim.api.nvim_create_autocmd("InsertEnter", { callback = clear })

vim.api.nvim_create_user_command("WordHighlight", function()
  g_enabled = not g_enabled
  if g_enabled then
    highlight()
  else
    clear()
  end
end, {})
