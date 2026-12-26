-- Highlights every copy of the word under the cursor, in all splits.
-- Also inside longer words: "My" is highlighted in "MyMethod".
-- :WordHighlight turns it on or off.
-- Loaded by require("word_highlight") in init.lua.

-- ==================== EDIT SETTINGS HERE ====================
local background = "#20cccc"   -- cyan
local text = "#000000"         -- black
local partial_length = 2       -- shorter words (like "i") match whole words only
-- ============================================================

local function set_color()
  vim.api.nvim_set_hl(0, "SameWord", { bg = background, fg = text, ctermbg = 218, ctermfg = 16 })
end
set_color()
-- Loading a theme clears custom colors, so set them again
vim.api.nvim_create_autocmd("ColorScheme", { callback = set_color })

local enabled = true
local current = ""   -- the highlighted word
local matches = {}   -- window -> highlight id

-- Remove the highlight from all windows
local function clear()
  for win, id in pairs(matches) do
    pcall(vim.fn.matchdelete, id, win)   -- pcall: the window may be closed
  end
  matches = {}
  current = ""
end

local function highlight()
  if not enabled or vim.b.no_word_highlight then return end
  -- \k is a word character; \%5c means "at column 5"
  local col = vim.fn.col(".")
  local word = vim.fn.matchstr(vim.fn.getline("."), [[\k*\%]] .. col .. [[c\k\+]])
  -- Stop if this word is already highlighted here
  if word == current and (word == "" or matches[vim.api.nvim_get_current_win()]) then return end
  clear()
  if word == "" then return end

  -- \C: match case, \V: plain text, \< \>: whole words only
  local pattern = [[\C\V]] .. word
  if vim.fn.strchars(word) < partial_length then pattern = [[\C\V\<]] .. word .. [[\>]] end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    -- Priority -1 keeps search results visible on top
    matches[win] = vim.fn.matchadd("SameWord", pattern, -1, -1, { window = win })
  end
  current = word
end

vim.api.nvim_create_autocmd({ "CursorMoved", "InsertLeave", "WinEnter" }, { callback = highlight })
vim.api.nvim_create_autocmd("InsertEnter", { callback = clear })

vim.api.nvim_create_user_command("WordHighlight", function()
  enabled = not enabled
  if enabled then highlight() else clear() end
end, {})
