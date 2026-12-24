# =============================================================================
# Create and build a sample Blazor project in your home folder (Windows)
#
# Needs the .NET 10 SDK, which setup-nvim.ps1 installs. From the config folder:
#   powershell -ExecutionPolicy Bypass -File .\scripts-ps\create-blazor-sample.ps1
#
# Safe to run again: an existing BlazorDemo folder is left as it is.
# =============================================================================

# Stop at the first PowerShell error.
$ErrorActionPreference = 'Stop'

# dotnet reports failure through an exit code, which PowerShell ignores by
# default. This turns a failure into a real error.
function Assert-Success($What) {
    if ($LASTEXITCODE -ne 0) { throw "$What failed (exit code $LASTEXITCODE)." }
}

# "-f net10.0" selects .NET 10 even if a newer SDK is installed.
# For Razor Pages, use "dotnet new webapp" instead of "dotnet new blazor".
$demoDir = Join-Path $HOME 'BlazorDemo'
if (Test-Path $demoDir) { Write-Host "$demoDir already exists, skipping." }
else {
    dotnet new blazor -f net10.0 -o $demoDir
    Assert-Success 'Creating the sample project'
    dotnet build $demoDir
    Assert-Success 'Building the sample project'
}
