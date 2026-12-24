#!/bin/sh
# =============================================================================
# Create and build a sample Blazor project in your home folder (Linux)
#
# Needs the .NET 10 SDK, which setup-nvim.sh installs:
#   sh ~/.config/nvim/scripts-sh/create-blazor-sample.sh
#
# Safe to run again: an existing BlazorDemo folder is left as it is.
# =============================================================================

# Stop at the first error, and at names that are not set.
set -eu

# setup-nvim.sh may have put .NET here, and an old terminal does not know it yet.
if [ -x "$HOME/.dotnet/dotnet" ]; then
    export DOTNET_ROOT="$HOME/.dotnet"
    export PATH="$DOTNET_ROOT:$PATH"
fi

# "-f net10.0" selects .NET 10 even if a newer SDK is installed.
# For Razor Pages, use "dotnet new webapp" instead of "dotnet new blazor".
demo="$HOME/BlazorDemo"
if [ -e "$demo" ]; then echo "$demo already exists, skipping."
else
    dotnet new blazor -f net10.0 -o "$demo"
    dotnet build "$demo"
fi
