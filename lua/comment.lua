-- Comments and uncomments lines. The keys are in lua/keymaps.lua, which loads this file.

local Utils = require("utils")

-- Neovim has no comment style for Razor files, so set one
vim.api.nvim_create_autocmd("FileType", {
  pattern = "razor",
  callback = function() vim.bo.commentstring = "@* %s *@" end,
})

-- Comment (add = true) or uncomment (add = false) the current or selected lines
---@param add boolean
local function comment(add)
  local left, right = vim.bo.commentstring:match("^(.-)%s*%%s%s*(.-)$")
  if not left then
    vim.notify("No comment style for this file type")
    return
  end
  local selection = Utils.selectedLines()
  local first, last = selection.first, selection.last
  local lines = vim.api.nvim_buf_get_lines(0, first - 1, last, false)

  -- Put all markers in one column: the smallest indent of the lines
  local indent = math.huge
  for _, line in ipairs(lines) do
    if line:find("%S") then
      indent = math.min(indent, #line:match("^%s*"))
    end
  end

  for i, line in ipairs(lines) do
    if add and line:find("%S") then
      local tail = right ~= "" and " " .. right or ""
      lines[i] = line:sub(1, indent) .. left .. " " .. line:sub(indent + 1) .. tail
    elseif not add then
      local space, code = line:match("^(%s*)" .. vim.pesc(left) .. " ?(.-) ?" .. vim.pesc(right) .. "%s*$")
      if space then
        lines[i] = space .. code
      end
    end
  end
  vim.api.nvim_buf_set_lines(0, first - 1, last, false, lines)
end

return comment
