-- CSS language server: completion, errors and colors in .css, .scss and .less files, also in .razor.css files.
-- CSS inside a <style> tag comes from the HTML language server (lua/html_lsp.lua).
-- Needs vscode-css-language-server (Node.js 22 or newer):  npm install -g vscode-langservers-extracted
-- Loaded by require("css_lsp") in init.lua.

vim.lsp.config("cssls", {
  cmd = { "vscode-css-language-server", "--stdio" },
  filetypes = { "css", "scss", "less" },
  root_markers = { ".git" },
  init_options = { provideFormatter = true },
  settings = {   -- the server shows no errors without these
    css = { validate = true },
    scss = { validate = true },
    less = { validate = true },
  },
})
vim.lsp.enable("cssls")
