-- Keep the compiled Lua files in a cache, which makes the start faster. Must be first.
vim.loader.enable()

-- Editor options
vim.o.number      = true                    -- show line numbers
vim.o.cursorline  = true                    -- highlight the line the cursor is on
vim.o.signcolumn  = "yes:6"                 -- space for 6 signs, 12 characters wide; their order is in lua/sign_column.lua
vim.o.virtualedit = "all"                   -- the cursor can go past the end of a line
vim.o.wrap        = false                   -- long lines run off the screen instead of wrapping
vim.o.expandtab   = true                    -- insert spaces instead of tabs
vim.o.shiftwidth  = 4                       -- indent by 4 spaces
vim.o.tabstop     = 4                       -- show a tab as 4 spaces
vim.o.ignorecase  = true                    -- ignore case when searching...
vim.o.smartcase   = true                    -- ...unless you type a capital letter
vim.o.swapfile    = false                   -- no swap files
vim.o.undofile    = true                    -- keep undo history after closing a file...
vim.o.undodir     = vim.fn.stdpath("state") .. "/undo"  -- ...in this folder, which Neovim creates
vim.o.mouse       = ""                      -- no mouse; the terminal can still turn the wheel into arrow keys
vim.o.clipboard   = "unnamedplus"           -- share the Windows clipboard
vim.o.completeopt = "menuone,noselect,popup,fuzzy,nosort"  -- lua/completion.lua needs "fuzzy" and "nosort"

-- On Windows, :terminal and :! use PowerShell: version 7 (pwsh) when it is installed, else the one of Windows.
-- The values come from :help shell-powershell. Your PowerShell profile loads only in :terminal.
if vim.fn.has("win32") == 1 then
  -- Look in the PATH folders first, because executable() is slow. It is still needed when nothing is found there.
  local hasPwsh = false
  for folder in vim.env.PATH:gmatch("[^;]+") do
    if vim.uv.fs_stat(folder .. "/pwsh.exe") then
      hasPwsh = true
      break
    end
  end
  hasPwsh = hasPwsh or vim.fn.executable("pwsh") == 1
  local shellFlags = "-NoLogo -NoProfile -ExecutionPolicy RemoteSigned -Command "
      .. "[Console]::InputEncoding=[Console]::OutputEncoding=[System.Text.UTF8Encoding]::new();"
      .. "$PSDefaultParameterValues['Out-File:Encoding']='utf8';"
  if hasPwsh then
    shellFlags = shellFlags .. "$PSStyle.OutputRendering='PlainText';"  -- no color codes in the output
  end
  vim.o.shell        = hasPwsh and "pwsh" or "powershell"
  vim.o.shellcmdflag = shellFlags
  vim.o.shellpipe    = "> %s 2>&1"
  vim.o.shellquote   = ""
  vim.o.shellxquote  = ""
  vim.o.shelltemp    = false
end

-- Report failures together after startup, or after a later LspAttach.
local g_loadErrors = {}

---@param name string
---@return any # Loaded module, or nil on failure
local function safeRequire(name)
  local result
  local succeeded, module = pcall(require, name)
  if succeeded then
    result = module
  else
    result = nil
    table.insert(g_loadErrors, name .. ": " .. tostring(module))
    if #g_loadErrors == 1 then
      vim.schedule(function()
        local message = table.concat(g_loadErrors, "\n")
        g_loadErrors = {}
        vim.notify("Failed to load Neovim modules:\n" .. message, vim.log.levels.ERROR)
      end)
    end
  end

  return result
end

-- All custom keys (lua/keymaps.lua)
local Keymaps = safeRequire("keymaps")

-- Folders open in the project tree (lua/explorer.lua), not in the file explorer of Neovim
vim.g.loaded_netrwPlugin = 1
vim.g.loaded_netrw = 1

-- Runs only when a language server attaches to a file
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev)
    -- Show completions automatically while typing (lua/completion.lua)
    local client = assert(vim.lsp.get_client_by_id(ev.data.client_id))
    if client:supports_method("textDocument/completion") then
      local Completion = safeRequire("completion")
      if Completion then
        Completion.enable(client, ev.buf)
      end
    end
    if Keymaps then
      Keymaps.lsp(ev.buf)
    end
  end,
})

-- Show errors at the end of the line; Space e shows the full message
vim.diagnostic.config({ virtual_text = true })

-- Load the theme from colors/quiet_custom.vim
vim.cmd.colorscheme("quiet_custom")

-- Highlight copies of the word under the cursor (lua/word_highlight.lua)
safeRequire("word_highlight")

-- :Tabularize lines up selected text in columns (lua/tabularize.lua)
safeRequire("tabularize")

-- C# / Razor language server (lua/csharp_lsp.lua)
safeRequire("csharp_lsp")

-- HTML language server, also for the HTML in Razor files (lua/html_lsp.lua)
safeRequire("html_lsp")

-- CSS language server (lua/css_lsp.lua)
safeRequire("css_lsp")

-- Lua language server (lua/lua_lsp.lua)
safeRequire("lua_lsp")

-- Fold code with za, zM and zR (lua/folding.lua)
safeRequire("folding")

-- Git branch and language servers in the status line (lua/status_line.lua)
safeRequire("status_line")

-- Fixed place for each kind of sign (lua/sign_column.lua)
safeRequire("sign_column")

-- Marks next to lines that differ from the last Git commit (lua/git_signs.lua)
safeRequire("git_signs")

-- :ReloadNeovim restarts Neovim and opens the same files again (lua/reload.lua)
safeRequire("reload")

-- :MyProjects lists recent projects (lua/my_projects.lua)
safeRequire("my_projects")

-- Space s opens the search window (lua/module_search.lua)
safeRequire("module_search")

-- Space m marks a line, :Marks lists the bookmarks (lua/bookmarks.lua)
safeRequire("bookmarks")

-- :Keymaps lists all keys, with a filter (lua/key_maps.lua)
safeRequire("key_maps")

-- :Buffers lists the open buffers, with a filter (lua/buffers.lua)
safeRequire("buffers")

-- :RecentFiles lists the last used files, also after a restart (lua/recent_files.lua)
safeRequire("recent_files")

-- :Explorer shows the folders and files of the project on the right (lua/explorer.lua)
safeRequire("explorer")

-- :Help lists the commands of this config (lua/help.lua)
safeRequire("help")


-- Richer syntax colours
vim.pack.add({ "https://github.com/nvim-treesitter/nvim-treesitter" }, { confirm = false })
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "cs", "razor", "html", "css", "javascript" },
  callback = function() pcall(vim.treesitter.start) end,
})
