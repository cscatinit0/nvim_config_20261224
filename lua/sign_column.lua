-- Gives each kind of sign its own fixed place, left of the line numbers.
-- Without this, Neovim moves the signs of a line to the left, so their places change.
-- Also draws a vertical line on both sides of the line numbers.
-- Loaded by require("sign_column") in init.lua.

-- ==================== EDIT ORDER HERE ====================
-- One line for each place, from left to right, with the highlight groups of its signs.
-- A place is 2 characters wide. "signcolumn" in init.lua must have the same number of places.
local PLACES = {
  {},                                                 -- all other signs
  { "GitAdded",           "GitChanged",        "GitDeleted" },   -- lua/git_signs.lua
  { "BookmarkSign" },                                 -- lua/bookmarks.lua
  { "DiagnosticSignInfo", "DiagnosticSignHint" },     -- info and hints
  { "DiagnosticSignWarn" },                           -- warnings
  { "DiagnosticSignError" },                          -- errors
}
-- =========================================================

local PLACE_OF = {}   -- highlight group -> number of its place
for i, groups in ipairs(PLACES) do
  for _, group in ipairs(groups) do
    PLACE_OF[group] = i
  end
end
local EMPTY = ("  "):rep(#PLACES)

-- "%$" keeps the background of the cursor line
local BORDER = "%$LineNr$│"
local BORDERED_NUMBER = BORDER .. "%*%=%l" .. BORDER .. "%* "

-- Neovim calls this for each screen line it draws, so keep it fast
---@return string
function _G.signColumn()
  local result

  local win = vim.g.statusline_winid
  local number = vim.wo[win].number and BORDERED_NUMBER or "%*%=%l "
  if vim.wo[win].signcolumn == "no" then
    result = "%C" .. number
  else
    local base = vim.v.relnum == 0 and vim.wo[win].cursorline and "%C%#CursorLineSign#" or "%C%#SignColumn#"
    if vim.v.virtnum ~= 0 then
      result = base .. EMPTY .. number
    else
      local line = vim.v.lnum - 1
      local marks = vim.api.nvim_buf_get_extmarks(vim.api.nvim_win_get_buf(win), -1, { line, 0 }, { line, -1 },
        { type = "sign", details = true })
      if #marks == 0 then
        result = base .. EMPTY .. number
      else
        -- Two signs of one kind: show the one with the highest priority
        local shown = {}
        for _, mark in ipairs(marks) do
          local sign = mark[4]
          if sign.sign_text and not sign.invalid then
            local place = PLACE_OF[sign.sign_hl_group] or 1
            if not shown[place] or sign.priority > shown[place].priority then
              shown[place] = sign
            end
          end
        end
        local text = base
        for i = 1, #PLACES do
          local sign = shown[i]
          if sign then
            -- "%$" keeps the background of the base color
            local color = sign.sign_hl_group and "%$" .. sign.sign_hl_group .. "$" or ""
            text = text .. color .. sign.sign_text:gsub("%%", "%%%%") .. base:sub(3)
          else
            text = text .. "  "
          end
        end
        result = text .. number
      end
    end
  end

  return result
end

vim.o.statuscolumn = "%!v:lua.signColumn()"
