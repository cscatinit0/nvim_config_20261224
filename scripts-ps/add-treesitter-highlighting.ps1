# =============================================================================
# Add Treesitter syntax highlighting to this Neovim config (Windows)
#
# Run setup-nvim.ps1 first. Then, from a normal PowerShell window in the config folder:
#   powershell -ExecutionPolicy Bypass -File .\scripts-ps\add-treesitter-highlighting.ps1
#
# Parsers are compiled on your machine, so this needs a C++ compiler (several GB)
# and the tree-sitter command-line tool, version 0.26.1 or newer.
#
# Safe to run again: installed tools are skipped, and init.lua is changed only once.
# =============================================================================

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

# PowerShell ignores a failing exit code by default. This turns it into a real error.
function Assert-Success($What) {
    if ($LASTEXITCODE -ne 0) { throw "$What failed (exit code $LASTEXITCODE)." }
}

# Install one package with winget, then reload PATH so the new tool is found.
function Install-Package($Id, [string[]]$Extra = @()) {
    winget install --id $Id --exact --source winget `
        --accept-package-agreements --accept-source-agreements @Extra
    Assert-Success "Installing $Id"
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user;$env:Path"
}


# -----------------------------------------------------------------------------
# Step 1: Check what setup-nvim.ps1 installs
# -----------------------------------------------------------------------------
Write-Step 'Step 1: Checking Neovim and the config'
if (-not ((Test-Command nvim) -and (Test-Command git))) {
    throw 'Neovim or Git was not found. Run setup-nvim.ps1 first, then open a new window.'
}
$configFile = Join-Path $env:LOCALAPPDATA 'nvim\init.lua'
if (-not (Test-Path $configFile)) { throw "No config found at $configFile." }
Write-Host "Found $configFile"


# -----------------------------------------------------------------------------
# Step 2: Install the tools that build syntax parsers
# -----------------------------------------------------------------------------
Write-Step 'Step 2: C++ compiler and tree-sitter'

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
Write-Host $versionLine


# -----------------------------------------------------------------------------
# Step 3: Add the plugin to init.lua, only once
# -----------------------------------------------------------------------------
Write-Step 'Step 3: init.lua'
$treesitterConfig = @'

-- Richer syntax colours
vim.pack.add({ "https://github.com/nvim-treesitter/nvim-treesitter" }, { confirm = false })
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "cs", "razor", "html", "css", "javascript" },
  callback = function() pcall(vim.treesitter.start) end,
})
'@
if (Select-String -Path $configFile -Pattern 'nvim-treesitter' -SimpleMatch -Quiet) {
    Write-Host 'Already added.'
}
else {
    # AppendAllText writes UTF-8 without a byte-order mark.
    [IO.File]::AppendAllText($configFile, "`n$treesitterConfig`n")
    Write-Host "Added syntax colours to $configFile"
}


# -----------------------------------------------------------------------------
# Step 4: Download the plugin and compile the parsers
# Starts Neovim without a window. Compiling may take up to 10 minutes.
# -----------------------------------------------------------------------------
Write-Step 'Step 4: Plugin and parsers'
nvim --headless '+qa'
Assert-Success 'Installing the plugin'
nvim --headless "+lua require('nvim-treesitter').install({'c_sharp','razor','html','css','javascript'}):wait(600000)" '+qa'
Assert-Success 'Compiling syntax parsers'

Write-Host "`nTreesitter highlighting added. Restart Neovim." -ForegroundColor Green
