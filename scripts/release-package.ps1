<#
.SYNOPSIS
  Signed release/debug packaging script for ShuYoHarmony (Windows PowerShell 5.1).

.DESCRIPTION
  Runs scripts/ci-verify.ps1 (static checks, unit tests, lint), validates .sign/sign-config.json5,
  builds signed HAP/APP artifacts, copies them into dist/v<version>/, and emits SHA256SUMS.txt.
#>
param(
  [ValidateSet('release', 'debug')]
  [string]$BuildMode = 'release',
  [switch]$SkipUnitTest,
  [switch]$SkipLint
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
Set-Location $RepoRoot

# Run verification gate without duplicate build
$verifyArgs = @('-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'ci-verify.ps1'), '-SkipBuild')
if ($SkipUnitTest) { $verifyArgs += '-SkipUnitTest' }
if ($SkipLint) { $verifyArgs += '-SkipLint' }
& powershell @verifyArgs
if ($LASTEXITCODE -ne 0) {
  throw "Pre-package verification failed with exit code $LASTEXITCODE"
}

$appJsonRaw = Get-Content (Join-Path $RepoRoot 'AppScope\app.json5') -Raw -Encoding UTF8
$versionName = [regex]::Match($appJsonRaw, '"versionName"\s*:\s*"([^"]+)"').Groups[1].Value
$bundleName = [regex]::Match($appJsonRaw, '"bundleName"\s*:\s*"([^"]+)"').Groups[1].Value

$signConfigPath = Join-Path $RepoRoot '.sign\sign-config.json5'
if (-not (Test-Path $signConfigPath)) {
  throw "Missing signing config: $signConfigPath (see docs/SIGNING_AND_RELEASE.md)"
}
$signRaw = Get-Content $signConfigPath -Raw -Encoding UTF8
if ($signRaw -notmatch [regex]::Escape($bundleName)) {
  throw "Signing config .sign/sign-config.json5 does not appear to match bundleName '$bundleName'."
}

Write-Host ("=== Building signed $BuildMode package for $bundleName v$versionName ===") -ForegroundColor Cyan
if ($BuildMode -eq 'release') {
  & devecocli build --build-mode release
} else {
  & devecocli build
}
if ($LASTEXITCODE -ne 0) {
  throw "Signed build failed with exit code $LASTEXITCODE"
}

$outDir = Join-Path $RepoRoot ("dist\v$versionName")
if (-not (Test-Path $outDir)) {
  New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

$candidates = @()
$hapDir = Join-Path $RepoRoot 'entry\build\default\outputs\default'
if (Test-Path $hapDir) {
  $candidates += Get-ChildItem -Path $hapDir -Filter '*-signed.hap' -File
}
$appDir = Join-Path $RepoRoot 'build\outputs\default'
if (Test-Path $appDir) {
  $candidates += Get-ChildItem -Path $appDir -Filter '*-signed.app' -File
}
if ($candidates.Count -eq 0) {
  throw 'No signed .hap or .app artifacts found after build.'
}

$hashLines = @()
foreach ($file in $candidates) {
  $dest = Join-Path $outDir $file.Name
  Copy-Item -Path $file.FullName -Destination $dest -Force
  $h = (Get-FileHash -Path $dest -Algorithm SHA256).Hash.ToLower()
  $hashLines += "$h  $($file.Name)"
  Write-Host ("  [OUTPUT] $dest ($h)") -ForegroundColor Green
}

$sumPath = Join-Path $outDir 'SHA256SUMS.txt'
Set-Content -Path $sumPath -Value ($hashLines -join "`r`n") -Encoding UTF8
Write-Host ("Checksums written to: $sumPath") -ForegroundColor Cyan
