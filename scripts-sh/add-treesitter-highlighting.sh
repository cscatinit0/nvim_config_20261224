#!/bin/sh
# =============================================================================
# Add Treesitter syntax highlighting to this Neovim config (Linux)
#
# Run setup-nvim.sh first. Then, as your normal user:
#   sh ~/.config/nvim/scripts-sh/add-treesitter-highlighting.sh
#
# Parsers are compiled on your machine, so this needs a C compiler and the
# tree-sitter command-line tool, version 0.26.1 or newer.
#
# Safe to run again: installed tools are skipped, and init.lua is changed only once.
# =============================================================================

# Stop at the first error, and at names that are not set.
set -eu


# -----------------------------------------------------------------------------
# Helper functions
# -----------------------------------------------------------------------------

step() { printf '\n==> %s\n' "$1"; }
warn() { printf 'Warning: %s\n' "$1" >&2; }
fail() { printf 'Error: %s\n' "$1" >&2; exit 1; }

# True if a command can be found on PATH.
has() { command -v "$1" >/dev/null 2>&1; }

# True if version $1 is $2 or newer, for example: is_at_least 0.26.3 0.26.1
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
updated=no
install_packages() {
    case $manager in
        apt-get)
            if [ "$updated" = no ]; then as_root apt-get update; updated=yes; fi
            as_root apt-get install -y "$@" ;;
        dnf)     as_root dnf install -y "$@" ;;
        pacman)  as_root pacman -S --needed --noconfirm "$@" ;;
        zypper)  as_root zypper --non-interactive install "$@" ;;
        apk)     as_root apk add "$@" ;;
        brew)    brew install "$@" ;;
        *)       fail "No known package manager found. Install these first: $*" ;;
    esac
}

tree_sitter_ok() {
    has tree-sitter && is_at_least "$(tree-sitter --version | cut -d ' ' -f 2)" 0.26.1
}


# -----------------------------------------------------------------------------
# Step 1: Check what setup-nvim.sh installs
# -----------------------------------------------------------------------------
step 'Step 1: Checking Neovim and the config'

# setup-nvim.sh may have put tools here, and an old terminal does not know it yet.
bin="$HOME/.local/bin"
mkdir -p "$bin"
export PATH="$bin:$PATH"

has nvim && has git || fail 'Neovim or Git was not found. Run setup-nvim.sh first.'
config="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
[ -f "$config/init.lua" ] || fail "No config found at $config/init.lua."
echo "Found $config/init.lua"


# -----------------------------------------------------------------------------
# Step 2: Install the tools that build syntax parsers
# -----------------------------------------------------------------------------
step 'Step 2: C compiler and tree-sitter'
manager=
for name in apt-get dnf pacman zypper apk brew; do
    if has "$name"; then manager=$name; break; fi
done

has curl || install_packages curl
if has cc; then echo 'C compiler already installed.'
else
    case $manager in
        apt-get) install_packages build-essential ;;
        apk)     install_packages build-base ;;
        *)       install_packages gcc ;;
    esac
fi

tree_sitter_ok || install_packages tree-sitter-cli || warn "$manager could not install tree-sitter-cli"
if ! tree_sitter_ok; then
    # The official download is built for glibc. Alpine uses musl, so it doesn't run there.
    [ "$manager" != apk ] || fail 'No usable tree-sitter 0.26.1 package. Use a newer Alpine release, then run this again.'
    case $(uname -m) in
        x86_64|amd64)  arch=x64 ;;
        aarch64|arm64) arch=arm64 ;;
        *) fail "This processor type is not supported: $(uname -m)" ;;
    esac
    echo 'Downloading the official tree-sitter release.'
    temp=$(mktemp -d)
    trap 'rm -rf "$temp"' EXIT
    curl -fL -o "$temp/tree-sitter.gz" "https://github.com/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-linux-$arch.gz"
    gzip -dc "$temp/tree-sitter.gz" > "$bin/tree-sitter"
    chmod +x "$bin/tree-sitter"
    hash -r
    tree_sitter_ok || fail 'tree-sitter 0.26.1 or newer could not be installed.'
fi
tree-sitter --version


# -----------------------------------------------------------------------------
# Step 3: Add the plugin to init.lua, only once
# -----------------------------------------------------------------------------
step 'Step 3: init.lua'
if grep -q nvim-treesitter "$config/init.lua"; then echo 'Already added.'
else
    cat >> "$config/init.lua" <<'LUA'

-- Richer syntax colours
vim.pack.add({ "https://github.com/nvim-treesitter/nvim-treesitter" }, { confirm = false })
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "cs", "razor", "html", "css", "javascript" },
  callback = function() pcall(vim.treesitter.start) end,
})
LUA
    echo "Added syntax colours to $config/init.lua"
fi


# -----------------------------------------------------------------------------
# Step 4: Download the plugin and compile the parsers
# Starts Neovim without a window. Compiling may take up to 10 minutes.
# -----------------------------------------------------------------------------
step 'Step 4: Plugin and parsers'
nvim --headless '+qa'
echo
nvim --headless "+lua require('nvim-treesitter').install({'c_sharp','razor','html','css','javascript'}):wait(600000)" '+qa'
echo

printf '\nTreesitter highlighting added. Restart Neovim.\n'
