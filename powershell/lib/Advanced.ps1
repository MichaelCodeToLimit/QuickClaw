# Advanced mode.
function Invoke-AdvancedFlow {
  if (-not (Invoke-Preflight)) { return 1 }
  # Start the slow parts now so they run while the user answers the questions.
  Start-WarmAgents
  $worker = Start-ModelWorker 'all'
  Write-Tip 'The name is how you pick this agent later. Letters, numbers, - and _ only.'
  $name = Read-AgentName
  if (-not $name) { Write-Say 'No free name chosen. Nothing was saved.'; return 1 }

  if (-not (Test-ModelWorkerDone $worker)) { Write-Say 'Testing Claude models. This can take a minute...' }
  $rows = @((Wait-ModelWorker $worker).Rows)
  Show-ModelResults $rows
  $ok = @($rows | Where-Object { $_.Status -eq 'ok' } | ForEach-Object { $_.Model })
  if ($ok.Count -eq 0) { Write-Say 'None of the Claude models answered, so nothing was saved.'; Write-GuideNoModel $rows; return 1 }

  Write-Tip 'The main model answers your messages. Only models that passed the test are listed.'
  $i = Read-Menu (Get-Text 'Main model') $ok
  $primary = $ok[$i - 1]
  $rest = @($ok | Where-Object { $_ -ne $primary })
  $fallbacks = @()

  Write-Tip 'Fallbacks take over if the main model fails. They apply to every OpenClaw agent. Order matters.'
  while ($rest.Count -gt 0) {
    $i = Read-Menu (Get-Text 'Add a fallback model') (@((Get-Text 'Done (no more)')) + $rest)
    if ($i -eq 1) { break }
    $c = $rest[$i - 2]; $fallbacks += $c
    $rest = @($rest | Where-Object { $_ -ne $c })
  }

  Write-Tip "Chat apps let you talk to the agent outside the terminal. OpenClaw will ask for each app's token itself."
  $channels = @(); $left = @($script:ClawAdvChannels)
  while ($left.Count -gt 0) {
    $i = Read-Menu (Get-Text 'Add a chat app') (@((Get-Text 'Done (no more)')) + $left)
    if ($i -eq 1) { break }
    $c = $left[$i - 2]; $channels += $c
    $left = @($left | Where-Object { $_ -ne $c })
  }
  if ($channels.Count -eq 0) { $channels = @('terminal') }
  $creds = @{}; $accounts = @{}
  foreach ($c in @($channels)) {
    if ($c -eq 'terminal') { continue }
    $res = Resolve-ChannelOwner $name $c
    if (-not $res) { return 1 }
    if ($res.Channel -eq 'terminal') { $channels = @($channels | Where-Object { $_ -ne $c }); continue }
    if ($res.Account) { $accounts[$c] = $res.Account }
    Write-GuideChannel $c
    $got = Read-ChannelCreds $c
    if ($got -is [string]) { return 1 }
    if ($got) { $creds[$c] = $got }
  }

  Write-Tip "The workspace folder holds this agent's files and memory."
  $ws = Read-Text (Get-Text 'Workspace folder') (Join-Path (Join-Path (Get-UserHome) '.openclaw') "workspace-$name")
  Write-Tip 'Personality: one line telling the agent how to behave. Press Enter to skip.'
  $personality = Read-Text (Get-Text 'Personality') ''
  Write-Tip "Autostart installs OpenClaw's background service so the agent is available after a restart."
  $autostart = Read-YesNo (Get-Text 'Start OpenClaw automatically at login?') 'n'

  Write-Host ''
  Write-Say 'Ready to create your agent:'
  Write-Host ("  " + (Get-Text 'Name') + ": $name")
  Write-Host ("  " + (Get-Text 'Main model') + ": $primary")
  Write-Host ("  " + (Get-Text 'Fallbacks') + ": " + $(if ($fallbacks.Count) { $fallbacks -join ' ' } else { 'none' }))
  Write-Host ("  " + (Get-Text 'Chat') + ": " + ($channels -join ' '))
  Write-Host ("  " + (Get-Text 'Workspace') + ": $ws")
  Write-Host ("  " + (Get-Text 'Autostart') + ": $autostart")
  Write-Tip 'Your current OpenClaw settings are backed up first and restored if anything fails.'
  if (-not (Read-YesNo (Get-Text 'Create it?') 'y')) { Write-Say 'Cancelled. Nothing was saved.'; return 1 }

  $gw = Stop-GatewayForChange
  if (-not $gw.Ok) { return 1 }
  Write-Say 'Creating your agent. OpenClaw can take a minute or two, please wait...'
  $backup = Backup-OcConfig
  $done = $false
  try {
    $good = Save-OcAgent -Name $name -Model $primary -Channels @($(if ($channels.Count) { $channels } else { 'terminal' })) -Workspace $ws -Creds $creds -Accounts $accounts
    if ($good) { foreach ($m in $fallbacks) { if (-not (Set-OcFallback $m)) { $good = $false } } }
    if ($good -and $personality) { $good = Write-OcPersonality -Workspace $ws -Text $personality }
    if ($good -and $autostart) { $good = Install-OcGateway }
    if (-not $good) { Restart-GatewayIfStopped $gw.Stopped; Write-Say 'Setup failed. Your previous OpenClaw settings were restored.'; return 1 }
    $done = $true
  } finally {
    if (-not $done) { Restore-OcConfig -Dir $backup }
  }
  Restart-GatewayIfStopped $gw.Stopped
  $env:CLAW_CONF = Get-AgentConfPath $name
  Set-Conf NAME $name; Set-Conf MODEL $primary; Set-Conf FALLBACKS ($fallbacks -join ' ')
  Set-Conf CHANNELS ($channels -join ' '); Set-Conf WORKSPACE $ws; Set-Conf PERSONALITY $personality
  Set-Conf AUTOSTART ([int]$autostart); Set-Conf MODE 'advanced'; Set-Conf BACKUP $backup
  Invoke-AfterCreate $name $ws $channels $accounts
  return 0
}