# bench-gate.ps1 -- yuv performance threshold gate (fail-closed, structured report).
#
# Runs `moon bench --target wasm`, parses each benchmark's mean time, and fails
# whenever a threshold is exceeded, a named benchmark is missing/unparsed, the
# fast path is not faster than the reference path, or the toolchain/bench command
# cannot be executed. Any unexpected condition fails the gate (fail-closed):
# there is no "skip" outcome and no silent pass.
#
# The gate emits a structured report (command / date / toolchain version / per
# benchmark measured ms / threshold / ratio / verdict / relative pairs / overall)
# so a CI log is auditable on its own.
#
# Usage:  powershell -NoProfile -File tools/bench-gate.ps1   (from the module root)
#         ./tools/bench-gate.ps1                             (pwsh 7 on CI)
# Exit:   0 = all gates pass, 1 = gate failed (see summary lines).
# Note:   this script is NOT part of the five quality gates; bench numbers never
#         count toward the five-gate pass count (see docs/CHANGELOG.md).
#
# Thresholds are absolute upper bounds in milliseconds (~3x headroom over the
# 2026-11-09 local measurements below; historical figures are from that run, not
# re-measured in this repo -- see the W4 re-measurement record in CHANGELOG):
#   to_rgb nv21 640x480        19.17 ms  ->  60 ms
#   to_rgb_fast nv21 640x480    7.71 ms  ->  30 ms
#   to_rgb i420 640x480        22.77 ms  ->  70 ms
#   to_rgb_fast i420 640x480    8.05 ms  ->  30 ms
#   rotate d90 640x480          2.24 ms  ->  10 ms
#   mirror_x 640x480            2.33 ms  ->  10 ms
# Relative gate: to_rgb_fast must be <= to_rgb for the same input (hard check).
# Any threshold change requires a re-measurement record + a CHANGELOG entry.
#
# HOST CALIBRATION NOTE (2026-11-27 re-measurement, thresholds FROZEN):
#   The numbers above come from a 2026-11-09 host. A 2026-11-27 re-measurement on
#   the current host shows this host is ~2.5-3x slower AND much noisier, so the
#   absolute bounds now sit INSIDE this host's noise band:
#     to_rgb nv21 640x480 : 45.36 / 50.04 / 56.55 / 62.66 / 56.51 ms  (bound 60)
#     to_rgb i420 640x480 : 55.41 / 55.03 / 56.24 / 65.76 / 70.43 / 132.12 ms  (bound 70)
#     rotate d90 640x480  : 5.24 .. 8.69 ms  (bound 10)
#     mirror_x 640x480    : 5.59 .. 10.35 ms (bound 10)
#   `moon bench` auto-tune also degraded to "in 10 x 1 runs" in the worst case,
#   confirming environment load rather than a code regression.
#   Consequence: a FAIL here on this host is HOST NOISE, not a regression; this
#   script is NON-GATING (not one of the five quality gates). Thresholds are left
#   UNCHANGED on purpose -- they must NOT be silently relaxed. Re-calibration
#   requires an explicit decision plus a re-measurement record in CHANGELOG.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$moduleRoot = Split-Path -Parent $PSScriptRoot
$benchArgs = @('-C', $moduleRoot, 'bench', '--target', 'wasm')
$commandText = 'moon ' + ($benchArgs -join ' ')
$dateText = (Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz')

$thresholdsMs = [ordered]@{
  'to_rgb nv21 640x480'       = 60.0
  'to_rgb_fast nv21 640x480'  = 30.0
  'to_rgb i420 640x480'       = 70.0
  'to_rgb_fast i420 640x480'  = 30.0
  'rotate d90 640x480'        = 10.0
  'mirror_x 640x480'          = 10.0
}
$relativePairs = @(
  @('to_rgb_fast nv21 640x480', 'to_rgb nv21 640x480'),
  @('to_rgb_fast i420 640x480', 'to_rgb i420 640x480')
)

$failures = New-Object System.Collections.Generic.List[string]

# --- toolchain version (report field; a failure here is not itself a gate) --
$toolchainText = 'unavailable'
try {
  $toolchainText = ((& moon version 2>&1 | Out-String).Trim())
  if (-not $toolchainText) { $toolchainText = 'unavailable' }
} catch {
  $toolchainText = 'unavailable'
}

# --- run moon bench (non-zero exit or missing tool => fail) -----------------
$benchOutput = ''
$benchExit = 1
try {
  $benchOutput = (& moon -C $moduleRoot bench --target wasm 2>&1 | Out-String)
  $benchExit = $LASTEXITCODE
} catch {
  $failures.Add("moon bench could not be executed: $($_.Exception.Message)")
}
if ($benchExit -ne 0 -and $failures.Count -eq 0) {
  $failures.Add("moon bench exited with code $benchExit")
}

# --- parse benchmark lines: "<name>  <val> <unit> +/- ..." -----------------
$measuredMs = @{}
$linePattern = '^(?<name>.+?)\s+(?<val>[0-9]+(?:\.[0-9]+)?)\s+(?<unit>ns|ms|s|\u00B5s|\u03BCs)\s+\u00b1'
foreach ($line in ($benchOutput -split "`r?`n")) {
  if ($line -match $linePattern) {
    $name = $Matches['name'].Trim()
    $unit = $Matches['unit']
    $value = [double]::Parse($Matches['val'], [Globalization.CultureInfo]::InvariantCulture)
    $divisor = 1.0
    if ($unit -eq 'ns') { $divisor = 1e-6 }
    elseif ($unit -eq 'ms') { $divisor = 1.0 }
    elseif ($unit -eq 's') { $divisor = 1e3 }
    else { $divisor = 1e-3 } # microseconds (U+00B5 or U+03BC)
    $measuredMs[$name] = $value * $divisor
  }
}

# --- absolute thresholds (missing or over => fail) -------------------------
$reportRows = New-Object System.Collections.Generic.List[object]
foreach ($name in $thresholdsMs.Keys) {
  $limit = [double]$thresholdsMs[$name]
  if (-not $measuredMs.ContainsKey($name)) {
    $failures.Add("bench '$name' missing or unparsed (fail-closed)")
    $reportRows.Add([pscustomobject]@{ Name = $name; Measured = $null; Limit = $limit; Ratio = $null; Verdict = 'MISSING' })
    continue
  }
  $ms = $measuredMs[$name]
  $ratio = $ms / $limit
  $verdict = 'PASS'
  if ($ms -gt $limit) {
    $verdict = 'FAIL'
    $failures.Add("bench '$name' took $([math]::Round($ms, 3)) ms > threshold $limit ms")
  }
  $reportRows.Add([pscustomobject]@{ Name = $name; Measured = $ms; Limit = $limit; Ratio = $ratio; Verdict = $verdict })
}

# --- relative gate: fast path must not be slower than the reference --------
$relativeRows = New-Object System.Collections.Generic.List[object]
foreach ($pair in $relativePairs) {
  $fast = $pair[0]; $slow = $pair[1]
  $fastMs = $null; $slowMs = $null
  if ($measuredMs.ContainsKey($fast)) { $fastMs = $measuredMs[$fast] }
  if ($measuredMs.ContainsKey($slow)) { $slowMs = $measuredMs[$slow] }
  if ($null -eq $fastMs -or $null -eq $slowMs) {
    $failures.Add("relative gate: missing '$fast' or '$slow' (fail-closed)")
    $relativeRows.Add([pscustomobject]@{ Fast = $fast; Slow = $slow; Ratio = $null; Verdict = 'MISSING' })
    continue
  }
  $ratio = $fastMs / $slowMs
  $verdict = 'PASS'
  if ($fastMs -gt $slowMs) {
    $verdict = 'FAIL'
    $failures.Add("relative gate violated: '$fast' ($([math]::Round($fastMs, 3)) ms) slower than '$slow' ($([math]::Round($slowMs, 3)) ms)")
  }
  $relativeRows.Add([pscustomobject]@{ Fast = $fast; Slow = $slow; Ratio = $ratio; Verdict = $verdict })
}

# --- structured report -----------------------------------------------------
Write-Host 'bench-gate: yuv benchmark threshold gate (non-gating; not in five-gate count)'
Write-Host "  command  : $commandText"
Write-Host "  date     : $dateText"
Write-Host "  toolchain: $toolchainText"
Write-Host "  module   : $moduleRoot"
Write-Host ''
Write-Host 'bench-gate: per-benchmark report (ms)'
Write-Host ('  {0,-26} {1,10} {2,10} {3,7}  {4}' -f 'name', 'measured', 'threshold', 'ratio', 'verdict')
foreach ($row in $reportRows) {
  $measuredText = if ($null -eq $row.Measured) { '-' } else { [string]([math]::Round($row.Measured, 3)) }
  $ratioText = if ($null -eq $row.Ratio) { '-' } else { [string]([math]::Round($row.Ratio, 3)) }
  Write-Host ('  {0,-26} {1,10} {2,10} {3,7}  {4}' -f $row.Name, $measuredText, $row.Limit, $ratioText, $row.Verdict)
}
Write-Host ''
Write-Host 'bench-gate: relative gate (fast / reference, must be <= 1)'
foreach ($row in $relativeRows) {
  $ratioText = if ($null -eq $row.Ratio) { '-' } else { [string]([math]::Round($row.Ratio, 3)) }
  Write-Host ('  {0,-26} / {1,-26} = {2,7}  {3}' -f $row.Fast, $row.Slow, $ratioText, $row.Verdict)
}
Write-Host ''
if ($failures.Count -gt 0) {
  Write-Host 'bench-gate: FAILED'
  foreach ($f in $failures) { Write-Host "  - $f" }
  exit 1
}
Write-Host "bench-gate: PASSED ($($reportRows.Count) benchmarks within thresholds, $($relativeRows.Count) relative pairs ok)"
exit 0
