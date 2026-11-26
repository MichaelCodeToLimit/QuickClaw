# Simple mode.
$script:ClawChannels = @('telegram', 'discord', 'slack', 'whatsapp', 'signal')
$script:ClawAdvChannels = @('telegram', 'discord', 'slack', 'whatsapp', 'signal', 'imessage', 'matrix', 'msteams', 'googlechat', 'line', 'irc', 'mattermost')

# Returns an unused, safe agent name, or $null after 3 tries.
function Read-AgentName {
  for ($tries = 0; $tries -lt 3; $tries++) {
    $name = Read-Text (Get-Text 'Name your agent') 'claw'
    if ($name -notmatch '^[A-Za-z0-9_-]+$') { Write-Say 'Use only letters, numbers, - and _.' }
    elseif (Test-OcAgentExists $name) { Write-Say 'An agent with that name already exists. Choose another name.' }
    else { return $name }
  }
  return $null
}

function Read-Channel {
  $c = Read-Menu (Get-Text 'Where will you talk to your agent?') @((Get-Text 'Terminal only'), (Get-Text 'Add a chat app'))
  if ($c -eq 1) { return 'terminal' }
  $c = Read-Menu (Get-Text 'Which chat app?') @('Telegram', 'Discord', 'Slack', 'WhatsApp', 'Signal')
  Write-GuideChannel $script:ClawChannels[$c - 1]
  return $script:ClawChannels[$c - 1]
}

# OpenClaw can only add or delete an agent while the Gateway is stopped. If it is running, ask, stop it for the
# moment, and remember to start it again. Returns @{ Ok; Stopped }.
function Stop-GatewayForChange {
  if (-not (Test-OcGatewayUp)) { return [pscustomobject]@{ Ok = $true; Stopped = $false } }
  Write-Say 'The OpenClaw Gateway is running. OpenClaw can only change agents while it is stopped, so QuickClaw will stop it now and start it again afterwards. Your chat apps pause for about a minute.'
  if (-not (Read-YesNo (Get-Text 'Stop the Gateway now?') 'y')) {
    Write-Say 'Nothing was changed. Stop the Gateway yourself (close its window, or run: openclaw gateway stop), then run QuickClaw again.'
    return [pscustomobject]@{ Ok = $false; Stopped = $false }
  }
  Write-Say 'Stopping the Gateway...'
  if (-not (Stop-OcGateway)) {
    Write-Say 'The Gateway did not stop, so nothing was changed. Stop it yourself (run: openclaw gateway stop, or end the "openclaw gateway run" program in Task Manager), then run QuickClaw again.'
    return [pscustomobject]@{ Ok = $false; Stopped = $false }
  }
  return [pscustomobject]@{ Ok = $true; Stopped = $true }
}
function Restart-GatewayIfStopped {
  param([bool]$Stopped)
  if (-not $Stopped) { return }
  Write-Say 'Starting the Gateway again. This can take up to a minute...'
  if (Start-OcGateway) { Write-Say 'The Gateway is running again.' } else { Write-Say 'The Gateway did not start. Start it with: openclaw gateway run' }
}

function Get-AgentConfPath { param([string]$Name)
  $root = $env:CLAW_HOME; if (-not $root) { $root = Join-Path (Get-UserHome) '.quickclaw' }
  return (Join-Path (Join-Path $root 'agents') "$Name.conf")
}

function Write-ManualChat {
  param([string]$Name, [string]$Ws)
  Write-Say 'To talk to it, start the OpenClaw Gateway (openclaw gateway run), then:'
  Write-Host "  openclaw agent --agent $Name --message `"Hello`""
  Write-Host ("  " + (Get-Text 'or, for a chat window, run this from the agent folder') + " ($Ws): openclaw tui")
}

# After the agent is created: make sure the Gateway is running, then open a chat window for it.
# Only in an interactive terminal (or CLAW_AUTO_CHAT=1 for tests).
function Invoke-AfterCreate {
  param([string]$Name, [string]$Ws, [string[]]$Channels = @(), [hashtable]$Accounts = @{})
  Write-Host ''
  if ((Test-PlainMode) -and ($env:CLAW_AUTO_CHAT -ne '1')) {
    Write-Say 'Done! To talk to it, start the OpenClaw Gateway (openclaw gateway run), then:'
    Write-Host "  openclaw agent --agent $Name --message `"Hello`""
    return
  }
  Write-Say 'Done! Your agent is ready.'
  if (-not (Test-OcGatewayUp)) {
    Write-Say 'The OpenClaw Gateway is not running, and it is needed to chat. Starting it also brings your other OpenClaw agents and chat apps online.'
    if (-not (Read-YesNo (Get-Text 'Start the Gateway now?') 'y')) { Write-ManualChat $Name $Ws; return }
    Write-Say 'Starting the Gateway. This can take up to a minute...'
    if (-not (Start-OcGateway)) { Write-Say 'The Gateway did not start.'; Write-ManualChat $Name $Ws; return }
    Write-Say 'The Gateway is running.'
  }
  if ((Remove-OcProactiveChecks $Name) -gt 0) { Write-Say (Get-Text 'Turned off the automatic 30-minute check, which fails when memory is low.') }
  if ($Channels -contains 'whatsapp') {
    Write-GuideWhatsAppQr
    if (-not (Invoke-OcChannelLogin $Name 'whatsapp' $Accounts['whatsapp'])) { Write-Say 'WhatsApp was not linked. Link it later with: openclaw channels login --channel whatsapp' }
  }
  if (-not (Read-YesNo ((Get-Text 'Open a chat with') + " $Name " + (Get-Text 'in a new window now?')) 'y')) { Write-ManualChat $Name $Ws; return }
  if (Open-OcChat $Name $Ws) { Write-Say 'Opened. Type your message in the new window.'; return }
  Write-Say 'Could not open a new window.'
  Write-ManualChat $Name $Ws
}

# Returns the process exit code (0 = saved).
function Invoke-SimpleFlow {
  if (-not (Invoke-Preflight)) { return 1 }
  # Start the slow parts now so they run while the user answers the questions.
  Start-WarmAgents
  $worker = Start-ModelWorker 'first'
  $name = Read-AgentName
  if (-not $name) { Write-Say 'No free name chosen. Nothing was saved.'; return 1 }
  $channel = Read-Channel
  $accounts = @{}
  if ($channel -ne 'terminal') {
    $res = Resolve-ChannelOwner $name $channel
    if (-not $res) { return 1 }
    $channel = $res.Channel
    if ($res.Account) { $accounts[$channel] = $res.Account }
  }
  $creds = @{}
  if ($channel -ne 'terminal') {
    $got = Read-ChannelCreds $channel
    if ($got -is [string]) { return 1 }
    if ($got) { $creds[$channel] = $got }
  }
  if (-not (Test-ModelWorkerDone $worker)) { Write-Say 'Testing Claude models. This can take a minute...' }
  $tested = Wait-ModelWorker $worker
  $model = $tested.Model
  if (-not $model) {
    Write-Say 'None of the Claude models answered, so nothing was saved:'
    Show-ModelResults $tested.Rows
    Write-GuideNoModel $tested.Rows
    return 1
  }
  Write-Host ''
  Write-Say 'Ready to create your agent:'
  Write-Host ("  " + (Get-Text 'Name') + ": $name")
  Write-Host ("  " + (Get-Text 'Model (tested OK)') + ": $model")
  Write-Host ("  " + (Get-Text 'Chat') + ": $channel")
  if (-not (Read-YesNo (Get-Text 'Create it?') 'y')) { Write-Say 'Cancelled. Nothing was saved.'; return 1 }

  $gw = Stop-GatewayForChange
  if (-not $gw.Ok) { return 1 }
  Write-Say 'Creating your agent. OpenClaw can take a minute or two, please wait...'
  $backup = Backup-OcConfig
  $done = $false
  try {
    if (-not (Save-OcAgent -Name $name -Model $model -Channels @($channel) -Creds $creds -Accounts $accounts)) {
      Restart-GatewayIfStopped $gw.Stopped
      Write-Say 'Setup failed. Your previous OpenClaw settings were restored.'
      return 1
    }
    $done = $true
  } finally {
    if (-not $done) { Restore-OcConfig -Dir $backup }
  }
  Restart-GatewayIfStopped $gw.Stopped
  $env:CLAW_CONF = Get-AgentConfPath $name
  Set-Conf NAME $name; Set-Conf MODEL $model; Set-Conf CHANNEL $channel; Set-Conf MODE 'simple'; Set-Conf BACKUP $backup
  Invoke-AfterCreate $name (Get-OcDefaultWorkspace $name) @($channel) $accounts
  return 0
}
# What QuickClaw asks for in its own words, per chat app, and the OpenClaw option each answer goes to.
$script:ChannelAsks = @{
  telegram = @(@{ Flag = '--token'; Label = 'Paste your Telegram bot token'; Ok = '^\d+:[\w-]{20,}$'; Hint = 'It looks like 123456789:ABCdef... and comes from @BotFather.' })
  discord = @(@{ Flag = '--token'; Label = 'Paste your Discord bot token'; Ok = '^\S{50,}$'; Hint = 'Copy it from the Bot tab of your app on the Discord developer page.' })
  slack = @(
    @{ Flag = '--bot-token'; Label = 'Paste your Slack bot token (starts with xoxb-)'; Ok = '^xoxb-\S+$'; Hint = 'It is the Bot User OAuth Token under OAuth & Permissions.' },
    @{ Flag = '--app-token'; Label = 'Paste your Slack app token (starts with xapp-)'; Ok = '^xapp-\S+$'; Hint = 'It is the app-level token you made under Socket Mode.' })
  signal = @(@{ Flag = '--signal-number'; Label = 'Your Signal phone number with country code, for example +15551234567'; Ok = '^\+\d{7,15}$'; Hint = 'Start with + and the country code, digits only.' })
  whatsapp = @()   # linked by QR code after the agent is created, nothing to type
}
# Returns @{ Args } for apps QuickClaw handles itself, $null for other apps (OpenClaw asks), 'FAIL' if the answers were not usable.
function Read-ChannelCreds {
  param([string]$Channel)
  if (-not $script:ChannelAsks.ContainsKey($Channel)) { return $null }
  $asks = @($script:ChannelAsks[$Channel])
  if ($asks.Count -gt 0) { Write-Say 'QuickClaw does not save what you type next. It goes straight to OpenClaw, which stores it.' }
  $cargs = @()
  foreach ($a in $asks) {
    $value = ''
    for ($tries = 0; ($tries -lt 3) -and (-not $value); $tries++) {
      $v = (Read-Text (Get-Text $a.Label) '').Trim()
      if (($v -match $a.Ok) -and ($v -notmatch '["%&|<>^`]')) { $value = $v } else { Write-Say "That does not look right. $($a.Hint)" }
    }
    if (-not $value) { Write-Say 'Could not read a usable answer, so nothing was saved.'; return 'FAIL' }
    $cargs += @($a.Flag, $value)
  }
  return @{ Args = $cargs }
}

# One account of a chat app can talk to only one agent. If another agent already has it, say so plainly and let the
# person choose. Returns @{ Channel; Account } to use, or $null to cancel.
function Resolve-ChannelOwner {
  param([string]$Name, [string]$Channel)
  if ($Channel -eq 'terminal') { return @{ Channel = $Channel; Account = '' } }
  $owner = Get-OcChannelOwner $Channel
  if (-not $owner) { return @{ Channel = $Channel; Account = '' } }
  $label = $Channel.Substring(0, 1).ToUpper() + $Channel.Substring(1)
  Write-Say "Your $label is already connected to the agent `"$owner`". One $label account can only talk to one agent."
  $second = 'bot'; if ($Channel -eq 'whatsapp') { $second = 'phone number' }
  $c = Read-Menu (Get-Text "What do you want to do for ${Name}?") @((Get-Text "Give $Name its own separate $label account (a second $second)"), (Get-Text 'Chat in the terminal only'), (Get-Text 'Cancel'))
  if ($c -eq 1) { return @{ Channel = $Channel; Account = $Name } }
  if ($c -eq 2) { return @{ Channel = 'terminal'; Account = '' } }
  Write-Say 'Cancelled. Nothing was saved.'
  return $null
}
