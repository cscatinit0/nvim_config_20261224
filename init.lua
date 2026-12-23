-- Space is the "leader" key that starts custom shortcuts
vim.g.mapleader = " "

-- Editor options
vim.o.number      = true                    -- show line numbers
vim.o.signcolumn  = "yes"                   -- keep space for error markers
vim.o.expandtab   = true                    -- insert spaces instead of tabs
vim.o.shiftwidth  = 4                       -- indent by 4 spaces
vim.o.tabstop     = 4                       -- show a tab as 4 spaces
vim.o.ignorecase  = true                    -- ignore case when searching...
vim.o.smartcase   = true                    -- ...unless you type a capital letter
vim.o.undofile    = true                    -- keep undo history after closing a file
vim.o.clipboard   = "unnamedplus"           -- share the Windows clipboard
vim.o.completeopt = "menuone,noselect,popup"

-- File explorer: "nvim ." opens it, - opens the current file's folder
vim.pack.add({ "https://github.com/stevearc/oil.nvim" }, { confirm = false })
require("oil").setup({ delete_to_trash = true })  -- deleted files go to the Recycle Bin
vim.keymap.set("n", "-", "<cmd>Oil<cr>")

-- Runs only when a language server attaches to a file
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev)
    -- Show completions automatically while typing
    local client = assert(vim.lsp.get_client_by_id(ev.data.client_id))
    if client:supports_method("textDocument/completion") then
      vim.lsp.completion.enable(true, client.id, ev.buf, { autotrigger = true })
    end
    local function map(lhs, rhs) vim.keymap.set("n", lhs, rhs, { buffer = ev.buf }) end
    map("gd", vim.lsp.buf.definition)      -- gd: go to definition
    map("<leader>f", vim.lsp.buf.format)   -- Space f: format the file
    -- Ctrl-Space: open completion manually
    vim.keymap.set("i", "<C-Space>", vim.lsp.completion.get, { buffer = ev.buf })
  end,
})

-- Show errors at the end of the line; Space e shows the full message
vim.diagnostic.config({ virtual_text = true })
vim.keymap.set("n", "<leader>e", vim.diagnostic.open_float)

-- Space t opens a terminal; Esc Esc leaves typing mode in it
vim.keymap.set("n", "<leader>t", "<cmd>botright 12split | terminal<cr>")
vim.keymap.set("t", "<Esc><Esc>", [[<C-\><C-n>]])

-- Comment (add = true) or uncomment (add = false) the current or selected lines
local function comment(add)
  local left, right = vim.bo.commentstring:match("^(.-)%s*%%s%s*(.-)$")
  if not left then return vim.notify("No comment style for this file type") end
  local first, last = vim.fn.line("v"), vim.fn.line(".")
  if first > last then first, last = last, first end
  local lines = vim.api.nvim_buf_get_lines(0, first - 1, last, false)

  -- Put all markers in one column: the smallest indent of the lines
  local indent = math.huge
  for _, line in ipairs(lines) do
    if line:find("%S") then indent = math.min(indent, #line:match("^%s*")) end
  end

  for i, line in ipairs(lines) do
    if add and line:find("%S") then
      local tail = right ~= "" and " " .. right or ""
      lines[i] = line:sub(1, indent) .. left .. " " .. line:sub(indent + 1) .. tail
    elseif not add then
      local space, code = line:match("^(%s*)" .. vim.pesc(left) .. " ?(.-) ?" .. vim.pesc(right) .. "%s*$")
      if space then lines[i] = space .. code end
    end
  end
  vim.api.nvim_buf_set_lines(0, first - 1, last, false, lines)
end

-- Ctrl-k c: comment; Ctrl-k u: uncomment (Ctrl may stay held for the second key)
for _, key in ipairs({ "c", "<C-c>" }) do
  vim.keymap.set({ "n", "x" }, "<C-k>" .. key, function() comment(true) end)
end
for _, key in ipairs({ "u", "<C-u>" }) do
  vim.keymap.set({ "n", "x" }, "<C-k>" .. key, function() comment(false) end)
end

-- Neovim has no comment style for Razor files, so set one
vim.api.nvim_create_autocmd("FileType", {
  pattern = "razor",
  callback = function() vim.bo.commentstring = "@* %s *@" end,
})

-- Load the theme from colors/quiet_custom.vim
vim.cmd.colorscheme("quiet_custom")

-- Highlight copies of the word under the cursor (lua/word_highlight.lua)
require("word_highlight")

-- :Tabularize lines up selected text in columns (lua/tabularize.lua)
require("tabularize")

-- C# / Razor language server (lua/csharp_lsp.lua)
require("csharp_lsp")

-- Lua language server (lua/lua_lsp.lua)
require("lua_lsp")

-- Git branch and language servers in the status line (lua/status_line.lua)
require("status_line")

-- :ReloadNeovim restarts Neovim and opens the same files again (lua/reload.lua)
require("reload")

-- :MyProjects lists recent projects (lua/my_projects.lua)
require("my_projects")

-- Space s opens the search window (lua/module_search.lua)
require("module_search")
