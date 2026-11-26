$script:ModelOrder = @(
  'claude-cli/claude-fable-5-2',
  'claude-cli/claude-opus-5-5',
  'claude-cli/claude-sonnet-5-5',
  'claude-cli/claude-haiku-5-5'
)
function Get-ModelTimeout { if ($env:CLAW_TEST_TIMEOUT) { return [int]$env:CLAW_TEST_TIMEOUT } else { return 120 } }

# Runs Test-ClaudeModelQuick ('quick') or Test-OcModel ('real') for several models at once in background jobs.
# Returns one result per model, in the same order as $Models.
function Invoke-ModelChecks {
  param([string]$Kind, [string[]]$Models, [int]$TimeoutSec, [switch]$NoRetry)
  if ($Kind -eq 'quick') { $exe = Get-Exe 'claude' } else { $exe = Get-Exe 'openclaw' }
  $handles = @()
  foreach ($m in $Models) {
    if ($Kind -eq 'quick') { $a = Get-ClaudeQuickArgs $m } else { $a = Get-OcModelArgs $m $TimeoutSec }
    $handles += (Start-Capture -Exe $exe -Arguments $a -TimeoutSec $TimeoutSec)
  }
  $res = @()
  foreach ($h in $handles) { $res += (ConvertTo-ModelResult (Wait-Capture $h) $TimeoutSec) }
  if (-not $NoRetry) { $res = @(Invoke-LowMemoryRetry -Kind $Kind -Models $Models -Results $res -TimeoutSec $TimeoutSec) }
  return $res
}
# Running every model at once needs several Claude sessions open together, which a PC with little free memory refuses.
# Models that failed only for that reason are retried one at a time, after a short pause.
function Invoke-LowMemoryRetry {
  param([string]$Kind, [string[]]$Models, $Results, [int]$TimeoutSec)
  $res = @($Results)
  $wait = 4; if ($null -ne $env:CLAW_MEM_RETRY_WAIT -and $env:CLAW_MEM_RETRY_WAIT -ne '') { $wait = [int]$env:CLAW_MEM_RETRY_WAIT }
  for ($round = 0; $round -lt 2; $round++) {
    $idx = @(); for ($i = 0; $i -lt $res.Count; $i++) { if ((-not $res[$i].Ok) -and ($res[$i].Reason -match '(?i)memory is too low')) { $idx += $i } }
    if ($idx.Count -eq 0) { break }
    Start-Sleep -Seconds $wait
    foreach ($i in $idx) { $res[$i] = @(Invoke-ModelChecks -Kind $Kind -Models @($Models[$i]) -TimeoutSec $TimeoutSec -NoRetry)[0] }
  }
  return $res
}
function New-ModelRow {
  param([string]$Model, $R)
  $status = 'fail'; if ($R.Ok) { $status = 'ok' }
  return [pscustomobject]@{ Model = $Model; Status = $status; Reason = $R.Reason }
}
function Get-ScreenTimeout { return [Math]::Min(60, (Get-ModelTimeout)) }

# Stage 1 asks Claude Code directly for every model at once (seconds), so models that cannot work are dropped fast.
# Stage 2 sends the real test message through OpenClaw, the exact route the agent will use (in parallel here).
# Returns objects {Model; Status ('ok'|'fail'); Reason} in model order.
function Test-AllModels {
  $screen = @(Invoke-ModelChecks -Kind 'quick' -Models $script:ModelOrder -TimeoutSec (Get-ScreenTimeout))
  $pass = @(); for ($i = 0; $i -lt $script:ModelOrder.Count; $i++) { if ($screen[$i].Ok) { $pass += $script:ModelOrder[$i] } }
  $real = @(); if ($pass.Count -gt 0) { $real = @(Invoke-ModelChecks -Kind 'real' -Models $pass -TimeoutSec (Get-ModelTimeout)) }
  $rows = @(); $k = 0
  for ($i = 0; $i -lt $script:ModelOrder.Count; $i++) {
    if ($screen[$i].Ok) { $rows += (New-ModelRow $script:ModelOrder[$i] $real[$k]); $k++ } else { $rows += (New-ModelRow $script:ModelOrder[$i] $screen[$i]) }
  }
  return $rows
}

# Returns the best working model, or $null. Real tests run best first, only for models that passed the screen.
# Per-model results go to $script:LastModelResults.
function Get-FirstOkModel {
  $script:LastModelResults = @()
  $screen = @(Invoke-ModelChecks -Kind 'quick' -Models $script:ModelOrder -TimeoutSec (Get-ScreenTimeout))
  for ($i = 0; $i -lt $script:ModelOrder.Count; $i++) {
    $m = $script:ModelOrder[$i]
    if (-not $screen[$i].Ok) { $script:LastModelResults += (New-ModelRow $m $screen[$i]); continue }
    $r = Test-OcModel -Model $m -TimeoutSec (Get-ModelTimeout)
    $script:LastModelResults += (New-ModelRow $m $r)
    if ($r.Ok) { return $m }
  }
  return $null
}

# Starts the model tests in a background PowerShell so they run while the user answers questions.
# Mode: 'first' (Simple: best working model) or 'all' (Advanced: every model).
function Start-ModelWorker {
  param([string]$Mode)
  try {
    $exe = (Get-Process -Id $PID).Path
    $out = [IO.Path]::GetTempFileName(); Remove-Item -LiteralPath $out -Force
    $wargs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'ModelWorker.ps1'), '-Mode', $Mode, '-OutFile', $out)
    $p = Start-Process -FilePath $exe -ArgumentList (ConvertTo-ArgString $wargs) -WindowStyle Hidden -PassThru
    $null = $p.Handle
    return [pscustomobject]@{ Proc = $p; OutFile = $out; Mode = $Mode }
  } catch { return [pscustomobject]@{ Proc = $null; OutFile = $null; Mode = $Mode } }
}
# Waits for the worker. Falls back to running the tests here if the worker failed.
# Returns @{ Model; Rows }.
function Wait-ModelWorker {
  param($W)
  $got = $null
  if ($W.Proc) {
    $null = $W.Proc.WaitForExit()
    if ($W.OutFile -and (Test-Path -LiteralPath $W.OutFile)) {
      try { $got = [IO.File]::ReadAllText($W.OutFile) | ConvertFrom-Json } catch { $got = $null }
      Remove-Item -LiteralPath $W.OutFile -Force -ErrorAction SilentlyContinue
    }
  }
  if ($got) { return [pscustomobject]@{ Model = $got.Model; Rows = @($got.Rows) } }
  if ($W.Mode -eq 'first') { $m = Get-FirstOkModel; return [pscustomobject]@{ Model = $m; Rows = @($script:LastModelResults) } }
  return [pscustomobject]@{ Model = $null; Rows = @(Test-AllModels) }
}
function Test-ModelWorkerDone { param($W) return ((-not $W.Proc) -or $W.Proc.HasExited) }

function Show-ModelResults {
  param($Rows)
  foreach ($r in $Rows) {
    if ($r.Status -eq 'ok') { Write-Host ("  OK    " + $r.Model) } else { Write-Host ("  FAIL  " + $r.Model + ' - ' + $r.Reason) }
  }
}
