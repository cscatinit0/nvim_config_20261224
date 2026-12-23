# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Personal Neovim config, mainly on Windows (`%LOCALAPPDATA%\nvim`) and also on Linux (`~/.config/nvim`), used for C#, Razor Pages and Blazor on .NET 10.
Goals: minimal, super fast, efficient. Prefer Neovim built-ins over plugins, and don't add a plugin unless asked.

## External tools

| Tool | Used by |
| --- | --- |
| Neovim 0.12+ | `vim.pack`, `roslyn.nvim` |
| Git | `vim.pack` |
| `rg`, `fzf` | `lua/module_search.lua` |
| .NET 10 SDK, `roslyn-language-server` | `lua/csharp_lsp.lua` |
| `lua-language-server` | `lua/lua_lsp.lua` |
| `xclip` or `wl-copy` (Linux only) | `clipboard` option in `init.lua` |
| C/C++ compiler, `tree-sitter` 0.26.1+ (optional) | the Treesitter switch of the setup scripts |

**Keep the config, this table and both setup scripts in sync.** When a change adds, removes or replaces a tool, or needs a newer version of one, update all of these in the same change:

1. `setup-nvim.ps1`: the winget package, or the `dotnet tool` command.
2. `setup-nvim.sh`: the package name for every package manager, and the official download where a package is missing or too old.
3. The table above, and the "Needs ..." comment at the top of the Lua module.

Before removing a tool from the scripts, check that no other module uses it. To find the programs that the config starts (`roslyn-language-server` is missing from the result, because `roslyn.nvim` starts it):

```powershell
rg -n "vim\.system|vim\.fn\.(system|systemlist|jobstart|executable)|cmd = \{" init.lua lua
```

Plugins need no change in the scripts: step 8 starts Neovim, and `vim.pack.add` downloads them.

## Commands

```powershell
# Load the config and quit; prints any startup errors
nvim --headless "+qa"

# Measure startup time
nvim --startuptime "$env:TEMP\nvim-startup.log" "+qa"

# Install the tools (does not create or replace config files)
powershell -ExecutionPolicy Bypass -File .\setup-nvim.ps1

# The same on Linux
sh ~/.config/nvim/setup-nvim.sh

# Update the language server
dotnet tool update --global roslyn-language-server --prerelease
```

Inside Neovim: `:ReloadNeovim` restarts Neovim with the new config and restores the open files. `:lua vim.pack.update()` updates plugins. `:checkhealth vim.lsp` in a `.cs` or `.razor` file shows whether `roslyn` is active.

There are no automated tests.

## Things to know before editing

- **`setup-nvim.ps1` only installs tools and plugins.** It holds no copies of the config files; those live in Git. On a new PC, clone the repository into `%LOCALAPPDATA%\nvim` first, or the script stops at step 7. It also runs `git init` if `.git` is missing, because `lua_ls` finds the project root by it.
- **`setup-nvim.sh` is the Linux version**, for apt, dnf, pacman, zypper, apk and Homebrew. It is plain `sh`, because Alpine has no bash. When a package is missing or too old, it downloads the official release into `~/.local` or `~/.dotnet`. Keep its steps the same as in `setup-nvim.ps1`, and keep its line endings LF.
- **Treesitter is opt-in.** It was removed from the default config. The script's `-Treesitter` switch adds it to the end of `init.lua`, along with a C++ compiler (several GB). Without it, highlighting is Vim's regex syntax plus whatever the language server sends.
- **`init.lua` loads `quiet_custom` and the `lua/` modules at the end.** Keep them last, so an error in them can't stop the editor options and keys above.
- **`oil.nvim` is the file explorer** and replaces netrw. It uses its default options, except that deleted files go to the Recycle Bin. Don't lazy-load it; its docs advise against that.
- **`Ctrl-k c` only comments and `Ctrl-k u` only uncomments.** Neovim's built-in `gc` toggles, so `init.lua` has its own `comment()` function. Commenting an already commented line adds a second marker on purpose, so uncommenting restores the original.
- **`lua/word_highlight.lua` highlights copies of the word under the cursor, in all splits and inside longer words.** `:WordHighlight` turns it on or off. `init.lua` loads it with `require`. Its settings are at the top of the file.
- **`lua/tabularize.lua` adds `:Tabularize /sep/ /sep2/ ...`**, which lines up the selected lines at one or more separators. `init.lua` loads it with `require`. Each later separator works inside the columns of the earlier one, so earlier columns stay lined up. A line without the separator is treated as if the separator were at its end, so its length counts. `/=/` aligns only the first assignment in a line, and a letters-only separator such as `/as/` matches whole words only.
- **`lua/csharp_lsp.lua` sets up the C# / Razor language server** through the `roslyn.nvim` plugin. `init.lua` loads it with `require`. Keys and completion for every language server are in the `LspAttach` part of `init.lua`.
- **`lua/lua_lsp.lua` sets up the Lua language server** with `vim.lsp.config` and `vim.lsp.enable`, no plugin. `init.lua` loads it with `require`. Neovim's own API is added only when the project is this config folder. Formatting is off there because it would undo `:Tabularize` columns. The setup script installs the server.
- **`lua/status_line.lua` shows the Git branch and active language servers in the status line.** `init.lua` loads it with `require`. It adds one item to Neovim's default `statusline` instead of replacing it. The branch comes from reading `.git/HEAD`, so no `git` process is started.
- **`lua/reload.lua` adds `:ReloadNeovim`.** It saves a session, then restarts with `:restart!` and restores it. Don't replace this with plain `:restart`: after `nvim .`, oil then loads the start folder into the restored file and breaks its filetype, colors and LSP.
- **`lua/my_projects.lua` keeps recent project folders in `~/MyProjects.txt`, newest first.** `init.lua` loads it with `require`. Opening a file or `:AddMyProject` adds its project; `:MyProjects` shows the list in a floating window. It writes the file only when the list changes. With unsaved edits, `q`, `Esc` and Enter only warn, so `:wq` or `:q!` is needed. The color, list file and project markers are at the top of the file.
- **`lua/module_search.lua` is the search window**, opened with `Space s` or `:Search`. `init.lua` loads it with `require`. The scopes are a table at the top of the file; add a line there to add a scope. The search is fuzzy: `fzf --filter` finds the best 5000 lines, then `rank()` sorts them so that the letters closest together come first; fzf's order only breaks ties. The title above the results shows the full path that was searched. Enter or leaving the window only hides the search: its buffers stay, and `Space s` shows them again. Only `:q!` (or `:q`) forgets it; `q` and `Esc` must not close it. The guide for all keys is at the top of the file. `Esc` moves from the input to the results, a normal window, so `gg`, `G`, `7gg` and `:45` need no mappings. Don't map plain digits there: they would break counts. For folders, `rg` first finds lines with the letters in the right order, and skips binary and ignored files. `rg` reads files in parallel, in random order, so up to 5000 rows are sorted by path in Lua before `fzf` gets them; with more rows, `rg` starts again with `--sort=path`. Keep both, or equal results swap places between searches. Both run in the background, so typing never waits for them. Phrases need 2 characters, and it stops at 500 results. Case follows the `smartcase` rule; `Alt-c` changes that, and `\c` or `\C` at the end of the phrase overrides it. The project scope uses `find_root` from `lua/my_projects.lua`.
- **`nvim-pack-lock.json` is written by `vim.pack`.** Don't edit it by hand.

## colors/quiet_custom.vim

A fork of Neovim's `quiet` theme, in three parts:

1. **Palette** at the top (`s:dark`, `s:light`, `s:term_*`). Change colors here, not in the highlight groups below. Each entry is `[GUI hex, 256-color number]`, so update both values.
2. **Control-flow scanner**, a `lua << LUA` block. It colors keywords such as `if` and `return` together with their own brackets, which highlight groups can't do. It is a hand-written tokenizer for `cs`, `c`, `cpp` and `java`, and skips files over 1 MiB. It rescans the whole buffer after each change, so keep it fast.
3. **Highlight groups** for dark and light, with fallbacks for terminals with fewer colors.
