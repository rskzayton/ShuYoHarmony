<#
.SYNOPSIS
  Local & self-hosted CI verification gate for ShuYoHarmony (Windows PowerShell 5.1).

.DESCRIPTION
  Runs static compliance checks (version/bundleName sync, router_map <-> source <-> obfuscation sync,
  no tracked signing secrets, privacy policy version sync, official edition feature isolation),
  followed by optional Local Unit Tests, lint, and HarmonyOS build.
#>
param(
  [switch]$SkipUnitTest,
  [switch]$SkipLint,
  [switch]$SkipBuild,
  [ValidateSet('debug', 'release')]
  [string]$BuildMode = 'debug'
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
Set-Location $RepoRoot

function Write-Section([string]$Title) {
  Write-Host ''
  Write-Host ("=== $Title ===") -ForegroundColor Cyan
}

# 1. Static compliance gate
Write-Section 'Static Compliance Gate'

$appJsonRaw = Get-Content (Join-Path $RepoRoot 'AppScope\app.json5') -Raw -Encoding UTF8
$ohPkgRaw = Get-Content (Join-Path $RepoRoot 'entry\oh-package.json5') -Raw -Encoding UTF8
$constRaw = Get-Content (Join-Path $RepoRoot 'entry\src\main\ets\core\ShuYoConstants.ets') -Raw -Encoding UTF8

$appBundleMatch = [regex]::Match($appJsonRaw, '"bundleName"\s*:\s*"([^"]+)"')
$appVersionMatch = [regex]::Match($appJsonRaw, '"versionName"\s*:\s*"([^"]+)"')
$ohVersionMatch = [regex]::Match($ohPkgRaw, '"version"\s*:\s*"([^"]+)"')
$constBundleMatch = [regex]::Match($constRaw, "bundleName:\s*string\s*=\s*'([^']+)'")
$constVersionMatch = [regex]::Match($constRaw, "appVersion:\s*string\s*=\s*'([^']+)'")

if (-not ($appBundleMatch.Success -and $appVersionMatch.Success -and $ohVersionMatch.Success -and $constBundleMatch.Success -and $constVersionMatch.Success)) {
  throw 'Failed to extract versionName or bundleName from configuration files.'
}

$appBundle = $appBundleMatch.Groups[1].Value
$appVersion = $appVersionMatch.Groups[1].Value
$ohVersion = $ohVersionMatch.Groups[1].Value
$constBundle = $constBundleMatch.Groups[1].Value
$constVersion = $constVersionMatch.Groups[1].Value

if ($appBundle -ne $constBundle) {
  throw "bundleName mismatch: app.json5='$appBundle' vs ShuYoConstants.ets='$constBundle'"
}
if ($appVersion -ne $ohVersion -or $appVersion -ne $constVersion) {
  throw "version mismatch: app.json5='$appVersion', oh-package.json5='$ohVersion', ShuYoConstants.ets='$constVersion'"
}
Write-Host ("  [PASS] Version & bundleName synced: $appBundle v$appVersion") -ForegroundColor Green

# router_map <-> source file <-> obfuscation-rules.txt
$routerJson = Get-Content (Join-Path $RepoRoot 'entry\src\main\resources\base\profile\router_map.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$obfRaw = Get-Content (Join-Path $RepoRoot 'entry\obfuscation-rules.txt') -Raw -Encoding UTF8
foreach ($route in $routerJson.routerMap) {
  $srcPath = Join-Path $RepoRoot ("entry\" + ($route.pageSourceFile -replace '/', '\'))
  if (-not (Test-Path $srcPath)) {
    throw "router_map entry '$($route.name)' missing source file: $srcPath"
  }
  $bf = $route.buildFunction
  if ($obfRaw -notmatch ("(?m)^" + [regex]::Escape($bf) + "\s*$")) {
    throw "router_map buildFunction '$bf' is missing from entry/obfuscation-rules.txt"
  }
}
Write-Host ("  [PASS] router_map.json ($($routerJson.routerMap.Count) routes) synced with source & obfuscation rules") -ForegroundColor Green

# No tracked signing secrets
$trackedFiles = & git ls-files
$forbiddenSecretRe = '\.(p12|jks|keystore|cer|p7b|csr)$|^\.sign/'
foreach ($tf in $trackedFiles) {
  if ($tf -match $forbiddenSecretRe) {
    throw "Forbidden signing file tracked in git: $tf"
  }
}
Write-Host '  [PASS] No signing keys or certificates tracked in git' -ForegroundColor Green

# Privacy policy version sync
$privacyCodeRaw = Get-Content (Join-Path $RepoRoot 'entry\src\main\ets\core\ShuYoPrivacyPolicy.ets') -Raw -Encoding UTF8
$privacyDocRaw = Get-Content (Join-Path $RepoRoot 'docs\PRIVACY_POLICY.md') -Raw -Encoding UTF8
$privacyVerMatch = [regex]::Match($privacyCodeRaw, "policyVersion:\s*string\s*=\s*'([^']+)'")
if (-not $privacyVerMatch.Success) {
  throw 'Could not extract policyVersion from ShuYoPrivacyPolicy.ets'
}
$privacyVer = $privacyVerMatch.Groups[1].Value
if ($privacyDocRaw -notmatch [regex]::Escape($privacyVer)) {
  throw "docs/PRIVACY_POLICY.md does not contain policyVersion '$privacyVer'"
}
Write-Host ("  [PASS] Privacy policy version synced: $privacyVer") -ForegroundColor Green

# Official edition isolation check (main edition must not ship AI / Beta recharge / payment schemes)
if ($appBundle -eq 'com.rinzemorino.shuyo') {
  $moduleJsonRaw = Get-Content (Join-Path $RepoRoot 'entry\src\main\module.json5') -Raw -Encoding UTF8
  if ($moduleJsonRaw -match '"querySchemes"') {
    throw 'Official edition module.json5 must not declare payment querySchemes'
  }
  if ($obfRaw -match 'CampusAiPageBuilder|BetaCampusRechargePageBuilder') {
    throw 'Official edition obfuscation-rules.txt must not retain AI/Beta recharge builders'
  }
  if ((Test-Path (Join-Path $RepoRoot 'entry\src\main\ets\pages\subpages\CampusAiPage.ets')) -or
      (Test-Path (Join-Path $RepoRoot 'entry\src\main\ets\pages\subpages\BetaCampusRechargePage.ets'))) {
    throw 'Official edition must not include CampusAiPage or BetaCampusRechargePage'
  }
  Write-Host '  [PASS] Official edition feature isolation verified (no AI / Beta recharge / payment schemes)' -ForegroundColor Green
}

# Prepare DevEco toolchain env for test/lint/build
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
if (-not $env:DEVECO_SDK_HOME -or -not (Test-Path $env:DEVECO_SDK_HOME)) {
  $defaultSdk = 'D:\Huawei\DevEco Studio\sdk'
  if (Test-Path $defaultSdk) {
    $env:DEVECO_SDK_HOME = $defaultSdk
  }
}
$hvigorBin = 'D:\Huawei\DevEco Studio\tools\hvigor\bin'
$nodeBin = 'D:\Huawei\DevEco Studio\tools\node'
if ((Test-Path $hvigorBin) -and ($env:PATH -notmatch [regex]::Escape($hvigorBin))) {
  $env:PATH = "$hvigorBin;$nodeBin;$env:PATH"
}

# 2. Local Unit Tests
if (-not $SkipUnitTest) {
  Write-Section 'Local Unit Tests'
  $testScript = 'C:\Users\余中\.gemini\config\plugins\harmonyos-dev\skills\hmos-local-test\scripts\run_local_test.py'
  if (-not (Test-Path $testScript)) {
    throw "Local test runner not found: $testScript"
  }
  $pythonExe = 'C:\Python314\python.exe'
  if (-not (Test-Path $pythonExe)) {
    $pyCmd = Get-Command python -ErrorAction SilentlyContinue
    if ($pyCmd) { $pythonExe = $pyCmd.Source } else { throw 'python executable not found' }
  }
  & $pythonExe $testScript --project-path "$RepoRoot" --module entry
  if ($LASTEXITCODE -ne 0) {
    throw "Local unit tests failed with exit code $LASTEXITCODE"
  }
  Write-Host '  [PASS] Local unit tests passed' -ForegroundColor Green
}

# 3. Lint
if (-not $SkipLint) {
  Write-Section 'DevEco Lint Check'
  & devecocli check lint
  if ($LASTEXITCODE -ne 0) {
    throw "devecocli check lint failed with exit code $LASTEXITCODE"
  }
  Write-Host '  [PASS] Lint check passed' -ForegroundColor Green
}

# 4. Build
if (-not $SkipBuild) {
  Write-Section ("DevEco Build ($BuildMode)")
  if ($BuildMode -eq 'release') {
    & devecocli build --build-mode release
  } else {
    & devecocli build
  }
  if ($LASTEXITCODE -ne 0) {
    throw "devecocli build failed with exit code $LASTEXITCODE"
  }
  Write-Host ("  [PASS] Build ($BuildMode) succeeded") -ForegroundColor Green
}

Write-Host ''
Write-Host 'CI verification gate completed cleanly.' -ForegroundColor Green
