# check_lua.ps1 - batch syntax check for OpenOS-targeted Lua files.
# Usage:
#   powershell -File scripts/check_lua.ps1 -Path .\myapp
#   powershell -File scripts/check_lua.ps1 -Path .\myapp -LuaBin C:\path\to\Lua5.3
# Lookup order: -LuaBin, $env:LUA_BIN, PATH (luac/luac53/luac5.3), common Lua5.3 dirs.

param(
  [Parameter(Mandatory = $true)][string]$Path,
  [string]$LuaBin
)

$ErrorActionPreference = 'Stop'

function Find-Luac {
  $names = @('luac53.exe', 'luac.exe', 'luac5.3.exe', 'luac53', 'luac', 'luac5.3')
  $dirs = @()
  if ($LuaBin) { $dirs += $LuaBin }
  if ($env:LUA_BIN) { $dirs += $env:LUA_BIN }
  $dirs += ($env:PATH -split ';' | Where-Object { $_ })

  $probe = (Resolve-Path $Path).Path
  if (Test-Path $probe -PathType Leaf) { $probe = Split-Path $probe -Parent }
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

  foreach ($n in @('luac53', 'luac', 'luac5.3')) {
    $cmd = Get-Command $n -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
  }
  return $null
}

$luac = Find-Luac
if (-not $luac) {
  Write-Error "luac not found. Pass -LuaBin <dir> containing luac53.exe/luac.exe, or set LUA_BIN."
}

$target = (Resolve-Path $Path).Path
$files = @()
if (Test-Path $target -PathType Leaf) {
  if ($target -like '*.lua') { $files = @($target) }
} else {
  $files = Get-ChildItem -Path $target -Recurse -File -Filter '*.lua' | Select-Object -ExpandProperty FullName
}

if ($files.Count -eq 0) {
  Write-Host "No .lua files found: $target"
  exit 0
}

$failed = @()
foreach ($f in $files) {
  $output = & $luac -p $f 2>&1
  if ($LASTEXITCODE -ne 0) {
    $failed += [pscustomobject]@{ File = $f; Error = ($output -join ' ') }
  }
}

Write-Host "luac: $luac"
Write-Host ("Checked {0} file(s), failed {1}" -f $files.Count, $failed.Count)
if ($failed.Count -gt 0) {
  foreach ($x in $failed) {
    Write-Host ("FAIL {0}`n     {1}" -f $x.File, $x.Error)
  }
  exit 1
}
exit 0
