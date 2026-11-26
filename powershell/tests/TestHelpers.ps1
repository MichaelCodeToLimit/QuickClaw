$script:Root = (Resolve-Path "$PSScriptRoot\..").Path
$script:Fakes = (Resolve-Path "$PSScriptRoot\..\..\fakes").Path
$script:OrigPath = $env:PATH
$script:OrigUserProfile = $env:USERPROFILE
$script:OrigHome = $env:HOME

function New-TestEnv {
  param([string]$Tmp)
  $env:CLAW_TEST = '1'
  $h = Join-Path $Tmp 'h h'
  New-Item -ItemType Directory -Force (Join-Path $h '.openclaw') | Out-Null
  $env:USERPROFILE = $h; $env:HOME = $h
  $env:CLAW_HOME = Join-Path $Tmp 'c h'
  $env:CLAW_BACKUP_ROOT = (Join-Path $Tmp 'backups')
  $env:STUB_LOG = ((Join-Path $Tmp 'stub.log') -replace '\\','/')
  Set-Content -Path (Join-Path $Tmp 'stub.log') -Value '' -NoNewline
  $env:PATH = "$script:Fakes;$script:OrigPath"
  $env:CLAW_TEST_TIMEOUT = '6'
  # Never look at (or stop) a real Gateway on this machine: use an unused port unless a test picks its own.
  $env:CLAW_GATEWAY_PORT = [string](Get-Random -Minimum 30000 -Maximum 50000)
  $env:STUB_WORKING = 'claude-sonnet-5-5 claude-haiku-5-5'
  foreach ($v in 'STUB_LOGIN','STUB_HANG','STUB_FAIL_ADD','STUB_SLOW_ADD','CLAW_WORKSPACE') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
  return $h
}

function Invoke-Wizard {
  param([string]$ScriptName, [string]$Answers, [string[]]$ExtraArgs = @(), [switch]$NoTestMode)
  $shell = if ($env:CLAW_TEST_SHELL) { $env:CLAW_TEST_SHELL } else { 'pwsh' }
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $shell
  $argList = @('-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$script:Root\$ScriptName`"") + $ExtraArgs
  $psi.Arguments = $argList -join ' '
  $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $psi.UseShellExecute = $false
  if ($NoTestMode) { $psi.EnvironmentVariables.Remove('CLAW_TEST') }
  $p = [System.Diagnostics.Process]::Start($psi)
  $outTask = $p.StandardOutput.ReadToEndAsync(); $errTask = $p.StandardError.ReadToEndAsync()
  $p.StandardInput.Write($Answers); $p.StandardInput.Close()
  if (-not $p.WaitForExit(180000)) { $p.Kill(); return [pscustomobject]@{ Code = -1; Out = 'TIMEOUT' } }
  $p.WaitForExit()
  return [pscustomobject]@{ Code = $p.ExitCode; Out = ($outTask.Result + $errTask.Result) }
}

function Get-StubLog { param([string]$Tmp) return (Get-Content -Raw (Join-Path $Tmp 'stub.log')) }
function Restore-TestEnv {
  $env:PATH = $script:OrigPath; $env:USERPROFILE = $script:OrigUserProfile; $env:HOME = $script:OrigHome
  foreach ($v in 'CLAW_TEST','CLAW_HOME','CLAW_BACKUP_ROOT','STUB_LOG','CLAW_TEST_TIMEOUT','STUB_WORKING','CLAW_CONF','STUB_LOGIN','STUB_HANG') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
}

# A separate process that listens on the Gateway port and has "openclaw gateway run" in its command line,
# so QuickClaw's stop step can recognise and stop it exactly like the real Gateway. Returns the process.
function Start-FakeGateway {
  param([int]$Port, [string]$Dir)
  $js = Join-Path $Dir 'fake-gw.js'
  Set-Content -LiteralPath $js -Value "require('net').createServer().listen($Port,'127.0.0.1');setTimeout(()=>process.exit(),90000)"
  $p = Start-Process -FilePath 'node' -ArgumentList "`"$js`" openclaw gateway run" -WindowStyle Hidden -PassThru
  for ($i = 0; $i -lt 50; $i++) {
    try { $c = New-Object System.Net.Sockets.TcpClient; $c.Connect('127.0.0.1', $Port); $c.Close(); break } catch { Start-Sleep -Milliseconds 100 }
  }
  return $p
}
