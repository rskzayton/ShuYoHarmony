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
$expectedProfileType = if ($BuildMode -eq 'release') { 'release' } else { 'debug' }
$matchedProfile = $false
foreach ($pm in [regex]::Matches($signRaw, '"profile"\s*:\s*"([^"]+)"')) {
  $p7bPath = $pm.Groups[1].Value -replace '\\\\', '\'
  if (Test-Path $p7bPath) {
    $p7bRaw = [System.IO.File]::ReadAllText($p7bPath, [System.Text.Encoding]::GetEncoding(28591))
    $p7bBundle = [regex]::Match($p7bRaw, '"bundle-name"\s*:\s*"([^"]+)"').Groups[1].Value
    $p7bType = [regex]::Match($p7bRaw, '"type"\s*:\s*"([^"]+)"').Groups[1].Value
    if ($p7bBundle -eq $bundleName -and $p7bType -eq $expectedProfileType) {
      $matchedProfile = $true
      Write-Host ("  [SIGN] Verified profile: $(Split-Path $p7bPath -Leaf) (type=$p7bType, bundle=$p7bBundle)") -ForegroundColor Green
      break
    }
  }
}
if (-not $matchedProfile) {
  throw "No profile referenced in .sign/sign-config.json5 matches bundleName='$bundleName' and type='$expectedProfileType'."
}

if (-not $env:JAVA_HOME -or -not (Test-Path $env:JAVA_HOME)) {
  $defaultJbr = 'D:\Huawei\DevEco Studio\jbr'
  if (Test-Path $defaultJbr) {
    $env:JAVA_HOME = $defaultJbr
  }
}
if ($env:JAVA_HOME -and (Test-Path (Join-Path $env:JAVA_HOME 'bin'))) {
  $javaBin = Join-Path $env:JAVA_HOME 'bin'
  if ($env:PATH -notmatch [regex]::Escape($javaBin)) {
    $env:PATH = "$javaBin;$env:PATH"
  }
}

Write-Host ("=== Building signed $BuildMode package for $bundleName v$versionName ===") -ForegroundColor Cyan
$productName = if ($BuildMode -eq 'release') { 'release' } else { 'default' }
if ($BuildMode -eq 'release') {
  & devecocli build --product release --build-mode release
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
$hapDir = Join-Path $RepoRoot ("entry\build\default\outputs\$productName")
if (Test-Path $hapDir) {
  $candidates += Get-ChildItem -Path $hapDir -Filter '*-signed.hap' -File
}
$appDir = Join-Path $RepoRoot ("build\outputs\$productName")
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
