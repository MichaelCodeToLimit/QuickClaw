# Everything that touches `openclaw` or `claude` lives here (see docs/openclaw-commands.md).
function Get-Exe {
  param([string]$Name)
  $c = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { return $c.Source } else { return $null }
}
function Test-ClaudeInstalled { return [bool](Get-Exe 'claude') }
function Test-OcInstalled { return [bool](Get-Exe 'openclaw') }

function ConvertTo-ArgString {
  param([string[]]$Arguments)
  return (($Arguments | ForEach-Object {
    if ($_ -eq '' -or $_ -match '[\s"]') {
      $s = $_ -replace '(\\*)"', '$1$1\"'
      $s = $s -replace '(\\+)$', '$1$1'
      '"' + $s + '"'
    } else { $_ }
  }) -join ' ')
}
function Stop-ProcessTree {
  param($Proc)
  try { & taskkill /T /F /PID $Proc.Id 2>&1 | Out-Null } catch { }
  try { if (-not $Proc.HasExited) { $Proc.Kill() } } catch { }
}

# Runs a program with captured output and a timeout. ExitCode 124 on timeout.
function Start-Capture {
  param([string]$Exe, [string[]]$Arguments, [int]$TimeoutSec = 60)
  $o = [IO.Path]::GetTempFileName(); $e = [IO.Path]::GetTempFileName()
  $p = Start-Process -FilePath $Exe -ArgumentList (ConvertTo-ArgString $Arguments) `
    -RedirectStandardOutput $o -RedirectStandardError $e -NoNewWindow -PassThru
  $null = $p.Handle
  return [pscustomobject]@{ Proc = $p; Out = $o; Err = $e; Deadline = (Get-Date).AddSeconds($TimeoutSec) }
}
function Wait-Capture {
  param($H)
  try {
    $p = $H.Proc; $timedOut = $false
    $ms = [int][Math]::Max(0, ($H.Deadline - (Get-Date)).TotalMilliseconds)
    if (-not $p.WaitForExit($ms)) { $timedOut = $true; Stop-ProcessTree $p } else { $p.WaitForExit() }
    $out = ''; $err = ''
    try { $out = [IO.File]::ReadAllText($H.Out) } catch { }
    try { $err = [IO.File]::ReadAllText($H.Err) } catch { }
    $code = 124; if (-not $timedOut) { $code = $p.ExitCode }
    return [pscustomobject]@{ ExitCode = $code; Output = ($out + $err); TimedOut = $timedOut }
  } finally { Remove-Item -LiteralPath $H.Out, $H.Err -ErrorAction SilentlyContinue }
}
function Invoke-Capture {
  param([string]$Exe, [string[]]$Arguments, [int]$TimeoutSec = 60)
  return (Wait-Capture (Start-Capture -Exe $Exe -Arguments $Arguments -TimeoutSec $TimeoutSec))
}

# OpenClaw 2026.11 on Windows can fail to delete its temp folder (EBUSY) AFTER the model has answered. It reports
# ok:false with error.kind "cleanup" but a non-empty "final" reply. The test message itself worked, so count it.
function Test-AnsweredButCleanupFailed {
  param([string]$Output)
  $m = [regex]::Match($Output, '"final":\s*"((?:[^"\\]|\\.)+)"')
  return ($m.Success -and $m.Groups[1].Value.Trim() -ne '' -and $Output -match '"kind":\s*"cleanup"')
}
# Turns a captured run of a model test into @{Ok; TimedOut; Reason}.
function ConvertTo-ModelResult {
  param($R, [int]$TimeoutSec)
  if ($R.TimedOut) { return [pscustomobject]@{ Ok = $false; TimedOut = $true; Reason = ((Get-Text 'timed out after') + " ${TimeoutSec}s") } }
  if ($R.ExitCode -ne 0 -and -not (Test-AnsweredButCleanupFailed $R.Output)) { return [pscustomobject]@{ Ok = $false; TimedOut = $false; Reason = (Get-FailReason $R.Output) } }
  if ($R.Output.Trim() -eq '') { return [pscustomobject]@{ Ok = $false; TimedOut = $false; Reason = (Get-Text 'no reply') } }
  return [pscustomobject]@{ Ok = $true; TimedOut = $false; Reason = '' }
}
function Get-OcModelArgs {
  param([string]$Model, [int]$TimeoutSec)
  return @('agent', 'exec', 'Reply with the single word OK.', '--model', $Model, '--json',
    '--isolated', '--no-auth-env-only', '--cwd', [IO.Path]::GetTempPath().TrimEnd('\'), '--timeout', ([Math]::Max($TimeoutSec - 5, 5)).ToString())
}
function Get-ClaudeQuickArgs {
  param([string]$Model)
  return @('-p', 'Reply with the single word OK.', '--model', ($Model -replace '^claude-cli/', ''), '--output-format', 'text', '--max-turns', '1')
}

# Runs openclaw attached to the console (so its own prompts work). True on exit code 0.
function Invoke-Oc {
  param([string[]]$Arguments)
  $exe = Get-Exe 'openclaw'
  $p = Start-Process -FilePath $exe -ArgumentList (ConvertTo-ArgString $Arguments) -NoNewWindow -Wait -PassThru
  return ($p.ExitCode -eq 0)
}

# subscription | api | none
function Get-ClaudeLoginKind {
  $r = Invoke-Capture -Exe (Get-Exe 'claude') -Arguments @('auth', 'status', '--text') -TimeoutSec 30
  if ($r.Output -match '(?i)not logged in') { return 'none' }
  if ($env:ANTHROPIC_API_KEY -or $r.Output -match '(?i)api key') { return 'api' }
  return 'subscription'
}

# Short, human reason for a failed `openclaw agent exec` run (it prints JSON with error.message).
function Get-FailReason {
  param([string]$Output)
  # Known causes get a plain-words hint instead of OpenClaw's raw message.
  if ($Output -match '(?i)memory is too low') { return (Get-Text 'Host memory is too low for another CLI live session. Close some programs to free memory, then try again.') }
  if ($Output -match '(?i)EBUSY|resource busy or locked') { return (Get-Text 'OpenClaw hit a locked temporary file (EBUSY) while cleaning up. Try again; antivirus scanning of the temp folder can cause this.') }
  $m = [regex]::Match($Output, '"message":\s*"((?:[^"\\]|\\.)*)"')
  if ($m.Success) { $r = $m.Groups[1].Value -replace '\\"', '"' -replace '\\\\', '\'; if ($r.Length -gt 200) { $r = $r.Substring(0, 200) }; return $r }
  $line = ($Output -split "`r?`n" | Where-Object { $_.Trim() -ne '' -and $_ -notmatch '^\s*[\{\[]' } | Select-Object -First 1)
  if ($line) { return $line.Trim() }
  return (Get-Text 'failed')
}

# Sends a real test message through OpenClaw's Claude CLI route (your Claude Code login).
# Isolated, so no existing agent or workspace is touched. Returns @{Ok; Reason; TimedOut}
function Test-OcModel {
  param([string]$Model, [int]$TimeoutSec = 60)
  $r = Invoke-Capture -Exe (Get-Exe 'openclaw') -TimeoutSec $TimeoutSec -Arguments (Get-OcModelArgs $Model $TimeoutSec)
  return (ConvertTo-ModelResult $r $TimeoutSec)
}
# Fast screen (a few seconds): asks Claude Code directly. Only a screen: the real test still goes through OpenClaw.
function Test-ClaudeModelQuick {
  param([string]$Model, [int]$TimeoutSec = 45)
  $r = Invoke-Capture -Exe (Get-Exe 'claude') -TimeoutSec $TimeoutSec -Arguments (Get-ClaudeQuickArgs $Model)
  return (ConvertTo-ModelResult $r $TimeoutSec)
}
function Get-OcConfigPath {
  $r = Invoke-Capture -Exe (Get-Exe 'openclaw') -Arguments @('config', 'file') -TimeoutSec 60
  $line = ($r.Output -split "`r?`n" | Where-Object { $_.Trim() -ne '' } | Select-Object -Last 1)
  if ($line) { return $line.Trim() } else { return '' }
}

# `openclaw agents list` takes about 10 s, so start it early (while the user answers questions) and use it once.
$script:WarmAgents = $null
function Start-WarmAgents { $script:WarmAgents = Start-Capture -Exe (Get-Exe 'openclaw') -Arguments @('agents', 'list') -TimeoutSec 60 }
function Test-OcAgentExists {
  param([string]$Name)
  $warm = $script:WarmAgents; $script:WarmAgents = $null
  if ($warm) { $r = Wait-Capture $warm } else { $r = Invoke-Capture -Exe (Get-Exe 'openclaw') -Arguments @('agents', 'list') -TimeoutSec 60 }
  return [bool]($r.Output -split "`r?`n" | Where-Object { $_ -match "(^|\W)$([regex]::Escape($Name))(\W|$)" })
}

# Save-OcAgent -Name -Model -Channels @('terminal') [-Workspace]
function Save-OcAgent {
  param([string]$Name, [string]$Model, [string[]]$Channels = @('terminal'), [string]$Workspace = '', [hashtable]$Creds = @{}, [hashtable]$Accounts = @{})
  if (-not $Workspace) { $Workspace = $env:CLAW_WORKSPACE }
  if (-not $Workspace) { $Workspace = Join-Path (Join-Path (Get-UserHome) '.openclaw') "workspace-$Name" }
  $cfg = Get-OcConfigPath
  $onboarded = $false
  if (-not $cfg -or -not (Test-Path -LiteralPath $cfg)) {
    if (-not (Invoke-Oc @('onboard', '--non-interactive', '--accept-risk', '--auth-choice', 'anthropic-cli',
          '--agent-name', $Name, '--workspace', $Workspace, '--skip-channels', '--skip-daemon', '--skip-skills', '--skip-health'))) { return $false }
    $onboarded = $true
  }
  # First-time onboarding (OpenClaw 2026.11) already creates the agent we named, so only set its model and chat apps.
  if ($onboarded -and (Test-OcAgentExists $Name)) {
    if (-not (Set-OcAgentModel $Name $Model)) { return $false }
    foreach ($c in $Channels) { if ($c -ne 'terminal') { if (-not (Add-OcChannel $Name $c $Creds[$c] $Accounts[$c])) { return $false } } }
    return $true
  }
  $args1 = @('agents', 'add', $Name, '--non-interactive', '--workspace', $Workspace, '--model', $Model)
  foreach ($c in $Channels) { if ($c -ne 'terminal') { $bindSpec = $c; if ($Accounts[$c]) { $bindSpec = "${c}:$($Accounts[$c])" }; $args1 += @('--bind', $bindSpec) } }
  if (-not (Invoke-Oc $args1)) { return $false }
  foreach ($c in $Channels) { if ($c -ne 'terminal') { if (-not (Set-OcChannel $Name $c $Creds[$c] $Accounts[$c])) { return $false } } }
  return $true
}
function Set-OcFallback { param([string]$Model) return (Invoke-Oc @('models', 'fallbacks', 'add', $Model)) }
function Install-OcGateway { return (Invoke-Oc @('gateway', 'install')) }
function Set-OcAgentModel { param([string]$Agent, [string]$Model) return (Invoke-Oc @('config', 'set', "agents.entries.$Agent.model", $Model)) }
function Add-OcChannel {
  param([string]$Agent, [string]$Channel, $Creds = $null, [string]$Account = '')
  $bindSpec = $Channel; if ($Account) { $bindSpec = "${Channel}:$Account" }
  if (-not (Invoke-Oc @('agents', 'bind', '--agent', $Agent, '--bind', $bindSpec))) { return $false }
  return (Set-OcChannel $Agent $Channel $Creds $Account)
}
function Write-OcPersonality {
  param([string]$Workspace, [string]$Text)
  New-Item -ItemType Directory -Force $Workspace | Out-Null
  [IO.File]::AppendAllText((Join-Path $Workspace 'SOUL.md'), "`n$Text`n", $script:Utf8)
  return $true
}

function Backup-OcConfig {
  $cfg = Get-OcConfigPath
  $root = $env:CLAW_BACKUP_ROOT; if (-not $root) { $root = Join-Path (Join-Path (Get-UserHome) '.quickclaw') 'backups' }
  $dir = Join-Path $root ((Get-Date -Format 'yyyyMMdd-HHmmss') + "-$PID")
  New-Item -ItemType Directory -Force $dir | Out-Null
  [IO.File]::WriteAllText((Join-Path $dir 'path.txt'), "$cfg`n", $script:Utf8)
  if ($cfg -and (Test-Path -LiteralPath $cfg)) { Copy-Item -LiteralPath $cfg -Destination (Join-Path $dir 'openclaw.json') -Force }
  else { New-Item -ItemType File -Force (Join-Path $dir 'none') | Out-Null }
  return $dir
}
function Restore-OcConfig {
  param([string]$Dir)
  $cfg = ([IO.File]::ReadAllLines((Join-Path $Dir 'path.txt')) | Select-Object -First 1)
  if (-not $cfg) { return }
  if (Test-Path -LiteralPath (Join-Path $Dir 'none')) { Remove-Item -LiteralPath $cfg -Force -ErrorAction SilentlyContinue }
  else {
    New-Item -ItemType Directory -Force (Split-Path -Parent $cfg) | Out-Null
    Copy-Item -LiteralPath (Join-Path $Dir 'openclaw.json') -Destination $cfg -Force
  }
}
# ---- Gateway and chat window
function Get-OcDefaultWorkspace {
  param([string]$Name)
  if ($env:CLAW_WORKSPACE) { return $env:CLAW_WORKSPACE }
  return (Join-Path (Join-Path (Get-UserHome) '.openclaw') "workspace-$Name")
}
function Get-GatewayPort { if ($env:CLAW_GATEWAY_PORT) { return [int]$env:CLAW_GATEWAY_PORT } else { return 18789 } }
# Is something listening on the local Gateway port? (a quick TCP check, no OpenClaw start-up cost)
function Test-OcGatewayUp {
  param([int]$TimeoutMs = 1500)
  $c = New-Object System.Net.Sockets.TcpClient
  try {
    $iar = $c.BeginConnect('127.0.0.1', (Get-GatewayPort), $null, $null)
    if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs)) { return $false }
    try { $c.EndConnect($iar) } catch { return $false }
    return $c.Connected
  } catch { return $false } finally { $c.Close() }
}
# Starts the installed Gateway service, then waits until it accepts connections.
function Wait-OcGateway {
  param([int]$Sec)
  for ($i = 0; $i -lt $Sec; $i++) { if (Test-OcGatewayUp) { return $true }; Start-Sleep -Seconds 1 }
  return $false
}
# Starting takes about 45 s on a normal PC. First try the installed service (`gateway start`). A stale or missing
# service (common after a reinstall) never comes up, so after a short wait run the Gateway itself, hidden.
function Start-OcGateway {
  param([int]$WaitSec = $(if ($env:CLAW_GATEWAY_WAIT) { [int]$env:CLAW_GATEWAY_WAIT } else { 90 }))
  $null = Invoke-Capture -Exe (Get-Exe 'openclaw') -Arguments @('gateway', 'start') -TimeoutSec 60
  if (Wait-OcGateway ([Math]::Min(25, [int][Math]::Ceiling($WaitSec / 3)))) { return $true }
  try { Start-Process -FilePath (Get-Exe 'openclaw') -ArgumentList 'gateway run' -WindowStyle Hidden | Out-Null } catch { return $false }
  return (Wait-OcGateway $WaitSec)
}

# OpenClaw adds a "Proactive check (NAME)" automation that wakes the agent every 30 minutes. On a PC with little free
# memory every run fails, floods the chat with errors and uses plan usage. QuickClaw removes it (needs the Gateway).
# Returns the number of automations removed.
function Remove-OcProactiveChecks {
  param([string]$Name)
  $r = Invoke-Capture -Exe (Get-Exe 'openclaw') -Arguments @('automations', 'list', '--all', '--json') -TimeoutSec 60
  $i = $r.Output.IndexOf('{')
  if ($i -lt 0) { return 0 }
  try { $jobs = @(($r.Output.Substring($i) | ConvertFrom-Json).jobs) } catch { return 0 }
  $n = 0
  foreach ($j in $jobs) {
    if ($j -and $j.name -ceq "Proactive check ($Name)" -and "$($j.id)" -match '^[0-9a-fA-F-]{8,}$') {
      $d = Invoke-Capture -Exe (Get-Exe 'openclaw') -Arguments @('automations', 'rm', "$($j.id)") -TimeoutSec 60
      if ($d.ExitCode -eq 0) { $n++ }
    }
  }
  return $n
}

# How to open `openclaw tui` for an agent in a new terminal window or tab. Pure, so it can be tested.
# OpenClaw's TUI picks the agent automatically when started inside that agent's workspace folder.
# Returns @{Cmd; Args; Shell} or $null when it cannot be done safely or no terminal was found.
function Get-ChatLaunch {
  param([string]$Platform, [string]$Name, [string]$Ws, [string[]]$Has = @())
  if ($Name -notmatch '^[A-Za-z0-9_-]+$') { return $null }
  if ($Platform -eq 'win32') { if ($Ws -match '["%&|<>^`\r\n]') { return $null } } else { if ($Ws -match "[`"'\\$``\r\n]") { return $null } }
  if ($Platform -eq 'win32') {
    if ($Has -contains 'wt') { return [pscustomobject]@{ Cmd = 'wt'; Args = @('-w', '0', 'new-tab', '--title', $Name, '-d', $Ws, 'cmd', '/k', 'openclaw', 'tui'); Shell = $false } }
    return [pscustomobject]@{ Cmd = "start `"QuickClaw $Name`" /D `"$Ws`" cmd /k openclaw tui"; Args = @(); Shell = $true }
  }
  $line = "cd `"$Ws`" && openclaw tui"
  if ($Platform -eq 'darwin') {
    return [pscustomobject]@{ Cmd = 'osascript'; Args = @('-e', 'tell application "Terminal"', '-e', 'activate', '-e', "do script `"$line`"", '-e', 'end tell'); Shell = $false }
  }
  $script = "$line; exec `"`$SHELL`""
  foreach ($t in @(@('gnome-terminal', '--'), @('konsole', '-e'), @('x-terminal-emulator', '-e'), @('xterm', '-e'))) {
    if ($Has -contains $t[0]) { return [pscustomobject]@{ Cmd = $t[0]; Args = @($t[1], 'bash', '-lc', $script); Shell = $false } }
  }
  return $null
}
function Get-Platform {
  if ($PSVersionTable.PSEdition -eq 'Core') { if ($IsMacOS) { return 'darwin' }; if ($IsLinux) { return 'linux' } }
  return 'win32'
}
# Opens the chat window. CLAW_OPEN_LOG (tests) records the command instead of opening anything.
function Open-OcChat {
  param([string]$Name, [string]$Ws)
  $have = @(); foreach ($n in 'wt', 'gnome-terminal', 'konsole', 'x-terminal-emulator', 'xterm') { if (Get-Exe $n) { $have += $n } }
  $l = Get-ChatLaunch -Platform (Get-Platform) -Name $Name -Ws $Ws -Has $have
  if (-not $l) { return $false }
  if ($env:CLAW_OPEN_LOG) { Add-Content -LiteralPath $env:CLAW_OPEN_LOG -Value ($l | ConvertTo-Json -Compress); return $true }
  try {
    if ($l.Shell) { Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', $l.Cmd) -WindowStyle Hidden | Out-Null }
    else { Start-Process -FilePath (Get-Exe $l.Cmd) -ArgumentList (ConvertTo-ArgString $l.Args) | Out-Null }
    return $true
  } catch { return $false }
}

# ---- Stopping the Gateway. OpenClaw can only add or delete an agent while the Gateway is stopped.
function Test-WindowsOs { return ($env:OS -eq 'Windows_NT') }
# The process listening on the Gateway port (0 when none). Windows: netstat; elsewhere: lsof.
function Get-OcListenerPid {
  param([int]$Port)
  if (Test-WindowsOs) {
    $r = Invoke-Capture -Exe 'netstat' -Arguments @('-ano', '-p', 'tcp') -TimeoutSec 20
    foreach ($l in ($r.Output -split "`r?`n")) {
      if ($l -match '^\s*TCP\s+\S+:(\d+)\s+\S+\s+LISTENING\s+(\d+)') { if ([int]$Matches[1] -eq $Port) { return [int]$Matches[2] } }
    }
    return 0
  }
  $r = Invoke-Capture -Exe 'lsof' -Arguments @('-ti', "tcp:$Port", '-sTCP:LISTEN') -TimeoutSec 20
  foreach ($t in ($r.Output -split '\s+')) { if ($t -match '^\d+$') { return [int]$t } }
  return 0
}
function Get-OcCommandLine {
  param([int]$ProcId)
  if (Test-WindowsOs) {
    try { return [string](Get-CimInstance Win32_Process -Filter "ProcessId=$ProcId").CommandLine } catch { return '' }
  }
  return (Invoke-Capture -Exe 'ps' -Arguments @('-p', "$ProcId", '-o', 'command=') -TimeoutSec 20).Output
}
function Wait-OcGatewayDown {
  param([int]$Sec)
  for ($i = 0; $i -lt $Sec; $i++) { if (-not (Test-OcGatewayUp)) { return $true }; Start-Sleep -Seconds 1 }
  return $false
}
# Stops the Gateway: first the installed service, then (if something still listens) the `openclaw gateway run`
# process, but only after checking its command line, so no unrelated program is ever stopped. Returns $true when it is down.
function Stop-OcGateway {
  $null = Invoke-Capture -Exe (Get-Exe 'openclaw') -Arguments @('gateway', 'stop', '--force') -TimeoutSec 60
  if (Wait-OcGatewayDown 6) { return $true }
  $gwPid = Get-OcListenerPid (Get-GatewayPort)
  if ($gwPid -and $gwPid -ne $PID) {
    $cmd = Get-OcCommandLine $gwPid
    if (($cmd -match '(?i)openclaw') -and ($cmd -match '(?i)gateway')) {
      if (Test-WindowsOs) { & taskkill /T /F /PID $gwPid 2>&1 | Out-Null } else { Stop-Process -Id $gwPid -ErrorAction SilentlyContinue }
    }
  }
  return (Wait-OcGatewayDown 10)
}

# ---- Chat apps and agents
# Links a chat app that needs a code scan or sign-in (WhatsApp shows a QR code in this window). Needs the Gateway.
function Invoke-OcChannelLogin { param([string]$Agent, [string]$Channel, [string]$Account = '') $a = @('channels', 'login', '--channel', $Channel, '--agent', $Agent); if ($Account) { $a += @('--account', $Account) }; return (Invoke-Oc $a) }
# Names of all OpenClaw agents (from `openclaw agents list`).
function Get-OcAgentNames {
  $r = Invoke-Capture -Exe (Get-Exe 'openclaw') -Arguments @('agents', 'list') -TimeoutSec 60
  $names = @()
  foreach ($l in ($r.Output -split "`r?`n")) { if ($l -match '^-\s+([A-Za-z0-9_-]+)') { $names += $Matches[1] } }
  return $names
}
function Remove-OcAgent { param([string]$Name) return (Invoke-Oc @('agents', 'delete', $Name, '--force')) }

# ---- Chat apps, set up with QuickClaw's own questions instead of OpenClaw's guided screens.
# $Creds = @{ Args = @(...) } for apps QuickClaw asks about itself (Telegram, Discord, Slack, Signal, WhatsApp);
# $null for any other app, which is left to OpenClaw's own guided setup.
# Most chat apps are separate OpenClaw plugins. Installs the one for $Channel if it is not installed yet.
function Confirm-OcChannelPlugin {
  param([string]$Channel)
  $r = Invoke-Capture -Exe (Get-Exe 'openclaw') -Arguments @('channels', 'list', '--all') -TimeoutSec 90
  $line = ($r.Output -split "`r?`n") | Where-Object { $_.Trim() -match "^-\s+$([regex]::Escape($Channel)):" } | Select-Object -First 1
  if ((-not $line) -or ($line -notmatch '(?i)not installed')) { return $true }
  # OpenClaw offers two places to download from. Try npm first, then ClawHub, without asking.
  foreach ($src in @(@('npm', "npm:@openclaw/$Channel"), @('ClawHub', "clawhub:@openclaw/$Channel"))) {
    Write-Say "Installing the $Channel add-on for OpenClaw from $($src[0])..."
    if (Invoke-Oc @('plugins', 'install', $src[1], '--accept-capabilities')) { return $true }
    Write-Say "Could not get it from $($src[0])."
  }
  Write-Say "The $Channel add-on could not be installed from npm or ClawHub. Check your internet connection and try again."
  return $false
}
function Set-OcChannel {
  param([string]$Agent, [string]$Channel, $Creds = $null, [string]$Account = '')
  $acct = @(); if ($Account) { $acct = @('--account', $Account) }
  if (-not $Creds) { return (Invoke-Oc (@('channels', 'add', '--channel', $Channel) + $acct)) }
  if (-not (Confirm-OcChannelPlugin $Channel)) { return $false }
  return (Invoke-Oc (@('channels', 'add', '--channel', $Channel, '--agent', $Agent) + $acct + @($Creds.Args)))
}

# Clears OpenClaw's settings, saved sign-ins and sessions (keeps OpenClaw installed). The only way to remove its last agent.
function Reset-OpenClaw { return (Invoke-Oc @('reset', '--non-interactive', '--scope', 'config+creds+sessions', '--yes')) }

# One account of a chat app can talk to only one agent. Which agent already owns the default account? Returns the agent id or ''.
function Get-OcChannelOwner {
  param([string]$Channel)
  $r = Invoke-Capture -Exe (Get-Exe 'openclaw') -Arguments @('agents', 'bindings', '--json') -TimeoutSec 60
  $i = $r.Output.IndexOf('[')
  if ($i -lt 0) { return '' }
  try { $list = @($r.Output.Substring($i) | ConvertFrom-Json) } catch { return '' }
  foreach ($b in $list) { if ($b -and $b.match -and ($b.match.channel -eq $Channel) -and (-not $b.match.accountId)) { return [string]$b.agentId } }
  return ''
}
