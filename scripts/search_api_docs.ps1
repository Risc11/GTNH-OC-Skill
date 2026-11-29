# search_api_docs.ps1 - search the locally synced OpenComputers API docs.
# Usage:
#   powershell -File scripts/search_api_docs.ps1 -Query me_interface
#   powershell -File scripts/search_api_docs.ps1 -Query "getItemsInNetwork" -Max 20
#   powershell -File scripts/search_api_docs.ps1 -Query "reactor" -Lang en
# Docs are a read-only mirror; run sync_api_docs.ps1 first.

param(
  [Parameter(Mandatory = $true)][string]$Query,
  [ValidateSet('zh', 'en')][string]$Lang = 'zh',
  [int]$Max = 40,
  [string]$Docs,
  [switch]$Regex,
  [switch]$NoSync
)

$ErrorActionPreference = 'Stop'

$skillRoot = Split-Path $PSScriptRoot -Parent
if (-not $Docs) { $Docs = Join-Path $skillRoot 'api-docs' }

$root = Join-Path $Docs ("opencomputers-api-" + $Lang)
if (-not (Test-Path $root)) {
  if ($NoSync) {
    Write-Error "API docs not found: $root. Run: powershell -File `"$PSScriptRoot/sync_api_docs.ps1`""
  }
  # First API lookup triggers a clone/download; later lookups read the cache.
  Write-Host "API docs not found; cloning GTNotLeisure/OpenComputers-API-Docs ..."
  & (Join-Path $PSScriptRoot 'sync_api_docs.ps1') -Dest $Docs
  if (-not (Test-Path $root)) {
    Write-Error "sync failed; docs still missing: $root"
  }
}

$files = Get-ChildItem $root -Recurse -File -Filter '*.md'
$hits = @()
foreach ($f in $files) {
  $rel = $f.FullName.Substring($Docs.Length).TrimStart('\', '/')
  $lineNo = 0
  foreach ($line in (Get-Content $f.FullName -Encoding UTF8)) {
    $lineNo++
    $matched = if ($Regex) { $line -match $Query } else { $line.IndexOf($Query, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }
    if ($matched) {
      $hits += [pscustomobject]@{ File = $rel; Line = $lineNo; Text = $line.Trim() }
      if ($hits.Count -ge $Max) { break }
    }
  }
  if ($hits.Count -ge $Max) { break }
}

if ($hits.Count -eq 0) {
  Write-Host "no matches for: $Query"
  exit 0
}

$hits | ForEach-Object { "{0}:{1}: {2}" -f $_.File, $_.Line, $_.Text }
Write-Host ("matched {0} line(s) in {1}" -f $hits.Count, $root)
