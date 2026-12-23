# =============================================================================
# Minimal Neovim setup for C# / Razor Pages / Blazor on .NET 10, and for Lua
# (Windows 10)
#
# Run from a normal (not administrator) PowerShell window:
#   powershell -ExecutionPolicy Bypass -File .\setup-nvim.ps1
#
# Optional switches:
#   -Demo        also create and build a sample Blazor project in your home folder
#   -Treesitter  also install richer syntax colours (needs a C++ compiler, several GB)
#
# This script installs the tools only. The config files (init.lua, lua, colors) come
# from your Git repository, cloned into %LOCALAPPDATA%\nvim.
#
# Safe to run again: installed tools are skipped, and config files are not replaced.
# =============================================================================

param(
    [switch]$Demo,
    [switch]$Treesitter
)

# Stop at the first PowerShell error instead of continuing half-installed.
$ErrorActionPreference = 'Stop'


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
# The search window (lua/module_search.lua) uses ripgrep and fzf.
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
# Step 5: Install the language servers (C# / Razor, and Lua)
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


# -----------------------------------------------------------------------------
# Step 6 (only with -Treesitter): Install the tools that build syntax parsers
# Parsers are compiled on your machine, so this needs a C++ compiler and the
# tree-sitter command-line tool, version 0.26.1 or newer.
# -----------------------------------------------------------------------------
if ($Treesitter) {
    Write-Step 'Step 6: C++ compiler and tree-sitter'

    # vswhere ships with Visual Studio and reports whether C++ tools exist.
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $hasCpp = (Test-Path $vswhere) -and
        (& $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)
    if ($hasCpp) { Write-Host 'C++ compiler already installed.' }
    else {
        Install-Package 'Microsoft.VisualStudio.2022.BuildTools' @(
            '--override',
            '--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'
        )
    }

    if (Test-Command tree-sitter) { Write-Host 'tree-sitter already installed.' }
    else { Install-Package 'tree-sitter.tree-sitter-cli' }

    # "tree-sitter --version" looks like "tree-sitter 0.26.1".
    $versionLine = tree-sitter --version | Select-Object -First 1
    if ($versionLine -notmatch '(\d+\.\d+\.\d+)') { throw "Could not read the tree-sitter version: $versionLine" }
    if ([version]$Matches[1] -lt [version]'0.26.1') {
        throw "$versionLine is too old. Run: winget upgrade --id tree-sitter.tree-sitter-cli"
    }
}


# -----------------------------------------------------------------------------
# Step 7: Check the Neovim config
# Neovim reads its config from %LOCALAPPDATA%\nvim.
# -----------------------------------------------------------------------------
Write-Step 'Step 7: Neovim config'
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

# Extra config, added only with -Treesitter, and only once.
$treesitterConfig = @'

-- Richer syntax colours
vim.pack.add({ "https://github.com/nvim-treesitter/nvim-treesitter" }, { confirm = false })
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "cs", "razor", "html", "css", "javascript" },
  callback = function() pcall(vim.treesitter.start) end,
})
'@
if ($Treesitter -and -not (Select-String -Path $configFile -Pattern 'nvim-treesitter' -SimpleMatch -Quiet)) {
    # AppendAllText writes UTF-8 without a byte-order mark.
    [IO.File]::AppendAllText($configFile, "`n$treesitterConfig`n")
    Write-Host "Added syntax colours to $configFile"
}


# -----------------------------------------------------------------------------
# Step 8: Download the plugins
# Starts Neovim without a window. It reads the config, downloads the plugins,
# then quits.
# -----------------------------------------------------------------------------
Write-Step 'Step 8: Neovim plugins'
nvim --headless '+qa'
Assert-Success 'Installing Neovim plugins'

# With -Treesitter, compile the parsers and wait up to 10 minutes for them.
if ($Treesitter) {
    nvim --headless "+lua require('nvim-treesitter').install({'c_sharp','razor','html','css','javascript'}):wait(600000)" '+qa'
    Assert-Success 'Compiling syntax parsers'
}


# -----------------------------------------------------------------------------
# Step 9: Trust the local HTTPS certificate
# Lets your browser open https://localhost without a warning. Windows shows a
# confirmation box: click Yes. Declining only causes browser warnings, so the
# script continues either way.
# -----------------------------------------------------------------------------
Write-Step 'Step 9: Local HTTPS certificate'
dotnet dev-certs https --trust
if ($LASTEXITCODE -ne 0) { Write-Warning 'Certificate not trusted. You can run this step again later.' }


# -----------------------------------------------------------------------------
# Step 10 (only with -Demo): Create and build a sample Blazor project
# "-f net10.0" selects .NET 10 even if a newer SDK is installed.
# For Razor Pages, use "dotnet new webapp" instead of "dotnet new blazor".
# -----------------------------------------------------------------------------
if ($Demo) {
    Write-Step 'Step 10: Sample Blazor project'
    $demoDir = Join-Path $HOME 'BlazorDemo'
    if (Test-Path $demoDir) { Write-Host "$demoDir already exists, skipping." }
    else {
        dotnet new blazor -f net10.0 -o $demoDir
        Assert-Success 'Creating the sample project'
        dotnet build $demoDir
        Assert-Success 'Building the sample project'
    }
}


# -----------------------------------------------------------------------------
# Done
# -----------------------------------------------------------------------------
Write-Host "`nSetup finished." -ForegroundColor Green
Write-Host 'Open a NEW PowerShell window, go to your project folder and run: nvim .'
Write-Host 'Run :checkhealth vim.lsp in a .cs or .razor file to confirm "roslyn" is active,'
Write-Host 'and in a .lua file to confirm "lua_ls" is active.'
