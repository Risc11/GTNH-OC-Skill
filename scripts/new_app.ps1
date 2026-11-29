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
New-Item -ItemType Directory -Force -Path (Join-Path $dest 'tests') | Out-Null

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

# Copy the smoke-test environment so the project can test itself.
Copy-Item (Join-Path $skillRoot 'scripts/mock_oc.lua') (Join-Path $dest 'tests/mock_oc.lua') -Force
Copy-Item (Join-Path $skillRoot 'scripts/smoke.lua')    (Join-Path $dest 'tests/smoke.lua') -Force

$testLua = @'
-- tests/app.lua - project smoke test: start, log, quit, budget.
return function(Mock, skillDir)
  local root = skillDir:gsub("tests[/\\]$", "")
  local m = Mock.new({ w = 80, h = 25, tier = 2 })
  m:key("q", 16)
  m:interrupt()

  local ok, err = m:run(root .. "init.lua")
  assert(ok, "init crashed: " .. tostring(err))

  local log = m:readFile("/home/{{NAME}}.log")
  assert(log and log:find("start") and log:find("stop"), "log incomplete: " .. tostring(log))

  local budgetOk, msg = m:budgetOk(0.5)
  assert(budgetOk, "budget exceeded: " .. msg)
  return string.format("maxCost=%.4f", m.stats.maxFrameCost)
end
'@
Write-Text (Join-Path $dest 'tests/app.lua') $testLua.Replace('{{NAME}}', $Name)

Write-Host "Generated: $dest"
Write-Host "Next steps:"
Write-Host "  cd `"$dest`""
Write-Host "  powershell -File `"$PSScriptRoot/check_lua.ps1`" -Path `"$dest`""
Write-Host "  lua53 tests/smoke.lua tests/app.lua"
