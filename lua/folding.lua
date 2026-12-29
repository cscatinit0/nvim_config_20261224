-- Folds classes, methods, tags, rules and other blocks, in the languages that have a language server here.
-- The language server says where the folds are, so they appear when it is ready. Files open with all folds open.
-- Keys, all built into Neovim:
--   za       close or open the fold under the cursor
--   zc, zo   close, open
--   zM, zR   close all, open all
--   zj, zk   go to the next, previous fold
-- Loaded by require("folding") in init.lua.

-- ==================== EDIT SETTINGS HERE ====================
local FILETYPES = { "cs", "razor", "html", "css", "scss", "less", "lua" }
local OPEN_LEVELS = 99   -- folds deeper than this are closed when a file opens; 0 closes all
-- ============================================================

vim.o.foldlevelstart = OPEN_LEVELS
vim.o.foldtext = ""   -- a closed fold shows its first line in its normal colors, with dots after it

-- Fold options belong to a window, so set them each time a window shows a file
vim.api.nvim_create_autocmd({ "BufWinEnter", "FileType" }, {
  callback = function(ev)
    local win = vim.api.nvim_get_current_win()
    if vim.api.nvim_win_get_buf(win) == ev.buf and vim.bo[ev.buf].buftype == "" and not vim.wo[win].diff
      and vim.list_contains(FILETYPES, vim.bo[ev.buf].filetype) then
      -- [0]: only for this file, not for the next one in the same window
      vim.wo[win][0].foldmethod = "expr"
      vim.wo[win][0].foldexpr = "v:lua.vim.lsp.foldexpr()"
    end
  end,
})
