# Neovim config 2026-12-24

For C#, Razor and Blazor.

A minimal and fast Neovim setup for .NET 10 and for Lua. It runs on Windows and Linux.

Follow the Windows or the Linux steps in order.

## Windows

The commands are for a normal (not administrator) PowerShell window.

### 1. Install Git

`winget` comes with Windows 10 and 11. If the command is not found, install "App Installer" from the Microsoft Store.

```powershell
winget install --id Git.Git --exact
```

### 2. Install WezTerm

```powershell
winget install --id wez.wezterm --exact
```

### 3. Install Neovim

Version 0.12 or newer is required.

```powershell
winget install --id Neovim.Neovim --exact
```

**Close PowerShell and open a new window**, so it finds the new programs.

### 4. Get this config

Neovim reads its config from `%LOCALAPPDATA%\nvim`. If you already have a config there, keep it as a backup first:

```powershell
Rename-Item "$env:LOCALAPPDATA\nvim" nvim.backup
```

Then clone:

```powershell
git clone https://github.com/cscatinit0/nvim_config_20261224.git "$env:LOCALAPPDATA\nvim"
```

### 5. Run the setup script

```powershell
cd "$env:LOCALAPPDATA\nvim"
```

```powershell
powershell -ExecutionPolicy Bypass -File .\setup-nvim.ps1
```

It installs what is still missing (ripgrep, fzf, the .NET 10 SDK, Node.js, the C#, Lua, HTML and CSS language servers), downloads the plugins and trusts the local HTTPS certificate. Click **Yes** when Windows asks. It is safe to run again.

### 6. Set up the WezTerm keys

This step is required. See [WezTerm keys](#wezterm-keys) below.

## Linux

### 1. Install Git

Use your package manager, for example:

```sh
sudo apt install git
```

### 2. Install WezTerm

Pick your system. Other systems are listed on the [WezTerm Linux page](https://wezterm.org/install/linux.html).

Ubuntu and Debian:

```sh
curl -fsSL https://apt.fury.io/wez/gpg.key | sudo gpg --yes --dearmor -o /usr/share/keyrings/wezterm-fury.gpg
printf '%s\n' 'Types: deb' 'URIs: https://apt.fury.io/wez/' 'Suites: *' 'Components: *' 'Signed-By: /usr/share/keyrings/wezterm-fury.gpg' | sudo tee /etc/apt/sources.list.d/wezterm.sources
sudo chmod 644 /usr/share/keyrings/wezterm-fury.gpg
sudo apt update
sudo apt install wezterm
```

Fedora:

```sh
sudo dnf copr enable wezfurlong/wezterm-nightly
sudo dnf install wezterm
```

Arch:

```sh
sudo pacman -S wezterm
```

Any system with Flatpak:

```sh
flatpak install flathub org.wezfurlong.wezterm
flatpak run org.wezfurlong.wezterm
```

### 3. Get this config

If you already have a config, keep it as a backup first:

```sh
mv ~/.config/nvim ~/.config/nvim.backup
```

Then clone:

```sh
git clone https://github.com/cscatinit0/nvim_config_20261224.git ~/.config/nvim
```

### 4. Run the setup script

```sh
sh ~/.config/nvim/setup-nvim.sh
```

It installs Neovim 0.12 or newer and everything else the config needs, then downloads the plugins. It works with apt, dnf, pacman, zypper, apk and Homebrew, and asks for your password when it installs packages.

To install Neovim yourself instead, follow the [Neovim install guide](https://github.com/neovim/neovim/blob/master/INSTALL.md) before you run the script.

Open a new terminal when the script ends.

### 5. Set up the WezTerm keys

This step is required. See [WezTerm keys](#wezterm-keys) below.

## Sample project (optional)

These scripts create and build a sample Blazor project in `BlazorDemo` in your home folder. Run one after the setup script.

Windows, in the config folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts-ps\create-blazor-sample.ps1
```

Linux:

```sh
sh ~/.config/nvim/scripts-sh/create-blazor-sample.sh
```

## Treesitter highlighting (optional)

Tree-sitter is a parser that reads your code as a tree of classes, methods, tags and so on. Neovim's default highlighting matches text patterns instead. With Tree-sitter, colors follow the real structure of the code, which helps most where languages are mixed, as in Razor and HTML files. How much looks different depends on the color theme.

These scripts add the [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter) plugin and compile parsers for C#, Razor, HTML, CSS and JavaScript. They need a C/C++ compiler (several GB on Windows) and the `tree-sitter` tool 0.26.1 or newer, and install them if they are missing.

The setup script asks about this at the end. Answer `y` to add it, or press Enter to skip it. To add it later, run one of these after the setup script.

Windows, in the config folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts-ps\add-treesitter-highlighting.ps1
```

Linux:

```sh
sh ~/.config/nvim/scripts-sh/add-treesitter-highlighting.sh
```

The script adds lines to the end of `init.lua`, so Git shows that file as changed. To undo it, delete those lines, restart Neovim and run `:lua vim.pack.del({ "nvim-treesitter" })`.

## ECC for Claude Code (optional)

[ECC](https://github.com/affaan-m/ECC) adds rules, skills, agents and hooks to Claude Code. These scripts install version 2.2.3 for this config only, in its `.claude` folder, which Git ignores. They need Node.js 18 or newer. The hooks run ECC's own scripts while Claude Code works.

Windows, in the config folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts-ps\install-ecc.ps1
```

Linux:

```sh
sh ~/.config/nvim/scripts-sh/install-ecc.sh
```

## WezTerm keys

A terminal can't send `Ctrl+Space`, `Ctrl+.` and `Ctrl+[` as keys of their own. WezTerm sends a stand-in character for each, and the config maps that character.

| You press | WezTerm sends | In Neovim |
| --- | --- | --- |
| `Ctrl+Space` | `þ` | Open the completion list (insert mode) |
| `Ctrl+.` | `ý` | Code actions |
| `Ctrl+[`, then `Ctrl+S` | `û`, then `Ctrl+S` | Show the current file in the project tree (normal mode) |

The WezTerm config file is `%USERPROFILE%\.wezterm.lua` on Windows and `~/.wezterm.lua` on Linux.

**If you don't have this file yet**, create it with this content:

```lua
local wezterm = require 'wezterm'
local config = wezterm.config_builder()
local act = wezterm.action

config.keys = {
  { mods = 'CTRL', key = ' ', action = act.SendKey { key = 'þ' } },
  { mods = 'CTRL', key = '.', action = act.SendKey { key = 'ý' } },
  { mods = 'CTRL', key = '[', action = act.SendKey { key = 'û' } },
}

return config
```

**If you already have the file**, add only the three `{ mods = ... }` lines to your `config.keys` table. They use `act`, so keep a `local act = wezterm.action` line above the table.

Save the file as UTF-8. WezTerm reloads it by itself.

Because of these lines, `Ctrl+[` no longer works as `Esc` in WezTerm, so use the `Esc` key.

## Check that it works

1. In WezTerm, press `Ctrl+Space` at the shell prompt. You should see `þ`. Delete it with Backspace.
2. Start Neovim without a window. It prints nothing when there are no startup errors:

   ```sh
   nvim --headless "+qa"
   ```

3. Open a project folder with `nvim .`
4. In a `.cs` or `.razor` file, run `:checkhealth vim.lsp` and confirm that `roslyn` is active. In a `.lua` file, confirm that `lua_ls` is active.

## Main keys

`Space` is the leader key.

| Key | What it does |
| --- | --- |
| `-` | Project tree, with the cursor on the current file. Edit it like text, and save with `:w` to create, rename, move, copy or delete files. `g?` lists its keys |
| `F1` | List of the commands of this config (`:Help`) |
| `Space s` | Search window |
| `Space m` | Mark the line, or remove its mark (`:Marks` lists the bookmarks) |
| `Space e` | Full error message |
| `Space t` | Terminal (`Esc Esc` leaves typing mode) |
| `Ctrl+\ Ctrl+E` | List of errors and warnings |
| `gd` or `F12` | Go to definition |
| `Ctrl+K Ctrl+I` | Hover info |
| `Ctrl+K Ctrl+D` | Format the file or the selection |
| `Ctrl+K C`, `Ctrl+K U` | Comment, uncomment |
| `za` | Close or open the fold under the cursor (`zM` closes all, `zR` opens all) |

All keys are in [lua/keymaps.lua](lua/keymaps.lua). `:Keymaps` lists them inside Neovim, together with the keys of plugins and Neovim itself. Press `/` there to filter the list. `:Buffers` lists the open buffers and searches their text. `:RecentFiles` lists the last used files, also after a restart. `:Explorer` shows the folders and files of the project on the right, and `Space m` marks them there. `:Help` (or `F1`) lists the commands of this config, and what they do. The help of Neovim itself is still `:help`, with a small h.

## Update

Get the newest config:

```sh
git pull
```

Run that in the config folder. Inside Neovim, `:ReloadNeovim` loads the changes, and `:lua vim.pack.update()` updates the plugins.
