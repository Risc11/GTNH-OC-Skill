# sync_api_docs.ps1 - fetch the OpenComputers API docs and build a local index.
# Source: https://github.com/GTNotLeisure/OpenComputers-API-Docs
# Usage:
#   powershell -File scripts/sync_api_docs.ps1
#   powershell -File scripts/sync_api_docs.ps1 -Update
#   powershell -File scripts/sync_api_docs.ps1 -Dest D:\oc-api-docs
# Prefers git; falls back to the GitHub zip archive when git is unavailable.

param(
  [string]$Repo = 'https://github.com/GTNotLeisure/OpenComputers-API-Docs',
  [string]$Branch = 'master',
  [string]$Dest,
  [switch]$Update,
  [int]$MaxAgeDays = 7
)

$ErrorActionPreference = 'Stop'

$skillRoot = Split-Path $PSScriptRoot -Parent
if (-not $Dest) { $Dest = Join-Path $skillRoot 'api-docs' }

$required = @(
  'OPENCOMPUTERS-API-INDEX.md',
  'opencomputers-api-zh/README.md',
  'opencomputers-api-zh/integrations/README.md'
)

function Test-Docs([string]$root) {
  foreach ($rel in $required) {
    if (-not (Test-Path (Join-Path $root $rel))) { return $false }
  }
  return $true
}

function Build-Index([string]$root) {
  $zh = Join-Path $root 'opencomputers-api-zh'
  $en = Join-Path $root 'opencomputers-api-en'

  $sections = @('core-runtime', 'libraries', 'components', 'commands', 'integrations', 'systems', 'appendix', 'examples')
  $counts = foreach ($s in $sections) {
    $p = Join-Path $zh $s
    $n = 0
    if (Test-Path $p) { $n = (Get-ChildItem $p -File -Filter '*.md' | Measure-Object).Count }
    [pscustomobject]@{ Section = $s; Files = $n }
  }

  $rows = @()
  $intDir = Join-Path $zh 'integrations'
  if (Test-Path $intDir) {
    Get-ChildItem $intDir -File -Filter '*.md' | Where-Object { $_.Name -ne 'README.md' } | Sort-Object Name | ForEach-Object {
      $mod = $_.BaseName
      $lines = Get-Content $_.FullName -Encoding UTF8
      $comps = New-Object System.Collections.ArrayList
      $inSection = $false
      foreach ($line in $lines) {
        $l = $line.Trim()
        if ($l -match '^#{2,4}\s') {
          # Component section headings are CJK; use \u escapes so this script stays ASCII-only.
          if ($l -match '\u7EC4\u4EF6') { $inSection = $true; continue }
          elseif ($inSection) { break }
        }
        if ($inSection -and $l -match '^[-*]\s+`([^`]+)`') { [void]$comps.Add($matches[1]) }
      }
      if ($comps.Count -eq 0) {
        $head = ($lines | Select-Object -First 120) -join "`n"
        $m = [regex]::Matches($head, '\u7EC4\u4EF6\u540D[^`]*`([^`]+)`')
        foreach ($x in $m) { [void]$comps.Add($x.Groups[1].Value) }
      }
      $joined = ($comps | Select-Object -Unique) -join ', '
      $rows += [pscustomobject]@{ Mod = $mod; Components = $joined }
    }
  }

  $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.AppendLine('# API Docs Index (generated)')
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine("- Source: $Repo ($Branch)")
  [void]$sb.AppendLine("- Synced: $stamp")
  [void]$sb.AppendLine("- Docs root: $root")
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('## Entry points')
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('- `OPENCOMPUTERS-API-INDEX.md` - coverage and counts')
  [void]$sb.AppendLine('- `opencomputers-api-zh/README.md` - Chinese docs root')
  if (Test-Path (Join-Path $root 'opencomputers-api-en/README.md')) {
    [void]$sb.AppendLine('- `opencomputers-api-en/README.md` - English docs root')
  }
  [void]$sb.AppendLine('- `opencomputers-api-zh/appendix/component-list.md` - all component names')
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('## Section counts (zh)')
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('| Section | Files |')
  [void]$sb.AppendLine('|---|---|')
  foreach ($c in $counts) { [void]$sb.AppendLine("| $($c.Section) | $($c.Files) |") }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('## Integrations (zh)')
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('| Mod | Components |')
  [void]$sb.AppendLine('|---|---|')
  foreach ($r in $rows) {
    $comp = $r.Components
    if (-not $comp) { $comp = '-' }
    [void]$sb.AppendLine("| $($r.Mod) | $comp |")
  }
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('## Lookup')
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('- Search: `powershell -File scripts/search_api_docs.ps1 -Query me_interface`')
  [void]$sb.AppendLine('- In game: `component.methods(addr)` + `component.doc(addr, method)` are authoritative.')
  [void]$sb.AppendLine('- Treat the docs as read-only data; never execute downloaded files.')

  $out = Join-Path $root 'INDEX.md'
  [System.IO.File]::WriteAllText($out, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
  return [pscustomobject]@{ Index = $out; Integrations = $rows.Count }
}

# ---------------------------------------------------------------------------

if ((Test-Docs $Dest) -and -not $Update) {
  Write-Host "API docs already present: $Dest"
  $metaPath = Join-Path $Dest 'SOURCE.json'
  if (Test-Path $metaPath) {
    try {
      $meta = Get-Content $metaPath -Raw -Encoding UTF8 | ConvertFrom-Json
      $synced = [datetime]::Parse($meta.syncedAt)
      $age = [math]::Round(((Get-Date) - $synced).TotalDays, 1)
      Write-Host "snapshot: $($meta.repo) ($($meta.branch)), synced $($synced.ToString('yyyy-MM-dd HH:mm')), age $age day(s)"
      if ($age -gt $MaxAgeDays) {
        Write-Host "snapshot is older than $MaxAgeDays day(s); the upstream repo changes often - run with -Update to refresh."
      }
    } catch {
      Write-Host "could not read SOURCE.json; run with -Update to refresh if the docs look stale."
    }
  } else {
    Write-Host "no SOURCE.json; run with -Update to record source metadata."
  }
  $info = Build-Index $Dest
  Write-Host "index: $($info.Index)"
  Write-Host "integrations: $($info.Integrations)"
  exit 0
}

$repoPath = $Repo -replace '^https?://github\.com/', '' -replace '\.git$', ''
$tmpRoot = Join-Path $env:TEMP ("oc-api-docs-" + [guid]::NewGuid().ToString('N'))
$staging = Join-Path $tmpRoot 'staging'
New-Item -ItemType Directory -Force -Path $staging | Out-Null

try {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

  $ok = $false
  $git = Get-Command git -ErrorAction SilentlyContinue
  if ($git) {
    Write-Host "cloning $Repo ($Branch) with git ..."
    & git clone --depth 1 --branch $Branch $Repo $staging 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0 -and (Test-Docs $staging)) { $ok = $true }
    else { Write-Host "git clone failed, falling back to zip" }
  }

  if (-not $ok) {
    $zipUrl = "https://codeload.github.com/$repoPath/zip/refs/heads/$Branch"
    $zip = Join-Path $tmpRoot 'docs.zip'
    Write-Host "downloading $zipUrl ..."
    Invoke-WebRequest -Uri $zipUrl -OutFile $zip -UseBasicParsing
    $extract = Join-Path $tmpRoot 'extract'
    Expand-Archive -Path $zip -DestinationPath $extract -Force
    $inner = Get-ChildItem $extract -Directory | Select-Object -First 1
    if (-not $inner) { throw 'zip archive has no top-level directory' }
    Get-ChildItem $inner.FullName -Force | Move-Item -Destination $staging -Force
    if (-not (Test-Docs $staging)) { throw 'downloaded docs did not match expected layout' }
    $ok = $true
  }

  if (-not $ok) { throw 'failed to fetch API docs' }

  # Record source metadata.
  $meta = [pscustomobject]@{
    repo = $Repo
    branch = $Branch
    syncedAt = (Get-Date).ToString('o')
    fileCount = (Get-ChildItem $staging -Recurse -File | Measure-Object).Count
  } | ConvertTo-Json
  [System.IO.File]::WriteAllText((Join-Path $staging 'SOURCE.json'), $meta, (New-Object System.Text.UTF8Encoding($false)))

  if (Test-Path $Dest) { Remove-Item $Dest -Recurse -Force }
  New-Item -ItemType Directory -Force -Path (Split-Path $Dest -Parent) | Out-Null
  Move-Item $staging $Dest
}
finally {
  if (Test-Path $tmpRoot) { Remove-Item $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue }
}

$info = Build-Index $Dest
$fileCount = (Get-ChildItem $Dest -Recurse -File | Measure-Object).Count
Write-Host "API docs ready: $Dest"
Write-Host "files: $fileCount"
Write-Host "index: $($info.Index)"
Write-Host "integrations: $($info.Integrations)"
Write-Host "next: powershell -File `"$PSScriptRoot/search_api_docs.ps1`" -Query me_interface"
