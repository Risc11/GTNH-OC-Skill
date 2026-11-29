# new_app.ps1 - generate an OpenComputers project skeleton from this skill's templates.
# Usage:
#   powershell -File scripts/new_app.ps1 -Path C:\work -Name myapp
#   (pwsh works too if installed)

param(
  [string]$Path = (Get-Location).Path,
  [Parameter(Mandatory = $true)][string]$Name,
  [switch]$Force
)

$ErrorActionPreference = 'Stop'

if ($Name -notmatch '^[a-z][a-z0-9-]*$') {
  throw "Name must be kebab-case starting with a lowercase letter, e.g. myapp: $Name"
}

$skillRoot = Split-Path $PSScriptRoot -Parent
$tplDir = Join-Path $skillRoot 'templates/app'
$dest = Join-Path $Path $Name

if ((Test-Path $dest) -and -not $Force) {
  throw "Target already exists: $dest (use -Force to overwrite)"
}

New-Item -ItemType Directory -Force -Path $dest | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $dest 'lib') | Out-Null

$utf8 = New-Object System.Text.UTF8Encoding($false)

function Write-Text([string]$file, [string]$text) {
  [System.IO.File]::WriteAllText($file, $text, $utf8)
}

# Copy templates, replacing {{NAME}}.
Get-ChildItem -Path $tplDir -Recurse -File | ForEach-Object {
  $rel = $_.FullName.Substring($tplDir.Length) -replace '^[\\/]+', ''
  $target = Join-Path $dest $rel
  $parent = Split-Path $target -Parent
  if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
  $content = [System.IO.File]::ReadAllText($_.FullName)
  $content = $content.Replace('{{NAME}}', $Name)
  Write-Text $target $content
}

Write-Host "Generated: $dest"
Write-Host "Next steps:"
Write-Host "  powershell -File `"$PSScriptRoot/check_lua.ps1`" -Path `"$dest`"   # syntax only"
Write-Host "  then install and test inside Minecraft (/usr/bin/$Name)."
