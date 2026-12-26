-- Finds the window for a file when a list opens: the current one, but never the project tree.
-- Loaded by the modules with a list, such as lua/buffers.lua and lua/my_projects.lua.

return function()
  local current = vim.api.nvim_get_current_win()
  if not vim.wo[current].winfixbuf then return current end
  -- The window before the tree, else the first one that can show a file
  local wins = vim.api.nvim_tabpage_list_wins(0)
  table.insert(wins, 1, vim.fn.win_getid(vim.fn.winnr("#")))
  for _, win in ipairs(wins) do
    if win ~= 0 and not vim.wo[win].winfixbuf then return win end
  end
  return current
end
