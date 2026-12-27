-- :ReloadNeovim restarts Neovim with the new config and opens the same files again.
-- Loaded by require("reload") in init.lua.

local Utils = require("utils")

local SESSION = vim.fs.normalize(vim.fn.stdpath("state")) .. "/reload.vim"

vim.api.nvim_create_user_command("ReloadNeovim", function()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].modified and vim.bo[buf].buftype ~= "terminal" then
      Utils.warn("Unsaved changes. Save with :wa, then reload")
      return
    end
  end

  -- A session can't restore lists such as the error list: they come back as empty windows
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].buftype == "quickfix" then
      pcall(vim.api.nvim_win_close, win, true)   -- pcall: it may be the last window
    end
  end

  -- Save the open files and splits
  vim.fn.mkdir(vim.fs.dirname(SESSION), "p")
  vim.cmd("mksession! " .. vim.fn.fnameescape(SESSION))

  -- After "nvim ." the restarted Neovim opens that folder again. Mixed with the restored
  -- files, it breaks their colors and LSP. So close it before restoring the files.
  local lines = vim.fn.readfile(SESSION)
  table.insert(lines, 1, "silent! %bwipeout!")
  vim.fn.writefile(lines, SESSION)

  -- "!" turns off the restore built into Neovim 0.13; version 0.12 has none
  local restart = vim.fn.has("nvim-0.13") == 1 and "restart! " or "restart "
  vim.cmd(restart .. "source " .. vim.fn.fnameescape(SESSION))
end, {})
