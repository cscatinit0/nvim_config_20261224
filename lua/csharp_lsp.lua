-- C# / Razor language server: completion, errors and go-to-definition in .cs, .razor and .cshtml files.
-- Needs roslyn-language-server:  dotnet tool update --global roslyn-language-server --prerelease
-- Loaded by require("csharp_lsp") in init.lua.

-- Download the plugin (confirm = false skips the install prompt)
vim.pack.add({ "https://github.com/seblyng/roslyn.nvim" }, { confirm = false })
require("roslyn").setup({})
