-- All custom keys. Loaded by require("keymaps") in init.lua.
-- Keys at the top work everywhere. Keys inside a function work in one buffer only:
-- the function runs when a language server starts, or when that window opens.
-- The text after each key is what :Keymaps shows (lua/key_maps.lua).

-- Space is the "leader" key that starts custom shortcuts
vim.g.mapleader = " "

-- "own" has the line in this file for each key: own[buffer, or 0 for everywhere][text]
local M = { own = {} }

local function map(modes, key, action, text, opts)
  opts = vim.tbl_extend("force", opts or {}, { desc = text })
  local buf = opts.buffer or 0
  M.own[buf] = M.own[buf] or {}
  M.own[buf][text] = M.own[buf][text] or debug.getinfo(2, "l").currentline
  vim.keymap.set(modes, key, action, opts)
end

-- ==================== Everywhere ====================
map("n", "-", "<cmd>Oil<cr>", "File explorer in the current file's folder")
map("n", "<leader>s", "<cmd>Search<cr>", "Search window")
map("n", "<leader>m", function() require("bookmarks").toggle() end, "Mark the line, or remove its mark")
map("n", "<leader>e", vim.diagnostic.open_float, "Full error message")

-- Ctrl-\ Ctrl-e: list of errors, warnings, info and notes in all files (lua/error_list.lua)
map("n", "<C-\\><C-e>", function() require("error_list")() end, "List of errors and warnings")
-- Enter in this list shows the error in the code window, and the cursor stays in the list.
-- Other lists, such as references, keep the normal Enter.
function M.error_list(buf)
  map("n", "<CR>", function()
    return vim.w.quickfix_title == "Diagnostics" and "<CR><C-w>p" or "<CR>"
  end, "Show the error, and stay in the list", { buffer = buf, expr = true })
end
vim.api.nvim_create_autocmd("FileType", {
  pattern = "qf",
  callback = function(ev) M.error_list(ev.buf) end,
})

-- Ctrl-[ Ctrl-s: show the current file in the file explorer. WezTerm sends û for Ctrl-[
map("n", "û<C-s>", "<cmd>Oil<cr>", "Show the current file in the file explorer (Ctrl-[ Ctrl-S in WezTerm)")

-- Neovim maps K to hover info when a language server starts, but only if K has no map.
-- This one keeps Vim's own K. Hover info is on Ctrl-k Ctrl-i.
map("n", "K", "K", "Look up the word under the cursor (keywordprg)")

-- Space t opens a terminal; Esc Esc leaves typing mode in it
map("n", "<leader>t", "<cmd>botright 12split | terminal<cr>", "Terminal")
map("t", "<Esc><Esc>", [[<C-\><C-n>]], "Leave typing mode in the terminal")

-- Ctrl-k c: comment; Ctrl-k u: uncomment (Ctrl may stay held for the second key)
local comment = require("comment")
for _, key in ipairs({ "c", "<C-c>" }) do
  map({ "n", "x" }, "<C-k>" .. key, function() comment(true) end, "Comment the lines")
end
for _, key in ipairs({ "u", "<C-u>" }) do
  map({ "n", "x" }, "<C-k>" .. key, function() comment(false) end, "Uncomment the lines")
end

-- Ctrl-k Ctrl-d: format the file, or only the selection
map({ "n", "x" }, "<C-k><C-d>", function()
  -- Neovim formats the whole file for a Ctrl-v block, so select its lines instead
  if vim.fn.mode() == "\22" then vim.cmd("normal! V") end
  vim.lsp.buf.format()
end, "Format the file or the selection")

-- WezTerm sends þ for Ctrl-Space and ý for Ctrl-.
for _, key in ipairs({ "<C-Space>", "þ" }) do
  map("i", key, function() vim.lsp.completion.get() end, "Open the suggestion list (þ is Ctrl-Space in WezTerm)")
end
for _, key in ipairs({ "<C-.>", "ý" }) do
  map({ "n", "x", "i" }, key, function() vim.lsp.buf.code_action() end, "Code actions (ý is Ctrl-. in WezTerm)")
end

-- Suggestion list open: Enter accepts the selected item, or only closes the list.
-- Esc closes it and keeps what you typed. List closed: both keys work as usual.
map("i", "<CR>", function() return vim.fn.pumvisible() == 1 and "<C-y>" or "<CR>" end,
  "Accept the selected suggestion, or start a new line", { expr = true })
map("i", "<Esc>", function() return vim.fn.pumvisible() == 1 and "<C-e>" or "<Esc>" end,
  "Close the suggestion list, or leave insert mode", { expr = true })

-- ==================== After a language server starts (init.lua) ====================
function M.lsp(buf)
  local opts = { buffer = buf }
  map("n", "gd", vim.lsp.buf.definition, "Go to definition", opts)
  map("n", "<F12>", vim.lsp.buf.definition, "Go to definition", opts)
  map("n", "<C-k><C-i>", vim.lsp.buf.hover, "Hover info", opts)
end

-- ==================== In the projects list (lua/my_projects.lua) ====================
function M.projects(buf, close, open)
  local opts = { buffer = buf, nowait = true }
  map("n", "q", close, "Close the list", opts)
  map("n", "<Esc>", close, "Close the list", opts)
  map("n", "<CR>", open, "Open the project", opts)
end

-- ==================== In the bookmarks window (lua/bookmarks.lua) ====================
-- "run" holds the functions of the bookmarks window
function M.bookmarks(input, list, scope_count, run)
  local both = { "n", "i" }
  for buf, modes in pairs({ [input] = both, [list] = "n" }) do   -- the list keeps its typing keys
    local opts = { buffer = buf, nowait = true }
    for i = 1, math.min(scope_count, 9) do
      map(modes, "<M-" .. i .. ">", function() run.select_scope(i) end, "Search in scope " .. i, opts)
    end
    map(modes, "<Tab>", function() run.next_scope(1) end, "Next scope", opts)
    map(modes, "<S-Tab>", function() run.next_scope(-1) end, "Previous scope", opts)
    map("n", "<CR>", run.open_bookmark, "Open the bookmark", opts)
  end

  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, "Next line of the list", opts)
  map(both, "<Up>", function() run.move(-1) end, "Previous line of the list", opts)
  map(both, "<Esc>", run.go_to_list, "Go to the list", opts)
  -- Leave insert mode first, so the cursor lands exactly on the line
  map("i", "<CR>", [[<C-\><C-n><CR>]], "Open the selected line", { buffer = input, remap = true })

  opts = { buffer = list, nowait = true }
  map("n", "/", run.go_to_filter, "Go to the filter", opts)
  map("n", "q", run.close, "Close the window", opts)
  map("n", "<Esc>", run.close, "Close the window", opts)
end

-- ==================== In the :Keymaps window (lua/key_maps.lua) ====================
-- "run" holds the functions of that window
function M.key_maps(input, list, run)
  local both = { "n", "i" }
  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, "Next line of the list", opts)
  map(both, "<Up>", function() run.move(-1) end, "Previous line of the list", opts)
  map(both, "<PageDown>", function() run.move_page(1) end, "Next page of the list", opts)
  map(both, "<PageUp>", function() run.move_page(-1) end, "Previous page of the list", opts)
  map(both, "<CR>", run.open, "Show where the key is defined, or its help", opts)
  map(both, "<Esc>", run.go_to_list, "Go to the list", opts)

  opts = { buffer = list, nowait = true }
  map("n", "<CR>", run.open, "Show where the key is defined, or its help", opts)
  map("n", "/", run.go_to_filter, "Go to the filter", opts)
  map("n", "q", run.close, "Close the window", opts)
  map("n", "<Esc>", run.close, "Close the window", opts)
end

-- ==================== In the search window (lua/module_search.lua) ====================
-- "run" holds the functions of the search window
function M.search(input, results, scope_count, run)
  local both = { "n", "i" }
  for _, buf in ipairs({ input, results }) do
    local opts = { buffer = buf, nowait = true }
    for i = 1, math.min(scope_count, 9) do
      map(both, "<M-" .. i .. ">", function() run.select_scope(i) end, "Search in scope " .. i, opts)
    end
    map(both, "<Tab>", function() run.next_scope(1) end, "Next scope", opts)
    map(both, "<S-Tab>", function() run.next_scope(-1) end, "Previous scope", opts)
    map(both, "<M-c>", run.change_case, "Match case on or off", opts)
    map(both, "<M-r>", run.change_regex, "Regex on or off", opts)
    map("n", "<CR>", run.open_result, "Open the result", opts)
  end

  local opts = { buffer = input, nowait = true }
  map(both, "<Down>", function() run.move(1) end, "Next line of the list", opts)
  map(both, "<Up>", function() run.move(-1) end, "Previous line of the list", opts)
  map(both, "<PageDown>", function() run.move_page(1) end, "Next page of the list", opts)
  map(both, "<PageUp>", function() run.move_page(-1) end, "Previous page of the list", opts)
  map(both, "<Esc>", run.go_to_results, "Go to the results", opts)
  -- Leave insert mode first, so the cursor lands exactly on the match
  map("i", "<CR>", [[<C-\><C-n><CR>]], "Open the selected line", { buffer = input, remap = true })

  opts = { buffer = results, nowait = true }
  -- These don't close the search: only :q! does
  map("n", "<Esc>", "<Nop>", "Does nothing here (:q! closes)", opts)
  map("n", "q", "<Nop>", "Does nothing here (:q! closes)", opts)
  map("n", "i", run.go_to_input, "Go to the search text", opts)
  map("n", "a", run.go_to_input, "Go to the search text", opts)
end

return M
