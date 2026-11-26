# Customise tool: change an agent made by QuickClaw. Backs up first; touches only what you change.
function Get-SavedAgents {
  $root = $env:CLAW_HOME; if (-not $root) { $root = Join-Path (Get-UserHome) '.quickclaw' }
  $d = Join-Path $root 'agents'
  if (-not (Test-Path -LiteralPath $d)) { return @() }
  return @(Get-ChildItem -LiteralPath $d -Filter '*.conf' | Sort-Object Name | ForEach-Object { $_.BaseName })
}

function Select-SavedAgent {
  $names = @(Get-SavedAgents)
  if ($names.Count -eq 0) { Write-Say 'No agents made by QuickClaw were found.'; return $null }
  if ($names.Count -eq 1) { return $names[0] }
  $i = Read-Menu (Get-Text 'Which agent?') $names
  return $names[$i - 1]
}

function Select-WorkingModel {
  param([string]$Name)
  Write-Say 'Testing Claude models. This can take a few minutes...'
  $rows = @(Test-AllModels)
  Show-ModelResults $rows
  $ok = @($rows | Where-Object { $_.Status -eq 'ok' } | ForEach-Object { $_.Model })
  if ($ok.Count -eq 0) { Write-Say 'None of the Claude models answered. Nothing was changed.'; Write-GuideNoModel $rows; return }
  $i = Read-Menu (Get-Text 'Main model') $ok
  $model = $ok[$i - 1]
  $backup = Backup-OcConfig
  if (-not (Set-OcAgentModel -Agent $Name -Model $model)) {
    Restore-OcConfig -Dir $backup; Write-Say 'Change failed. Your previous OpenClaw settings were restored.'; return
  }
  Set-Conf MODEL $model
}

function Invoke-Retest {
  param([string]$Name)
  $cur = Get-Conf MODEL
  Write-Say 'Testing Claude models. This can take a few minutes...'
  $rows = @(Test-AllModels)
  Show-ModelResults $rows
  $still = @($rows | Where-Object { $_.Model -eq $cur -and $_.Status -eq 'ok' }).Count -gt 0
  if ($still) { Write-Say 'Your main model still works.'; return }
  Write-Say 'Your main model no longer works. Pick another one.'
  $ok = @($rows | Where-Object { $_.Status -eq 'ok' } | ForEach-Object { $_.Model })
  if ($ok.Count -eq 0) { Write-Say 'None of the Claude models answered. Nothing was changed.'; Write-GuideNoModel $rows; return }
  $i = Read-Menu (Get-Text 'Main model') $ok
  $model = $ok[$i - 1]
  $backup = Backup-OcConfig
  if (-not (Set-OcAgentModel -Agent $Name -Model $model)) {
    Restore-OcConfig -Dir $backup; Write-Say 'Change failed. Your previous OpenClaw settings were restored.'; return
  }
  Set-Conf MODEL $model
}

function Edit-Personality {
  param([string]$Name)
  $ws = Get-Conf WORKSPACE
  if (-not $ws) { $ws = Join-Path (Join-Path (Get-UserHome) '.openclaw') "workspace-$Name" }
  $text = Read-Text (Get-Text 'Personality (one line)') ''
  if (-not $text) { return }
  $null = Backup-OcConfig
  $null = Write-OcPersonality -Workspace $ws -Text $text
  Set-Conf PERSONALITY $text
}

function Add-ChatApp {
  param([string]$Name)
  $i = Read-Menu (Get-Text 'Add a chat app') (@((Get-Text 'Cancel')) + $script:ClawAdvChannels)
  if ($i -eq 1) { return }
  $ch = $script:ClawAdvChannels[$i - 2]
  $res = Resolve-ChannelOwner $Name $ch
  if ((-not $res) -or ($res.Channel -eq 'terminal')) { return }
  $account = $res.Account
  Write-GuideChannel $ch
  $creds = Read-ChannelCreds $ch
  if ($creds -is [string]) { return }
  $gw = Stop-GatewayForChange
  if (-not $gw.Ok) { return }
  $backup = Backup-OcConfig
  $ok = Add-OcChannel -Agent $Name -Channel $ch -Creds $creds -Account $account
  if (-not $ok) { Restore-OcConfig -Dir $backup; Write-Say 'Change failed. Your previous OpenClaw settings were restored.' }
  Restart-GatewayIfStopped $gw.Stopped
  if (-not $ok) { return }
  Set-Conf CHANNELS ((Get-Conf CHANNELS) + " $ch")
  if ($ch -eq 'whatsapp') {
    Write-GuideWhatsAppQr
    if (-not (Invoke-OcChannelLogin $Name 'whatsapp' $account)) { Write-Say 'WhatsApp was not linked. Link it later with: openclaw channels login --channel whatsapp' }
  }
}

function Enable-Autostart {
  $backup = Backup-OcConfig
  if (-not (Install-OcGateway)) { Restore-OcConfig -Dir $backup; Write-Say 'Change failed.'; return }
  Set-Conf AUTOSTART '1'
}

function Invoke-CustomizeFlow {
  if (-not (Invoke-Preflight)) { return 1 }
  $name = Select-SavedAgent
  if (-not $name) { return 1 }
  $env:CLAW_CONF = Get-AgentConfPath $name
  while ($true) {
    $i = Read-Menu ((Get-Text 'What do you want to change for') + " ${name}?") @(
      (Get-Text 'Re-test models'), (Get-Text 'Change main model'), (Get-Text 'Edit personality'),
      (Get-Text 'Add a chat app'), (Get-Text 'Turn on autostart'), (Get-Text 'Quit'))
    switch ($i) {
      1 { Invoke-Retest $name }
      2 { Select-WorkingModel $name }
      3 { Edit-Personality $name }
      4 { Add-ChatApp $name }
      5 { Enable-Autostart }
      6 { return 0 }
    }
  }
}