# =============================================================================
# Install ECC (rules, skills, agents and hooks for Claude Code) for this
# config only (Windows)
#
# Needs Node.js 18 or newer, which brings npx. From the config folder:
#   powershell -ExecutionPolicy Bypass -File .\scripts-ps\install-ecc.ps1
#
# The files go to the .claude folder here, which Git ignores.
# "--enable-hooks" lets ECC run its own scripts while Claude Code works.
# =============================================================================

# Stop at the first PowerShell error.
$ErrorActionPreference = 'Stop'

if (-not (Get-Command npx -ErrorAction SilentlyContinue)) {
    throw 'npx is missing. Install Node.js 18 or newer from https://nodejs.org, then open a new terminal.'
}

# ECC installs into the current folder, so go to the config folder first.
Push-Location (Split-Path $PSScriptRoot)
try {
    npx ecc-universal@2.2.3 install --profile core --target claude-project --enable-hooks
    if ($LASTEXITCODE -ne 0) { throw "Installing ECC failed (exit code $LASTEXITCODE)." }
}
finally { Pop-Location }
