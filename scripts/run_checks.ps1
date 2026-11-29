# run_checks.ps1 - lightweight checks for this skill (no smoke/mock testing).
# Game behavior is verified in-game; here we only do syntax + script hygiene.
# Usage: powershell -File scripts/run_checks.ps1 [-LuaBin <dir>]
param([string]$LuaBin)

$ErrorActionPreference = 'Stop'
$skillRoot = Split-Path $PSScriptRoot -Parent

Push-Location $skillRoot
try {
  # Windows PowerShell 5.1 parses BOM-less .ps1 as ANSI; keep scripts ASCII-only.
  $badScripts = @()
  Get-ChildItem (Join-Path $skillRoot 'scripts') -File -Filter '*.ps1' | ForEach-Object {
    $bytes = [System.IO.File]::ReadAllBytes($_.FullName)
    if (($bytes | Where-Object { $_ -gt 127 }).Count -gt 0) { $badScripts += $_.Name }
  }
  if ($badScripts.Count -gt 0) {
    Write-Host ("non-ASCII bytes in script(s): " + ($badScripts -join ', '))
    exit 1
  }

  & (Join-Path $PSScriptRoot 'check_lua.ps1') -Path $skillRoot -LuaBin $LuaBin
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  Write-Host "Syntax checks passed (game behavior must be verified in Minecraft)."
}
finally {
  Pop-Location
}
