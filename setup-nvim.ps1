# =============================================================================
# Minimal Neovim setup for C# / Razor Pages / Blazor on .NET 10, and for Lua
# (Windows 10)
#
# Run from a normal (not administrator) PowerShell window:
#   powershell -ExecutionPolicy Bypass -File .\setup-nvim.ps1
#
# This script installs the tools only. The config files (init.lua, lua, colors) come
# from your Git repository, cloned into %LOCALAPPDATA%\nvim.
#
# Safe to run again: installed tools are skipped, and config files are not replaced.
# =============================================================================

# Stop at the first PowerShell error instead of continuing half-installed.
$ErrorActionPreference = 'Stop'

if ($args) { throw "This script takes no switches. Extra steps are in the scripts-ps folder." }


# -----------------------------------------------------------------------------
# Helper functions
# -----------------------------------------------------------------------------

# Print a visible heading for each step.
function Write-Step($Text) {
    Write-Host "`n==> $Text" -ForegroundColor Cyan
}

# Return $true if a command can be found on PATH.
function Test-Command($Name) {
    [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

# Programs like winget and dotnet report failure through an exit code, which
# PowerShell ignores by default. This turns a failure into a real error.
function Assert-Success($What) {
    if ($LASTEXITCODE -ne 0) { throw "$What failed (exit code $LASTEXITCODE)." }
}

# Installers change PATH in the registry, but this window keeps its old copy.
# Reload it so new tools work without opening another window.
function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user;$env:Path"
}

# Install one package with winget. The two "accept" flags agree to the package
# and source terms for you, so the script does not stop to ask.
function Install-Package($Id, [string[]]$Extra = @()) {
    winget install --id $Id --exact --source winget `
        --accept-package-agreements --accept-source-agreements @Extra
    Assert-Success "Installing $Id"
    Update-SessionPath
}


# -----------------------------------------------------------------------------
# Step 1: Check that winget exists
# winget is the Windows package manager. Everything else is installed with it.
# -----------------------------------------------------------------------------
Write-Step 'Step 1: Checking winget'
if (-not (Test-Command winget)) {
    throw "winget was not found. Install 'App Installer' from the Microsoft Store, then run this again."
}


# -----------------------------------------------------------------------------
# Step 2: Install Git, ripgrep and fzf
# Neovim's built-in plugin manager uses Git to download plugins.
# The search window (lua/module_search.lua) uses ripgrep and fzf, the project tree (lua/explorer.lua) ripgrep.
# -----------------------------------------------------------------------------
Write-Step 'Step 2: Git, ripgrep and fzf'
if (Test-Command git) { Write-Host 'Git already installed.' }
else { Install-Package 'Git.Git' }
if (Test-Command rg) { Write-Host 'ripgrep already installed.' }
else { Install-Package 'BurntSushi.ripgrep.MSVC' }
if (Test-Command fzf) { Write-Host 'fzf already installed.' }
else { Install-Package 'junegunn.fzf' }


# -----------------------------------------------------------------------------
# Step 3: Install the .NET 10 SDK
# Builds and runs your apps. The C# language server also needs it.
# -----------------------------------------------------------------------------
Write-Step 'Step 3: .NET 10 SDK'
$hasSdk10 = (Test-Command dotnet) -and ((dotnet --list-sdks) -match '^10\.')
if ($hasSdk10) { Write-Host 'Already installed.' }
else { Install-Package 'Microsoft.DotNet.SDK.10' }


# -----------------------------------------------------------------------------
# Step 4: Install Neovim
# Version 0.12 or newer is required by the C# plugin.
# -----------------------------------------------------------------------------
Write-Step 'Step 4: Neovim'
if (Test-Command nvim) { Write-Host 'Already installed.' }
else { Install-Package 'Neovim.Neovim' }

# The first line of "nvim --version" looks like "NVIM v0.13.0".
$versionLine = nvim --version | Select-Object -First 1
if ($versionLine -notmatch 'v(\d+\.\d+)') { throw "Could not read the Neovim version: $versionLine" }
if ([version]$Matches[1] -lt [version]'0.12') {
    throw "$versionLine is too old. Run: winget upgrade --id Neovim.Neovim"
}
Write-Host $versionLine


# -----------------------------------------------------------------------------
# Step 5: Install the language servers (C# / Razor, Lua, HTML and CSS)
# This is Microsoft's Roslyn server. It provides completion, errors, rename and
# go-to-definition in .cs, .razor and .cshtml files.
# "tool update" installs it if missing, or updates it if already present.
# -----------------------------------------------------------------------------
Write-Step 'Step 5: Language servers'
dotnet tool update --global roslyn-language-server --prerelease
Assert-Success 'Installing roslyn-language-server'

# Global .NET tools live in this folder. Add it to your user PATH if missing,
# otherwise Neovim cannot find the server.
$toolsDir = Join-Path $env:USERPROFILE '.dotnet\tools'
Update-SessionPath
if (-not (Test-Command roslyn-language-server)) {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    [Environment]::SetEnvironmentVariable('Path', "$userPath;$toolsDir", 'User')
    Update-SessionPath
}

# Lua language server, used when editing this Neovim config.
if (Test-Command lua-language-server) { Write-Host 'lua-language-server already installed.' }
else { Install-Package 'LuaLS.lua-language-server' }

# HTML and CSS language servers, in one npm package. They run on Node.js 22 or newer.
# The HTML one is also for the HTML in Razor files (lua\html_lsp.lua, lua\css_lsp.lua).
if (Test-Command vscode-html-language-server) { Write-Host 'HTML and CSS language servers already installed.' }
else {
    if (-not (Test-Command node)) { Install-Package 'OpenJS.NodeJS.LTS' }
    $nodeVersion = (node --version).TrimStart('v')   # looks like "v24.18.0"
    if ([version]$nodeVersion -lt [version]'22.0') {
        Write-Warning "Node.js $nodeVersion is too old for the HTML and CSS language servers. Update it to 22 or newer, then run this again."
    }
    else {
        npm.cmd install --global 'vscode-langservers-extracted'
        Assert-Success 'Installing the HTML and CSS language servers'
        Update-SessionPath
    }
}


# -----------------------------------------------------------------------------
# Step 6: Check the Neovim config
# Neovim reads its config from %LOCALAPPDATA%\nvim.
# -----------------------------------------------------------------------------
Write-Step 'Step 6: Neovim config'
$configDir = Join-Path $env:LOCALAPPDATA 'nvim'
$configFile = Join-Path $configDir 'init.lua'
if (-not (Test-Path $configFile)) {
    throw "No config found. Clone your config repository into $configDir, then run this again."
}
Write-Host "Found $configFile"

# The Lua language server finds the project folder by its .git folder. With it,
# the server also knows Neovim's own functions (see lua\lua_lsp.lua).
if (Test-Path (Join-Path $configDir '.git')) { Write-Host 'Git project already set up.' }
else {
    git init --quiet $configDir
    Assert-Success 'Creating the Git project'
}

# -----------------------------------------------------------------------------
# Step 7: Download the plugins
# Starts Neovim without a window. It reads the config, downloads the plugins,
# then quits.
# -----------------------------------------------------------------------------
Write-Step 'Step 7: Neovim plugins'
nvim --headless '+qa'
Assert-Success 'Installing Neovim plugins'


# -----------------------------------------------------------------------------
# Step 8: Trust the local HTTPS certificate
# Lets your browser open https://localhost without a warning. Windows shows a
# confirmation box: click Yes. Declining only causes browser warnings, so the
# script continues either way.
# -----------------------------------------------------------------------------
Write-Step 'Step 8: Local HTTPS certificate'
dotnet dev-certs https --trust
if ($LASTEXITCODE -ne 0) { Write-Warning 'Certificate not trusted. You can run this step again later.' }


# -----------------------------------------------------------------------------
# Step 9: Offer Treesitter highlighting (optional)
# Asked, not installed by default, because of the download size. Without a
# keyboard to answer on, it is skipped.
# -----------------------------------------------------------------------------
Write-Step 'Step 9: Treesitter highlighting (optional)'
if (Select-String -Path $configFile -Pattern 'nvim-treesitter' -SimpleMatch -Quiet) {
    Write-Host 'Already added.'
}
elseif ([Console]::IsInputRedirected) { Write-Host 'Skipped. See README.md to add it later.' }
else {
    Write-Warning 'This can download several GB (a C++ compiler), if you do not have one yet.'
    if ((Read-Host 'Install Treesitter highlighting? [y/N]') -match '^\s*y(es)?\s*$') {
        try { & "$PSScriptRoot\scripts-ps\add-treesitter-highlighting.ps1" }
        catch { Write-Warning "Treesitter was not added: $_" }
    }
    else { Write-Host 'Skipped. See README.md to add it later.' }
}


# -----------------------------------------------------------------------------
# Done
# -----------------------------------------------------------------------------
Write-Host "`nSetup finished." -ForegroundColor Green
Write-Host 'Open a NEW PowerShell window, go to your project folder and run: nvim .'
Write-Host 'Run :checkhealth vim.lsp in a .cs or .razor file to confirm "roslyn" is active,'
Write-Host 'in a .lua file to confirm "lua_ls" is active, and in a .html or .css file to confirm "html" or "cssls" is active.'
