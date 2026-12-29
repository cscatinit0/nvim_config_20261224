#!/bin/sh
# =============================================================================
# Minimal Neovim setup for C# / Razor Pages / Blazor on .NET 10, and for Lua
# (Linux: apt, dnf, pacman, zypper, apk or Homebrew)
#
# Run as your normal user. It asks for your password when it installs packages:
#   sh ~/.config/nvim/setup-nvim.sh
#
# This script installs the tools only. The config files (init.lua, lua, colors) come
# from your Git repository, cloned into ~/.config/nvim.
#
# Each tool comes from your package manager. If that has no package, or one that is
# too old, the official download goes into ~/.local or ~/.dotnet.
#
# Safe to run again: installed tools are skipped, and config files are not replaced.
# =============================================================================

# Stop at the first error, and at names that are not set.
set -eu

[ $# -eq 0 ] || { echo 'This script takes no switches. Extra steps are in the scripts-sh folder.' >&2; exit 1; }


# -----------------------------------------------------------------------------
# Helper functions
# -----------------------------------------------------------------------------

step() { printf '\n==> %s\n' "$1"; }
warn() { printf 'Warning: %s\n' "$1" >&2; }
fail() { printf 'Error: %s\n' "$1" >&2; exit 1; }

# True if a command can be found on PATH.
has() { command -v "$1" >/dev/null 2>&1; }

# True if version $1 is $2 or newer, for example: is_at_least 0.12.1 0.12
is_at_least() {
    [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n 1)" = "$2" ]
}

# Run a command as administrator.
as_root() {
    if [ "$(id -u)" = 0 ]; then "$@"
    elif has sudo; then sudo "$@"
    elif has doas; then doas "$@"
    else fail "sudo or doas is needed to run: $*"
    fi
}

# Install packages with the package manager of this system.
install_packages() {
    case $manager in
        apt-get) as_root apt-get install -y "$@" ;;
        dnf)     as_root dnf install -y "$@" ;;
        pacman)  as_root pacman -S --needed --noconfirm "$@" ;;
        zypper)  as_root zypper --non-interactive install "$@" ;;
        apk)     as_root apk add "$@" ;;
        brew)    brew install "$@" ;;
    esac
}

# Same, but only warn if it does not work, so that a download can be tried next.
try_packages() {
    install_packages "$@" || { warn "$manager could not install: $*"; return 1; }
}

# Official downloads are built for glibc. Alpine uses musl, so they don't run there.
need_glibc() {
    [ "$manager" != apk ] || fail "No usable $1 package. Use a newer Alpine release, then run this again."
}

nvim_version() { nvim --version | sed -n '1s/^NVIM v\([0-9.]*\).*/\1/p'; }
node_version() { node --version | sed 's/^v//'; }
has_node22() { has node && has npm && is_at_least "$(node_version)" 22; }
has_sdk10() { has dotnet && dotnet --list-sdks | grep -q '^10\.'; }


# -----------------------------------------------------------------------------
# Step 1: Find the package manager
# -----------------------------------------------------------------------------
step 'Step 1: Package manager'
manager=
for name in apt-get dnf pacman zypper apk brew; do
    if has "$name"; then manager=$name; break; fi
done
[ -n "$manager" ] || fail 'No known package manager found (apt, dnf, pacman, zypper, apk, brew).'
echo "Using $manager"

case $(uname -m) in
    x86_64|amd64)  nvim_arch=x86_64; short_arch=x64 ;;
    aarch64|arm64) nvim_arch=arm64;  short_arch=arm64 ;;
    *) fail "This processor type is not supported: $(uname -m)" ;;
esac

# Downloaded tools go here. Put these folders first, so they win over old packages.
bin="$HOME/.local/bin"
opt="$HOME/.local/opt"
mkdir -p "$bin" "$opt"
PATH="$bin:$HOME/.dotnet/tools:$PATH"
if [ -x "$HOME/.dotnet/dotnet" ]; then
    export DOTNET_ROOT="$HOME/.dotnet"
    PATH="$DOTNET_ROOT:$PATH"
fi
export PATH

# Downloads are unpacked here. The folder is deleted when the script ends.
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

if [ "$manager" = apt-get ]; then as_root apt-get update; fi


# -----------------------------------------------------------------------------
# Step 2: Install Git, ripgrep and fzf
# Neovim's built-in plugin manager uses Git to download plugins.
# The search window (lua/module_search.lua) uses ripgrep and fzf, the project tree (lua/explorer.lua) ripgrep.
# Neovim shares the desktop clipboard through xclip (X11) or wl-clipboard (Wayland).
# -----------------------------------------------------------------------------
step 'Step 2: Git, ripgrep, fzf and clipboard'
has git  || install_packages git
has curl || install_packages curl
has rg   || install_packages ripgrep
has fzf  || install_packages fzf
if [ -n "${WAYLAND_DISPLAY:-}" ]; then has wl-copy || try_packages wl-clipboard || true
elif [ -n "${DISPLAY:-}" ]; then has xclip || try_packages xclip || true
else echo 'No desktop found, so no clipboard tool is needed.'
fi


# -----------------------------------------------------------------------------
# Step 3: Install the .NET 10 SDK
# Builds and runs your apps. The C# language server also needs it.
# -----------------------------------------------------------------------------
step 'Step 3: .NET 10 SDK'
if has_sdk10; then echo 'Already installed.'
else
    case $manager in
        apk)  try_packages dotnet10-sdk || true ;;
        brew) ;;   # its dotnet@10 is not put on PATH
        *)    try_packages dotnet-sdk-10.0 || true ;;
    esac
fi
if ! has_sdk10; then
    echo "Using Microsoft's install script instead."
    # .NET needs the ICU library for languages and dates. Its name differs.
    case $manager in
        apt-get) install_packages bash libicu-dev ;;
        pacman)  install_packages bash icu ;;
        apk)     install_packages bash icu-libs icu-data-full libstdc++ ;;
        brew)    install_packages icu4c ;;
        *)       install_packages bash libicu ;;
    esac
    curl -fsSL -o "$temp/dotnet-install.sh" https://dot.net/v1/dotnet-install.sh
    bash "$temp/dotnet-install.sh" --channel 10.0 --install-dir "$HOME/.dotnet"
    export DOTNET_ROOT="$HOME/.dotnet"
    export PATH="$DOTNET_ROOT:$PATH"
    has_sdk10 || fail 'The .NET 10 SDK could not be installed.'
fi


# -----------------------------------------------------------------------------
# Step 4: Install Neovim
# Version 0.12 or newer is required by the C# plugin. The one in Debian and Ubuntu is
# often too old, so there the official release is used.
# -----------------------------------------------------------------------------
step 'Step 4: Neovim'
has nvim || [ "$manager" = apt-get ] || try_packages neovim || true
if ! has nvim || ! is_at_least "$(nvim_version)" 0.12; then
    need_glibc 'Neovim 0.12'
    echo 'Downloading the official Neovim release.'
    name="nvim-linux-$nvim_arch"
    curl -fL -o "$temp/nvim.tar.gz" "https://github.com/neovim/neovim/releases/latest/download/$name.tar.gz"
    tar -xzf "$temp/nvim.tar.gz" -C "$temp"
    "$temp/$name/bin/nvim" --version >/dev/null || fail 'The downloaded Neovim does not run on this system.'
    rm -rf "$opt/nvim"
    mv "$temp/$name" "$opt/nvim"
    ln -sf "$opt/nvim/bin/nvim" "$bin/nvim"
    hash -r
fi
is_at_least "$(nvim_version)" 0.12 || fail "Neovim $(nvim_version) is too old."
echo "Neovim $(nvim_version)"


# -----------------------------------------------------------------------------
# Step 5: Install the language servers (C# / Razor, Lua, HTML and CSS)
# "tool update" installs the C# server if missing, or updates it.
# -----------------------------------------------------------------------------
step 'Step 5: Language servers'
dotnet tool update --global roslyn-language-server --prerelease

# Lua language server, used when editing this Neovim config. apt and dnf have no package.
if has lua-language-server; then echo 'lua-language-server already installed.'
else
    case $manager in
        apt-get|dnf) ;;
        *) try_packages lua-language-server || true ;;
    esac
fi
if ! has lua-language-server; then
    need_glibc 'lua-language-server'
    echo 'Downloading the official lua-language-server release.'
    # The "latest" page leads to a page that has the version at its end
    page=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/LuaLS/lua-language-server/releases/latest)
    version=${page##*/}
    curl -fL -o "$temp/lua.tar.gz" "https://github.com/LuaLS/lua-language-server/releases/download/$version/lua-language-server-$version-linux-$short_arch.tar.gz"
    rm -rf "$opt/lua-language-server"
    mkdir "$opt/lua-language-server"
    tar -xzf "$temp/lua.tar.gz" -C "$opt/lua-language-server"
    # A link does not work here: the server looks for its files next to itself
    printf '#!/bin/sh\nexec "%s/lua-language-server/bin/lua-language-server" "$@"\n' "$opt" > "$bin/lua-language-server"
    chmod +x "$bin/lua-language-server"
fi

# HTML and CSS language servers, in one npm package. They run on Node.js 22 or newer.
# The HTML one is also for the HTML in Razor files (lua/html_lsp.lua, lua/css_lsp.lua).
if has vscode-html-language-server; then echo 'HTML and CSS language servers already installed.'
else
    if ! has node; then
        case $manager in
            brew) try_packages node || true ;;
            dnf)  try_packages nodejs || true ;;   # brings npm
            *)    try_packages nodejs npm || true ;;
        esac
        hash -r
    fi
    if ! has_node22; then
        need_glibc 'Node.js 22'
        echo 'Downloading the official Node.js release.'
        url=https://nodejs.org/dist/latest-v24.x
        name=$(curl -fsSL "$url/SHASUMS256.txt" | sed -n "s/.* \(node-v.*-linux-$short_arch\)\.tar\.gz\$/\1/p")
        [ -n "$name" ] || fail 'No Node.js download found.'
        curl -fL -o "$temp/node.tar.gz" "$url/$name.tar.gz"
        tar -xzf "$temp/node.tar.gz" -C "$temp"
        rm -rf "$opt/node"
        mv "$temp/$name" "$opt/node"
        for tool in node npm npx; do ln -sf "$opt/node/bin/$tool" "$bin/$tool"; done
        hash -r
        has_node22 || fail 'Node.js could not be installed.'
    fi
    # In ~/.local, so it needs no administrator
    npm install --global --prefix "$HOME/.local" vscode-langservers-extracted
fi


# -----------------------------------------------------------------------------
# Step 6: Check the Neovim config
# -----------------------------------------------------------------------------
step 'Step 6: Neovim config'
config="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
[ -f "$config/init.lua" ] || fail "No config found. Clone your config repository into $config, then run this again."
echo "Found $config/init.lua"

# The Lua language server finds the project folder by its .git folder. With it,
# the server also knows Neovim's own functions (see lua/lua_lsp.lua).
[ -e "$config/.git" ] || git init --quiet "$config"

# -----------------------------------------------------------------------------
# Step 7: Download the plugins
# Starts Neovim without a window. It reads the config, downloads the plugins,
# then quits.
# -----------------------------------------------------------------------------
step 'Step 7: Neovim plugins'
nvim --headless '+qa'
echo


# -----------------------------------------------------------------------------
# Step 8: Trust the local HTTPS certificate
# Lets your browser open https://localhost without a warning. Not every system
# supports this, so the script continues either way.
# -----------------------------------------------------------------------------
step 'Step 8: Local HTTPS certificate'
dotnet dev-certs https --trust || warn 'Certificate not fully trusted. Your browser may show a warning for https://localhost.'


# -----------------------------------------------------------------------------
# Done: make the new tools available in every new terminal
# -----------------------------------------------------------------------------
case ${SHELL:-} in
    */bash) profile="$HOME/.bashrc" ;;
    */zsh)  profile="${ZDOTDIR:-$HOME}/.zshrc" ;;
    *)      profile="$HOME/.profile" ;;
esac
if ! grep -qs '# Added by setup-nvim.sh' "$profile"; then
    {
        echo
        echo '# Added by setup-nvim.sh'
        if [ -x "$HOME/.dotnet/dotnet" ]; then
            echo 'export DOTNET_ROOT="$HOME/.dotnet"'
            echo 'export PATH="$HOME/.dotnet:$PATH"'
        fi
        echo 'export PATH="$HOME/.local/bin:$HOME/.dotnet/tools:$PATH"'
    } >> "$profile"
    echo "Added the tool folders to PATH in $profile"
fi
case ${SHELL:-} in
    */fish) warn 'fish does not read ~/.profile. Run: fish_add_path ~/.local/bin ~/.dotnet ~/.dotnet/tools' ;;
esac

# -----------------------------------------------------------------------------
# Step 9: Offer Treesitter highlighting (optional)
# Asked, not installed by default, because of the download size. Without a
# keyboard to answer on, it is skipped.
# -----------------------------------------------------------------------------
step 'Step 9: Treesitter highlighting (optional)'
if grep -q nvim-treesitter "$config/init.lua"; then echo 'Already added.'
elif [ ! -t 0 ]; then echo 'Skipped. See README.md to add it later.'
else
    warn 'This downloads a C compiler and tools if you do not have them, which can be large.'
    printf 'Install Treesitter highlighting? [y/N] '
    read -r answer || answer=
    case $answer in
        [Yy]|[Yy][Ee][Ss])
            sh "$(dirname "$0")/scripts-sh/add-treesitter-highlighting.sh" || warn 'Treesitter was not added.' ;;
        *) echo 'Skipped. See README.md to add it later.' ;;
    esac
fi

printf '\nSetup finished.\n'
echo 'Open a NEW terminal, go to your project folder and run: nvim .'
echo 'Run :checkhealth vim.lsp in a .cs or .razor file to confirm "roslyn" is active,'
echo 'in a .lua file to confirm "lua_ls" is active, and in a .html or .css file to confirm "html" or "cssls" is active.'
