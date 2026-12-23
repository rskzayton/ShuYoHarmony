<#
.SYNOPSIS
  Automated real-device A/B performance comparison script for ShuYoHarmony (Windows PowerShell 5.1).

.DESCRIPTION
  Measures cold-start latency (Ability onCreate -> Succeeded in loading ShuYo content),
  memory breakdown (hidumper --mem Total PSS / ArkTS / Native), and captures a hitrace
  dump (including ShuYo_* HiTraceMeter slices) importable in DevEco Studio Profiler.

  NOTE: Requires a physical HarmonyOS device connected via USB or wireless HDC.
  Huawei DevEco Profiler does NOT support emulators.
#>
param(
  [string]$BaselineHap = '',
  [string]$BaselineLabel = 'baseline',
  [string]$CandidateHap = '',
  [string]$CandidateLabel = 'candidate',
  [string]$BundleName = 'com.rinzemorino.shuyo',
  [string]$AbilityName = 'EntryAbility',
  [int]$ColdRuns = 5,
  [string]$DeviceSerial = '',
  [string]$OutDir = '.\profiler_results'
)

$ErrorActionPreference = 'Stop'
$Hdc = 'D:\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe'
if (-not (Test-Path $Hdc)) {
  $cmd = Get-Command hdc -ErrorAction SilentlyContinue
  if ($cmd) { $Hdc = $cmd.Source } else { throw "hdc.exe not found at $Hdc or PATH" }
}

function Invoke-Hdc {
  param([string[]]$ArgsList)
  if ($DeviceSerial.Length -gt 0) {
    & $Hdc -t $DeviceSerial @ArgsList
  } else {
    & $Hdc @ArgsList
  }
}

$targetsRaw = (& $Hdc list targets 2>&1) | ForEach-Object { "$_" }
$targets = $targetsRaw | Where-Object { $_.Trim().Length -gt 0 -and $_ -notmatch '^\[Empty\]' }
if ($targets.Count -eq 0) {
  Write-Host 'No HarmonyOS real device detected via hdc.' -ForegroundColor Yellow
  Write-Host 'Please connect your HarmonyOS device via USB (with USB debugging enabled)'
  Write-Host 'or pair wirelessly: hdc tconn <device-ip>:<port>'
  Write-Host 'Note: Huawei DevEco Profiler does NOT support emulators.'
  exit 0
}

if ($DeviceSerial.Length -eq 0) {
  $DeviceSerial = ($targets[0] -split '\s+')[0].Trim()
}
Write-Host ("Using device: " + $DeviceSerial) -ForegroundColor Cyan

if (-not (Test-Path $OutDir)) {
  New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
}

function Get-Stats {
  param([double[]]$Values)
  if ($Values.Count -eq 0) {
    return @{ Median = 0; P90 = 0; Min = 0; Max = 0 }
  }
  $sorted = $Values | Sort-Object
  $n = $sorted.Count
  $mid = [Math]::Floor($n / 2)
  $median = if ($n % 2 -eq 1) { $sorted[$mid] } else { ($sorted[$mid - 1] + $sorted[$mid]) / 2.0 }
  $p90Idx = [Math]::Min($n - 1, [Math]::Ceiling(0.9 * $n) - 1)
  return @{
    Median = [Math]::Round($median, 1)
    P90 = [Math]::Round($sorted[$p90Idx], 1)
    Min = [Math]::Round($sorted[0], 1)
    Max = [Math]::Round($sorted[$n - 1], 1)
  }
}

function Parse-HilogTimeMs {
  param([string]$Line)
  $m = [regex]::Match($Line, '(\d{2}:\d{2}:\d{2}\.\d{3})')
  if (-not $m.Success) { return -1 }
  $dt = [DateTime]::ParseExact($m.Groups[1].Value, 'HH:mm:ss.fff', $null)
  return ($dt.Hour * 3600000) + ($dt.Minute * 60000) + ($dt.Second * 1000) + $dt.Millisecond
}

function Measure-Target {
  param(
    [string]$Label,
    [string]$HapPath
  )
  Write-Host ("=== Benchmarking: $Label ===") -ForegroundColor Green
  if ($HapPath.Length -gt 0) {
    if (-not (Test-Path $HapPath)) { throw "HAP file not found: $HapPath" }
    Invoke-Hdc @('install', '-r', $HapPath) | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Failed to install $HapPath" }
  }

  $launchTimes = @()
  $pssTotals = @()
  $arkTsHeaps = @()
  $nativeHeaps = @()

  for ($i = 1; $i -le $ColdRuns; $i++) {
    Invoke-Hdc @('shell', "aa force-stop $BundleName") | Out-Null
    Start-Sleep -Milliseconds 900
    Invoke-Hdc @('shell', 'hilog -r') | Out-Null

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    Invoke-Hdc @('shell', "aa start -a $AbilityName -b $BundleName") | Out-Null
    $loaded = $false
    $startMs = -1
    $endMs = -1

    for ($poll = 0; $poll -lt 40; $poll++) {
      Start-Sleep -Milliseconds 250
      $logs = (Invoke-Hdc @('shell', 'hilog -x -D 0x0000 -T ShuYo') 2>&1) -join "`n"
      if ($logs -match 'Ability onCreate') {
        $l1 = ($logs -split "`n" | Where-Object { $_ -match 'Ability onCreate' } | Select-Object -First 1)
        $startMs = Parse-HilogTimeMs -Line $l1
      }
      if ($logs -match 'Succeeded in loading ShuYo content') {
        $l2 = ($logs -split "`n" | Where-Object { $_ -match 'Succeeded in loading ShuYo content' } | Select-Object -First 1)
        $endMs = Parse-HilogTimeMs -Line $l2
        $loaded = $true
        break
      }
    }
    $sw.Stop()

    $elapsed = if ($loaded -and $startMs -ge 0 -and $endMs -ge $startMs) { $endMs - $startMs } else { $sw.Elapsed.TotalMilliseconds }
    $launchTimes += [double]$elapsed

    Start-Sleep -Milliseconds 1200
    $pidText = ((Invoke-Hdc @('shell', "pidof $BundleName") 2>&1) -join '').Trim()
    if ($pidText -match '^\d+') {
      $appPid = ([regex]::Match($pidText, '^\d+')).Value
      $memOut = (Invoke-Hdc @('shell', "hidumper --mem $appPid") 2>&1) -join "`n"
      $totalM = [regex]::Match($memOut, 'Total\s+(\d+)')
      $arkM = [regex]::Match($memOut, 'ark\s+ts\s+heap\s+(\d+)', 'IgnoreCase')
      $natM = [regex]::Match($memOut, 'native\s+heap\s+(\d+)', 'IgnoreCase')
      if ($totalM.Success) { $pssTotals += [double]$totalM.Groups[1].Value / 1024.0 }
      if ($arkM.Success) { $arkTsHeaps += [double]$arkM.Groups[1].Value / 1024.0 }
      if ($natM.Success) { $nativeHeaps += [double]$natM.Groups[1].Value / 1024.0 }
    }
    Write-Host ("  Run $i/$ColdRuns : launch=" + [Math]::Round($elapsed, 1) + " ms")
  }

  # Capture one hitrace dump including ShuYo_* HiTraceMeter slices
  $traceRemote = "/data/local/tmp/shuyo_$Label.ftrace"
  $traceLocal = Join-Path $OutDir "$Label.ftrace"
  Invoke-Hdc @('shell', "aa force-stop $BundleName") | Out-Null
  Start-Sleep -Milliseconds 600
  Invoke-Hdc @('shell', 'hitrace --trace_begin app ability ark graphic') | Out-Null
  Invoke-Hdc @('shell', "aa start -a $AbilityName -b $BundleName") | Out-Null
  Start-Sleep -Seconds 5
  Invoke-Hdc @('shell', "hitrace --trace_dump -o $traceRemote") | Out-Null
  Invoke-Hdc @('shell', 'hitrace --trace_finish') | Out-Null
  Invoke-Hdc @('file', 'recv', $traceRemote, $traceLocal) | Out-Null
  Invoke-Hdc @('shell', "rm -f $traceRemote") | Out-Null

  return @{
    Label = $Label
    Launch = Get-Stats -Values $launchTimes
    PssMB = Get-Stats -Values $pssTotals
    ArkTsMB = Get-Stats -Values $arkTsHeaps
    NativeMB = Get-Stats -Values $nativeHeaps
    TraceFile = $traceLocal
  }
}

$results = @()
if ($BaselineHap.Length -gt 0 -and $CandidateHap.Length -gt 0) {
  $results += Measure-Target -Label $BaselineLabel -HapPath $BaselineHap
  $results += Measure-Target -Label $CandidateLabel -HapPath $CandidateHap
} elseif ($CandidateHap.Length -gt 0) {
  $results += Measure-Target -Label $CandidateLabel -HapPath $CandidateHap
} else {
  $results += Measure-Target -Label 'current_installed' -HapPath ''
}

$reportPath = Join-Path $OutDir 'comparison_report.md'
$lines = @(
  '# ShuYoHarmony Real-Device Performance Report',
  '',
  "- Device: ``$DeviceSerial``",
  "- Bundle: ``$BundleName``",
  "- Cold runs per version: $ColdRuns",
  "- Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')",
  '',
  '| Version | Launch Median (ms) | Launch P90 (ms) | Total PSS Median (MB) | ArkTS Heap Median (MB) | Native Heap Median (MB) | Trace File |',
  '|---|---:|---:|---:|---:|---:|---|'
)

foreach ($r in $results) {
  $lines += "| $($r.Label) | $($r.Launch.Median) | $($r.Launch.P90) | $($r.PssMB.Median) | $($r.ArkTsMB.Median) | $($r.NativeMB.Median) | ``$($r.TraceFile)`` |"
}

$lines += ''
$lines += '## v0.9.0 SLO Check'
foreach ($r in $results) {
  $launchPass = if ($r.Launch.Median -le 1100) { 'PASS' } else { 'WARN' }
  $pssPass = if ($r.PssMB.Median -le 220) { 'PASS' } else { 'WARN' }
  $lines += "- **$($r.Label)**: Launch Median $($r.Launch.Median) ms (target <= 1100 ms: **$launchPass**), Total PSS $($r.PssMB.Median) MB (target <= 220 MB: **$pssPass**)"
}

if ($results.Count -eq 2 -and $results[0].Launch.Median -gt 0) {
  $b = $results[0]
  $c = $results[1]
  $launchDelta = [Math]::Round((($c.Launch.Median - $b.Launch.Median) / $b.Launch.Median) * 100, 1)
  $pssDelta = if ($b.PssMB.Median -gt 0) { [Math]::Round((($c.PssMB.Median - $b.PssMB.Median) / $b.PssMB.Median) * 100, 1) } else { 0 }
  $lines += ''
  $lines += "## Delta ($($c.Label) vs $($b.Label))"
  $lines += "- Cold-start median delta: **$launchDelta%** ($($b.Launch.Median) ms -> $($c.Launch.Median) ms)"
  $lines += "- Total PSS median delta: **$pssDelta%** ($($b.PssMB.Median) MB -> $($c.PssMB.Median) MB)"
}

Set-Content -Path $reportPath -Value ($lines -join "`r`n") -Encoding UTF8
Write-Host ("Report saved to: $reportPath") -ForegroundColor Cyan
