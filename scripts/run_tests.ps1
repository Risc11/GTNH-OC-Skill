# run_tests.ps1 - syntax check plus all smoke tests for this skill.
# Usage: powershell -File scripts/run_tests.ps1 [-LuaBin <dir>]
param([string]$LuaBin)

$ErrorActionPreference = 'Stop'
$skillRoot = Split-Path $PSScriptRoot -Parent

function Find-Lua {
  $names = @('lua53.exe', 'lua.exe', 'lua5.3.exe', 'lua53', 'lua', 'lua5.3')
  $dirs = @()
  if ($LuaBin) { $dirs += $LuaBin }
  if ($env:LUA_BIN) { $dirs += $env:LUA_BIN }
  $dirs += ($env:PATH -split ';' | Where-Object { $_ })
  $probe = $skillRoot
  for ($i = 0; $i -lt 6 -and $probe; $i++) {
    $dirs += (Join-Path $probe 'Lua5.3')
    $probe = Split-Path $probe -Parent
  }
  foreach ($d in $dirs) {
    foreach ($n in $names) {
      $candidate = Join-Path $d $n
      if (Test-Path $candidate -PathType Leaf) { return (Resolve-Path $candidate).Path }
    }
  }
  foreach ($n in @('lua53', 'lua', 'lua5.3')) {
    $cmd = Get-Command $n -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
  }
  return $null
}

$lua = Find-Lua
if (-not $lua) { Write-Error "lua 5.3 not found. Pass -LuaBin <dir> or set LUA_BIN." }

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

  $failed = 0
  Get-ChildItem (Join-Path $skillRoot 'tests') -File -Filter '*.lua' | ForEach-Object {
    & $lua 'scripts/smoke.lua' ("tests/" + $_.Name)
    if ($LASTEXITCODE -ne 0) { $failed++ }
  }
  if ($failed -gt 0) { Write-Host "$failed smoke test(s) failed"; exit 1 }
  Write-Host "All checks passed"
}
finally {
  Pop-Location
}
