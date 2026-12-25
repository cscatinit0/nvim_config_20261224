-- All custom keys. Loaded by require("keymaps") in init.lua.
-- Keys at the top work everywhere. Keys inside a function work in one buffer only:
-- the function runs when a language server starts, or when that window opens.

-- Space is the "leader" key that starts custom shortcuts
vim.g.mapleader = " "

local M = {}
local map = vim.keymap.set

-- ==================== Everywhere ====================
map("n", "-", "<cmd>Oil<cr>")                     -- file explorer: the current file's folder
map("n", "<leader>s", "<cmd>Search<cr>")          -- search window
map("n", "<leader>e", vim.diagnostic.open_float)  -- full error message

-- Ctrl-\ Ctrl-e: list of errors, warnings, info and notes in all files (lua/error_list.lua)
map("n", "<C-\\><C-e>", function() require("error_list")() end)
-- Enter in this list shows the error in the code window, and the cursor stays in the list.
-- Other lists, such as references, keep the normal Enter.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "qf",
  callback = function(ev)
    map("n", "<CR>", function()
      return vim.w.quickfix_title == "Diagnostics" and "<CR><C-w>p" or "<CR>"
    end, { buffer = ev.buf, expr = true })
  end,
})

-- Ctrl-[ Ctrl-s: show the current file in the file explorer. WezTerm sends û for Ctrl-[
map("n", "û<C-s>", "<cmd>Oil<cr>")

-- Neovim maps K to hover info when a language server starts, but only if K has no map.
-- This one keeps Vim's own K. Hover info is on Ctrl-k Ctrl-i.
map("n", "K", "K")

-- Space t opens a terminal; Esc Esc leaves typing mode in it
map("n", "<leader>t", "<cmd>botright 12split | terminal<cr>")
map("t", "<Esc><Esc>", [[<C-\><C-n>]])

-- Ctrl-k c: comment; Ctrl-k u: uncomment (Ctrl may stay held for the second key)
local comment = require("comment")
for _, key in ipairs({ "c", "<C-c>" }) do
  map({ "n", "x" }, "<C-k>" .. key, function() comment(true) end)
end
for _, key in ipairs({ "u", "<C-u>" }) do
  map({ "n", "x" }, "<C-k>" .. key, function() comment(false) end)
end

-- Ctrl-k Ctrl-d: format the file, or only the selection
map({ "n", "x" }, "<C-k><C-d>", function()
  -- Neovim formats the whole file for a Ctrl-v block, so select its lines instead
  if vim.fn.mode() == "\22" then vim.cmd("normal! V") end
  vim.lsp.buf.format()
end)

-- WezTerm sends þ for Ctrl-Space and ý for Ctrl-.
for _, key in ipairs({ "<C-Space>", "þ" }) do
  map("i", key, function() vim.lsp.completion.get() end)   -- open the suggestion list
end
for _, key in ipairs({ "<C-.>", "ý" }) do
  map({ "n", "x", "i" }, key, function() vim.lsp.buf.code_action() end)
end

-- Suggestion list open: Enter accepts the selected item, or only closes the list.
-- Esc closes it and keeps what you typed. List closed: both keys work as usual.
map("i", "<CR>", function() return vim.fn.pumvisible() == 1 and "<C-y>" or "<CR>" end, { expr = true })
map("i", "<Esc>", function() return vim.fn.pumvisible() == 1 and "<C-e>" or "<Esc>" end, { expr = true })

-- ==================== After a language server starts (init.lua) ====================
function M.lsp(buf)
  local opts = { buffer = buf }
  map("n", "gd", vim.lsp.buf.definition, opts)       -- go to definition
  map("n", "<F12>", vim.lsp.buf.definition, opts)    -- go to definition
  map("n", "<C-k><C-i>", vim.lsp.buf.hover, opts)    -- hover info
end

-- ==================== In the projects list (lua/my_projects.lua) ====================
function M.projects(buf, close, open)
  local opts = { buffer = buf, nowait = true }
  map("n", "q", close, opts)
  map("n", "<Esc>", close, opts)
  map("n", "<CR>", open, opts)
end

-- ==================== In the search window (lua/module_search.lua) ====================
-- "run" holds the functions of the search window
function M.search(input, results, scope_count, run)
  local both = { "n", "i" }
  for _, buf in ipairs({ input, results }) do
    local opts = { buffer = buf, nowait = true }
    for i = 1, math.min(scope_count, 9) do
      map(both, "<M-" .. i .. ">", function() run.select_scope(i) end, opts)
    end
    map(both, "<Tab>", function() run.next_scope(1) end, opts)
    map(both, "<S-Tab>", function() run.next_scope(-1) end, opts)
    map(both, "<M-c>", run.change_case, opts)
    map(both, "<M-r>", run.change_regex, opts)
    map("n", "<CR>", run.open_result, opts)
  end

  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, opts)
  map(both, "<Up>", function() run.move(-1) end, opts)
  map(both, "<PageDown>", function() run.move_page(1) end, opts)
  map(both, "<PageUp>", function() run.move_page(-1) end, opts)
  map(both, "<Esc>", run.go_to_results, opts)
  -- Leave insert mode first, so the cursor lands exactly on the match
  map("i", "<CR>", [[<C-\><C-n><CR>]], { buffer = input, remap = true })

  opts = { buffer = results, nowait = true }
  -- These don't close the search: only :q! does
  map("n", "<Esc>", "<Nop>", opts)
  map("n", "q", "<Nop>", opts)
  map("n", "i", run.go_to_input, opts)
  map("n", "a", run.go_to_input, opts)
end

return M
