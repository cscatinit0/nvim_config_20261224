-- :ReloadNeovim restarts Neovim with the new config and opens the same files again.
-- Loaded by require("reload") in init.lua.

local session = vim.fs.normalize(vim.fn.stdpath("state")) .. "/reload.vim"

vim.api.nvim_create_user_command("ReloadNeovim", function()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].modified and vim.bo[buf].buftype ~= "terminal" then
      return vim.notify("Unsaved changes. Save with :wa, then reload", vim.log.levels.WARN)
    end
  end

  -- Save the open files and splits
  vim.fn.mkdir(vim.fs.dirname(session), "p")
  vim.cmd("mksession! " .. vim.fn.fnameescape(session))

  -- After "nvim ." the restarted Neovim opens that folder again. Mixed with the restored
  -- files, it breaks their colors and LSP. So close it before restoring the files.
  local lines = vim.fn.readfile(session)
  table.insert(lines, 1, "silent! %bwipeout!")
  vim.fn.writefile(lines, session)

  -- "!" turns off the restore built into Neovim 0.13; version 0.12 has none
  local restart = vim.fn.has("nvim-0.13") == 1 and "restart! " or "restart "
  vim.cmd(restart .. "source " .. vim.fn.fnameescape(session))
end, {})
