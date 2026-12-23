-- Lua language server: completion, errors and go-to-definition in .lua files.
-- In this Neovim config it also knows Neovim's own functions (vim.api, vim.lsp ...).
-- Needs lua-language-server:  winget install LuaLS.lua-language-server
-- Loaded by require("lua_lsp") in init.lua.

vim.lsp.config("lua_ls", {
  cmd = { "lua-language-server" },
  filetypes = { "lua" },
  root_markers = { ".luarc.json", ".git" },   -- the project folder holds one of these
  settings = { Lua = {} },

  -- Before the server starts: add Neovim's functions, but only for the Neovim config
  before_init = function(_, config)
    local nvim_config = vim.fs.normalize(vim.fn.stdpath("config"))
    if config.root_dir and vim.fs.normalize(config.root_dir) == nvim_config then
      config.settings.Lua = {
        runtime = { version = "LuaJIT", path = { "lua/?.lua", "lua/?/init.lua" } },
        workspace = { library = { vim.env.VIMRUNTIME }, checkThirdParty = false },
        format = { enable = false },   -- the formatter would undo columns made with :Tabularize
      }
    end
  end,
})
vim.lsp.enable("lua_ls")
