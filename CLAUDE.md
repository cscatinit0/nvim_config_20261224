# CLAUDE.md

Personal Neovim config for C#, Razor Pages and Blazor on .NET 10. Mainly Windows (`%LOCALAPPDATA%\nvim`), also Linux (`~/.config/nvim`).
Goals: minimal, super fast, efficient. Prefer Neovim built-ins, and don't add a plugin unless asked.

## File map

Find your task here and read only the files in its row. Every module in `lua/` stands alone unless the row names a second file. Most modules also use `lua/utils.lua` and `lua/result.lua`; read those only when you change a call to them.

| Task | Read |
| --- | --- |
| Add or change any key | `lua/keymaps.lua`; a main key or a WezTerm stand-in key also in `README.md` |
| Editor options, diagnostics | `init.lua` |
| Completion while typing (every language server): order, number of suggestions | `lua/completion.lua`; help and settings are in the first 17 lines. Also `completeopt` and the `LspAttach` part in `init.lua` |
| Commenting | `lua/comment.lua` |
| Folding | `lua/folding.lua`; for Razor files also the folding handler in `lua/csharp_lsp.lua` |
| Error list (`Ctrl-\ Ctrl-e`) | `lua/error_list.lua`; its `Enter` key is in `lua/keymaps.lua` |
| C# / Razor language server | `lua/csharp_lsp.lua` |
| HTML language server | `lua/html_lsp.lua`; for the HTML in Razor files also `lua/csharp_lsp.lua` |
| CSS language server | `lua/css_lsp.lua` |
| Lua language server | `lua/lua_lsp.lua` |
| Format style of the Lua files here | `.editorconfig` |
| Coding style of the Lua files here (names, returns, `Result`) | `CodeStyle.lua.md` |
| Functions that several modules use (messages, paths, buffers, windows, filters) | `lua/utils.lua` |
| Outcome of a function that can fail | `lua/result.lua` |
| Window with a filter and a list (`:Buffers`, `:RecentFiles`, `:Keymaps`) | `lua/list_window.lua` |
| Search window (`Space s`, `:Search`) | `lua/module_search.lua`; help, settings and scopes are in the first 82 lines; keys are in `lua/keymaps.lua`. Project scope only: also `findRoot` in `lua/my_projects.lua` |
| Recent projects (`:MyProjects`, `:AddMyProject`) | `lua/my_projects.lua`; `lua/module_search.lua` and `lua/explorer.lua` use its `findRoot`, `lua/bookmarks.lua` and `lua/explorer.lua` also its `folderOf`, and `lua/bookmarks.lua` its `list` |
| Bookmarks (`Space m`, `:Marks`) | `lua/bookmarks.lua`; help and settings are in the first 33 lines; keys are in `lua/keymaps.lua`. Project folders in `~/MyProjects`: also `lua/my_projects.lua` |
| List of all keys (`:Keymaps`) | `lua/key_maps.lua` (the window; the keys themselves are in `lua/keymaps.lua`) |
| Edit files in the project tree (create, rename, move, copy, delete) | `lua/tree_lines.lua` (text of the lines, editing keys), `lua/file_changes.lua` (plan, apply, trash), and `save` in `lua/explorer.lua` |
| Window where a list opens its file | `lua/code_window.lua` |
| Open buffers (`:Buffers`) | `lua/buffers.lua`; help and settings are in the first 29 lines; keys are in `lua/keymaps.lua` |
| Recent files (`:RecentFiles`) | `lua/recent_files.lua`; help and settings are in the first 27 lines; keys are in `lua/keymaps.lua` |
| Project tree (`:Explorer`) | `lua/explorer.lua`; help and settings are in the first 60 lines; keys are in `lua/keymaps.lua`. Project folder and saved marks: also `findRoot` and `folderOf` in `lua/my_projects.lua`. Sign of a mark: `lua/bookmarks.lua` |
| List of our commands (`:Help`, `F1`) | `lua/help.lua` |
| Word highlight (`:WordHighlight`) | `lua/word_highlight.lua` |
| Align columns (`:Tabularize`) | `lua/tabularize.lua` |
| Status line | `lua/status_line.lua` |
| Order of the signs next to the line numbers | `lua/sign_column.lua`, and `signcolumn` in `init.lua` |
| Git marks next to changed lines | `lua/git_signs.lua` |
| Restart (`:ReloadNeovim`) | `lua/reload.lua` |
| Change a theme color | `colors/quiet_custom.vim`, only the palette in the first 80 lines |
| Color of `if`, `return` and their brackets | `colors/quiet_custom.vim`, only the `lua << LUA` block |
| Setup guide for people (install steps, WezTerm keys) | `README.md` |
| Install or update a tool | `setup-nvim.ps1`, `setup-nvim.sh`, and "External tools" below |
| Sample Blazor project | `scripts-ps/create-blazor-sample.ps1`, `scripts-sh/create-blazor-sample.sh` |
| Treesitter highlighting (optional) | `scripts-ps/add-treesitter-highlighting.ps1`, `scripts-sh/add-treesitter-highlighting.sh` |
| ECC for Claude Code (optional), in the ignored `.claude` folder | `scripts-ps/install-ecc.ps1`, `scripts-sh/install-ecc.sh`, `.gitignore` |
| Add a module | `init.lua` (the `require` lines at the end), and one short module such as `lua/reload.lua` as a pattern |

Skip unless the task is about them: `colors/quiet_custom.vim` and `lua/module_search.lua` (the largest files), both setup scripts, the scripts in `scripts-ps/` and `scripts-sh/`, and `nvim-pack-lock.json`.
When you add, rename or remove a file, update this map.

## External tools

| Tool | Used by |
| --- | --- |
| Neovim 0.12+ | `vim.pack`, `roslyn.nvim` |
| Git | `vim.pack`, `lua/git_signs.lua` |
| `rg` | `lua/module_search.lua`, `lua/explorer.lua` |
| `fzf` | `lua/module_search.lua` |
| .NET 10 SDK, `roslyn-language-server` | `lua/csharp_lsp.lua` |
| `lua-language-server` | `lua/lua_lsp.lua` |
| Node.js 22+, `vscode-html-language-server` | `lua/html_lsp.lua`, `lua/csharp_lsp.lua` |
| Node.js 22+, `vscode-css-language-server` (same npm package) | `lua/css_lsp.lua` |
| `xclip` or `wl-copy` (Linux only) | `clipboard` option in `init.lua` |
| C/C++ compiler, `tree-sitter` 0.26.1+ (optional) | the `add-treesitter-highlighting` scripts |
| Node.js 18+ (optional) | the `install-ecc` scripts |

When a change adds, removes or replaces a tool, or needs a newer version, update all of these together:

1. `setup-nvim.ps1` and `setup-nvim.sh`, or the script in `scripts-ps/` and `scripts-sh/` that installs the tool (every package manager, and the official download where a package is missing or too old).
2. The table above, `README.md`, and the "Needs ..." comment at the top of the Lua module.

Before removing a tool, check that no other module uses it (`roslyn-language-server` is not in the result, because `roslyn.nvim` starts it):

```powershell
rg -n "vim\.system|vim\.fn\.(system|systemlist|jobstart|executable)|cmd = \{" init.lua lua
```

Plugins need no change in the scripts: `vim.pack.add` downloads them.

## Commands

```powershell
nvim --headless "+qa"                                        # prints startup errors
nvim --startuptime "$env:TEMP\nvim-startup.log" "+qa"        # startup time
powershell -ExecutionPolicy Bypass -File .\setup-nvim.ps1    # install tools; Linux: sh setup-nvim.sh
```

Inside Neovim: `:ReloadNeovim` loads config changes, `:lua vim.pack.update()` updates plugins, `:checkhealth vim.lsp` shows active language servers. There are no automated tests.

## Commits

- Make one commit per group of related changes.
- Before a push, show the user the commit messages, and wait until they edit or confirm them.

## Rules that the code does not show

How each module works is in the comments of its file. Keep new notes there, not here.

- **Coding style**: follow `CodeStyle.lua.md` in all Lua files. Before you write a helper, look in `lua/utils.lua`. Move a function there when a second module needs it.
- **`init.lua`**: `require("keymaps")` comes right after the options. Keep the theme and the other `require` lines last, so an error in them can't stop the options and keys above.
- **`lua/keymaps.lua`** holds all custom keys. Keys that need a buffer or an event go in a function there, and the module calls it.
- **`lua/key_maps.lua`** builds the `:Keymaps` list from the real keys each time it opens, so don't write a list of keys in it. When you add, change or delete a key, update in the same change what is not automatic:
  - The text given to `map` in `lua/keymaps.lua`: every key needs one, and it must say what the key does now.
  - `PLACES` in `lua/key_maps.lua`, when a function with keys for a window or an event is added, renamed or removed, or its arguments or number of scopes change. Without it, `:Keymaps` can't show those keys while the window is closed.
  - The places that name the key: the help at the top of its module, `README.md`, and this file.
- **`lua/help.lua`** builds the `:Help` list from the files in `lua/`, so don't write a list of modules in it. It shows only modules with a command. When you add or change a module, keep these right: the first sentence of its first line is a comment that says what it does, and it creates each command with `vim.api.nvim_create_user_command("Name", ...)`, with the name on the same line.
- **Formatting** of the Lua files here follows `.editorconfig`. Its alignment settings keep columns made with `:Tabularize`, so test a change on copies of these files first.
- **`lua/tree_lines.lua`**: the hidden id at the start of a line is the only link to its file, so a key that edits the tree must keep it. Only a paste may move a file: it writes `*` after the id, and `plan` refuses any other line that is not in its old folder. A pasted folder is always closed, because `plan` takes the missing lines of an open folder as deleted files.
- **`lua/file_changes.lua`**: `plan` must not change anything, and `apply` must undo its steps when one fails. Never write over a file that exists (`fs_rename` does that without asking), and never delete without the trash.
- **Commenting**: `Ctrl-k c` only adds and `Ctrl-k u` only removes. Commenting a commented line adds a second marker on purpose, so don't switch to the built-in `gc`, which toggles.
- **Treesitter** is opt-in, through the `add-treesitter-highlighting` scripts. The setup scripts ask about it at the end, with No as the default. Don't add it to the default config.
- **Setup scripts** install tools and plugins only, and hold no copies of config files. Keep the steps of both the same. `setup-nvim.sh` and the scripts in `scripts-sh/` must stay plain `sh` (Alpine has no bash) with LF line endings.
- **`lua/reload.lua`**: don't replace it with plain `:restart`. After `nvim .`, that breaks the filetype, colors and LSP of the restored file.
- **`lua/module_search.lua`**: `q` and `Esc` must not close the search; only `:q!` or `:q` does. Don't map plain digits in the results, because that breaks counts such as `7gg`. Keep both ways of sorting `rg` output, or equal results swap places between searches. Keep `rg` and `fzf` in the background, so typing never waits. The letters in a `LOOK_ALIKE` group must be 2 bytes long, or highlights move.
- **`lua/completion.lua`**: changes the answer of the server inside `client.request`, and marks it as incomplete so Neovim asks again after each letter. Keep the full answer in `g_answers`, or words outside the first `MAX_RESULTS` can't come back while you type.
- **`lua/csharp_lsp.lua`**: keep its own handlers for the HTML questions. Those of `roslyn.nvim` stop Neovim for 5 seconds when the `html` language server is missing or still starting.
- **`lua/sign_column.lua`**: runs for every screen line that is drawn, so keep it fast. A new kind of sign goes to the first place, unless its highlight group is added to `PLACES`.
- **`lua/my_projects.lua`**: the `id=` line in the `.root` file of a project is the link to its folder in `~/MyProjects`. Only write that line, and keep the other lines of `.root`. A copied project must get a new id, and a moved one must keep its id.
- **`lua/bookmarks.lua`**: the list shows only part of the bookmarks, so `:w` must keep the hidden ones. Take the edits in (`takeEdits`) before showing other lines, and clear the undo steps after it. The window loads the bookmarks of all projects, so `:w` must also keep what another Neovim added (`takeFileChanges`).
- **`colors/quiet_custom.vim`**: change colors in the palette, not in the highlight groups, and update both the hex and the 256-color value. The `lua << LUA` scanner reads the whole buffer again after each change, so keep it fast.
- **`nvim-pack-lock.json`** is written by `vim.pack`. Don't edit it by hand.
