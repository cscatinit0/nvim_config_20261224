-- Gives each kind of sign its own fixed place, left of the line numbers.
-- Without this, Neovim moves the signs of a line to the left, so their places change.
-- Also draws a vertical line on both sides of the line numbers.
-- Loaded by require("sign_column") in init.lua.

-- ==================== EDIT ORDER HERE ====================
-- One line for each place, from left to right, with the highlight groups of its signs.
-- A place is 2 characters wide. "signcolumn" in init.lua must have the same number of places.
local places = {
  {},                                                 -- all other signs
  { "GitAdded", "GitChanged", "GitDeleted" },         -- lua/git_signs.lua
  { "BookmarkSign" },                                 -- lua/bookmarks.lua
  { "DiagnosticSignInfo", "DiagnosticSignHint" },     -- info and hints
  { "DiagnosticSignWarn" },                           -- warnings
  { "DiagnosticSignError" },                          -- errors
}
-- =========================================================

local place_of = {}   -- highlight group -> number of its place
for i, groups in ipairs(places) do
  for _, group in ipairs(groups) do place_of[group] = i end
end
local empty = ("  "):rep(#places)

-- "%$" keeps the background of the cursor line
local border = "%$LineNr$│"
local bordered_number = border .. "%*%=%l" .. border .. "%* "

-- Neovim calls this for each screen line it draws, so keep it fast
function _G.sign_column()
  local win = vim.g.statusline_winid
  local number = vim.wo[win].number and bordered_number or "%*%=%l "
  if vim.wo[win].signcolumn == "no" then return "%C" .. number end
  local base = vim.v.relnum == 0 and vim.wo[win].cursorline and "%C%#CursorLineSign#" or "%C%#SignColumn#"
  if vim.v.virtnum ~= 0 then return base .. empty .. number end   -- the rest of a wrapped line

  local line = vim.v.lnum - 1
  local marks = vim.api.nvim_buf_get_extmarks(vim.api.nvim_win_get_buf(win), -1, { line, 0 }, { line, -1 },
    { type = "sign", details = true })
  if #marks == 0 then return base .. empty .. number end

  -- Two signs of one kind: show the one with the highest priority
  local shown = {}
  for _, mark in ipairs(marks) do
    local sign = mark[4]
    if sign.sign_text and not sign.invalid then
      local place = place_of[sign.sign_hl_group] or 1
      if not shown[place] or sign.priority > shown[place].priority then shown[place] = sign end
    end
  end
  local text = base
  for i = 1, #places do
    local sign = shown[i]
    if sign then
      -- "%$" keeps the background of the base color
      local color = sign.sign_hl_group and "%$" .. sign.sign_hl_group .. "$" or ""
      text = text .. color .. sign.sign_text:gsub("%%", "%%%%") .. base:sub(3)
    else
      text = text .. "  "
    end
  end
  return text .. number
end

vim.o.statuscolumn = "%!v:lua.sign_column()"
