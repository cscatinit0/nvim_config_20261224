#!/bin/sh
# =============================================================================
# Install ECC (rules, skills, agents and hooks for Claude Code) for this
# config only (Linux)
#
# Needs Node.js 18 or newer, which brings npx:
#   sh ~/.config/nvim/scripts-sh/install-ecc.sh
#
# The files go to the .claude folder here, which Git ignores.
# "--enable-hooks" lets ECC run its own scripts while Claude Code works.
# =============================================================================

# Stop at the first error, and at names that are not set.
set -eu

if ! command -v npx >/dev/null 2>&1; then
    echo "npx is missing. Install Node.js 18 or newer from https://nodejs.org, then open a new terminal." >&2
    exit 1
fi

# ECC installs into the current folder, so go to the config folder first.
cd "$(dirname "$0")/.."
npx ecc-universal@2.2.3 install --profile core --target claude-project --enable-hooks
