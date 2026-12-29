-- HTML language server: completion of tags and attributes in .html files, and in the HTML of .razor and .cshtml files.
-- For Razor files the C# server asks it through Neovim: see the HTML questions in lua/csharp_lsp.lua.
-- Needs vscode-html-language-server (Node.js 22 or newer):  npm install -g vscode-langservers-extracted
-- Loaded by require("html_lsp") in init.lua.

-- roslyn.nvim looks for a server with the name "html", so keep this name
vim.lsp.config("html", {
  cmd = { "vscode-html-language-server", "--stdio" },
  filetypes = { "html" },
  root_markers = { ".git" },
  init_options = {
    provideFormatter = true,
    embeddedLanguages = { css = true, javascript = true },   -- also inside <style> and <script>
  },
  settings = {   -- the server reports an error for each <style> tag without these
    css = { validate = true },
    html = {},
    javascript = { validate = { enable = true } },
  },
})
vim.lsp.enable("html")
