BeforeAll { . "$PSScriptRoot\TestHelpers.ps1" }

Describe 'PowerShell flows' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    function script:Setup { param([string]$A, [string]$Mode = 'simple') Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers $A -ExtraArgs @('-Mode', $Mode) }
    function script:Cust { param([string]$A) Invoke-Wizard -ScriptName 'claw-customize.ps1' -Answers $A }
    function script:MkAgent { param($Name, $Model)
      New-Item -ItemType Directory -Force "$env:CLAW_HOME\agents" | Out-Null
      [IO.File]::WriteAllText("$env:CLAW_HOME\agents\$Name.conf", "NAME=$Name`nMODEL=$Model`nCHANNEL=terminal`nMODE=simple`n") }
    function script:Conf { param($Name, $Key)
      $l = [IO.File]::ReadAllLines("$env:CLAW_HOME\agents\$Name.conf") | Where-Object { $_.StartsWith("$Key=") } | Select-Object -Last 1
      if ($l) { $l.Substring($Key.Length + 1) } else { '' } }
  }
  AfterEach { Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }

  Context 'Simple' {
    It 'happy path saves the agent with the first working model' {
      $r = Setup "helper`n1`ny`n"
      $r.Code | Should -Be 0
      $log = Get-StubLog -Tmp $script:Tmp
      $log | Should -Match 'agents add helper'
      $log | Should -Match '--model claude-cli/claude-sonnet-5-5'
      ([regex]::Matches($log, 'agents add')).Count | Should -Be 1
      Conf 'helper' 'MODEL' | Should -Be 'claude-cli/claude-sonnet-5-5'
    }
    It 'when no model works nothing is saved and the reason is shown' {
      $env:STUB_WORKING = ''
      $r = Setup "helper`n1`ny`n"
      $r.Code | Should -Be 1
      Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agents add'
      $r.Out | Should -Match 'requires usage credits'
      Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agent exec'
    }
    It 'models that fail the fast screen are never sent through OpenClaw' {
      $env:STUB_WORKING = 'claude-sonnet-5-5'
      $r = Setup "helper`n1`ny`n"
      $r.Code | Should -Be 0
      $log = Get-StubLog -Tmp $script:Tmp
      ([regex]::Matches($log, '(?m)^claude -p ')).Count | Should -Be 4
      ([regex]::Matches($log, '(?m)^openclaw agent exec ')).Count | Should -Be 1
      $log | Should -Match 'agent exec .*--model claude-cli/claude-sonnet-5-5'
    }
    It 'declining the summary saves nothing' {
      $r = Setup "helper`n1`nn`n"
      $r.Code | Should -Be 1
      Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agents add'
    }
    It 'an existing agent name asks for another name' {
      Set-Content "$script:H\.openclaw\agents.txt" 'helper'
      $r = Setup "helper`nhelper2`n1`ny`n"
      $r.Code | Should -Be 0
      Get-StubLog -Tmp $script:Tmp | Should -Match 'agents add helper2'
    }
    It 'three taken names in a row save nothing' {
      Set-Content "$script:H\.openclaw\agents.txt" 'helper'
      $r = Setup "helper`nhelper`nhelper`n"
      $r.Code | Should -Be 1
      Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agents add'
    }
    It 'a failed save restores the original config byte for byte' {
      $cfg = "$script:H\.openclaw\openclaw.json"
      [IO.File]::WriteAllText($cfg, "original`n")
      $env:STUB_FAIL_ADD = '1'
      $r = Setup "helper`n1`ny`n"
      $r.Code | Should -Be 1
      [IO.File]::ReadAllText($cfg) | Should -Be "original`n"
    }
    It 'running without a terminal exits 2' {
      $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers '' -ExtraArgs @('-Mode', 'simple') -NoTestMode
      $r.Code | Should -Be 2
    }
  }

  Context 'Advanced' {
    It 'all defaults give the same agent as Simple mode' {
      $r = Setup "helper`n1`n1`n1`n`n`n`ny`n" 'advanced'
      $r.Code | Should -Be 0
      $log = Get-StubLog -Tmp $script:Tmp
      $log | Should -Match 'agents add helper'
      $log | Should -Match '--model claude-cli/claude-sonnet-5-5'
      $log | Should -Not -Match 'fallbacks add'
      $log | Should -Not -Match 'gateway install'
    }
    It 'a failing model is never offered as a fallback' {
      $r = Setup "helper`n1`n2`n1`n`n`n`ny`n" 'advanced'
      $r.Code | Should -Be 0
      $log = Get-StubLog -Tmp $script:Tmp
      ([regex]::Matches($log, 'fallbacks add')).Count | Should -Be 1
      $log | Should -Match 'fallbacks add claude-cli/claude-haiku-5-5'
    }
    It 'fallbacks are saved in the order chosen' {
      $env:STUB_WORKING = 'claude-opus-5-5 claude-sonnet-5-5 claude-haiku-5-5'
      $r = Setup "helper`n2`n3`n2`n1`n`n`n`ny`n" 'advanced'
      $r.Code | Should -Be 0
      $fb = @((Get-StubLog -Tmp $script:Tmp) -split "`n" | Where-Object { $_ -match 'fallbacks add' })
      $fb[0] | Should -Match 'claude-haiku-5-5'
      $fb[1] | Should -Match 'claude-opus-5-5'
    }
    It 'choosing autostart installs the gateway service' {
      $r = Setup "helper`n1`n1`n1`n`n`ny`ny`n" 'advanced'
      $r.Code | Should -Be 0
      Get-StubLog -Tmp $script:Tmp | Should -Match 'gateway install'
    }
    It 'personality text is written to SOUL.md in a workspace folder with a space' {
      $ws = Join-Path $script:Tmp 'my ws'
      $r = Setup "helper`n1`n1`n1`n$ws`nBe brief and kind`nn`ny`n" 'advanced'
      $r.Code | Should -Be 0
      (Get-Content -Raw "$ws\SOUL.md") | Should -Match 'Be brief and kind'
    }
    It 'choosing a chat app binds it and adds the channel' {
      $r = Setup "helper`n1`n1`n2`n1`n123456789:ABCdefGHIjklMNOpqrSTUvwxYZ_0123456`n`n`n`ny`n" 'advanced'
      $r.Code | Should -Be 0
      $log = Get-StubLog -Tmp $script:Tmp
      $log | Should -Match '--bind telegram'
      $log | Should -Match 'channels add --channel telegram --agent helper --token '
    }
    It 'every question has a Tip line' {
      $r = Setup "helper`n1`n1`n1`n`n`n`ny`n" 'advanced'
      ([regex]::Matches($r.Out, 'Tip: ')).Count | Should -BeGreaterOrEqual 7
    }
    It 'a failed save restores the original config' {
      $cfg = "$script:H\.openclaw\openclaw.json"
      [IO.File]::WriteAllText($cfg, "original`n")
      $env:STUB_FAIL_ADD = '1'
      $r = Setup "helper`n1`n1`n1`n`n`n`ny`n" 'advanced'
      $r.Code | Should -Be 1
      [IO.File]::ReadAllText($cfg) | Should -Be "original`n"
    }
  }

  Context 'Customise' {
    It 'both agents are listed' {
      MkAgent 'a' 'claude-cli/claude-haiku-5-5'; MkAgent 'b' 'claude-cli/claude-haiku-5-5'
      $r = Cust "1`n6`n"
      $r.Code | Should -Be 0
      $r.Out | Should -Match '1\) a'
      $r.Out | Should -Match '2\) b'
    }
    It 'changing the main model backs up first and leaves other keys untouched' {
      MkAgent 'a' 'claude-cli/claude-haiku-5-5'; MkAgent 'b' 'claude-cli/claude-haiku-5-5'
      $r = Cust "1`n2`n1`n6`n"
      $r.Code | Should -Be 0
      Conf 'a' 'MODEL' | Should -Be 'claude-cli/claude-sonnet-5-5'
      Conf 'a' 'NAME' | Should -Be 'a'
      Conf 'a' 'CHANNEL' | Should -Be 'terminal'
      Conf 'b' 'MODEL' | Should -Be 'claude-cli/claude-haiku-5-5'
      $log = Get-StubLog -Tmp $script:Tmp
      $log | Should -Match 'config set agents.entries.a.model claude-cli/claude-sonnet-5-5'
      $log | Should -Match 'BACKUPS_AT_CALL=1'
    }
    It 're-testing reports a main model that now fails and will not keep it' {
      MkAgent 'a' 'claude-cli/claude-opus-5-5'
      $r = Cust "1`n1`n6`n"
      $r.Out | Should -Match 'no longer works'
      Conf 'a' 'MODEL' | Should -Be 'claude-cli/claude-sonnet-5-5'
    }
    It 'with no saved agents it says so and exits 1' {
      $r = Cust "1`n"
      $r.Code | Should -Be 1
      $r.Out | Should -Match 'No agents made by QuickClaw'
    }
  }
}
Describe 'low free memory' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    $env:CLAW_MEM_RETRY_WAIT = '0'
  }
  AfterEach { Remove-Item Env:STUB_LOWMEM_FIRST, Env:CLAW_MEM_RETRY_WAIT -ErrorAction SilentlyContinue; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'models refused only for low memory are retried one at a time and then saved' {
    $env:STUB_LOWMEM_FIRST = '4'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    Get-StubLog -Tmp $script:Tmp | Should -Match 'agents add helper'
  }
  It 'still fails clearly when memory stays too low' {
    $env:STUB_LOWMEM_FIRST = '99'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'Host memory is too low'
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agents add'
  }
}

Describe 'fresh OpenClaw install (onboarding creates the agent)' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    $env:STUB_ONBOARD_CREATES = '1'
  }
  AfterEach { Remove-Item Env:STUB_ONBOARD_CREATES -ErrorAction SilentlyContinue; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'sets the model on the agent onboarding made instead of adding it again' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'onboard .*--agent-name helper'
    $log | Should -Not -Match 'agents add'
    $log | Should -Match 'config set agents.entries.helper.model claude-cli/claude-sonnet-5-5'
  }
}

Describe 'plain-words help when something blocks the setup' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
  }
  AfterEach { Remove-Item Env:STUB_LOGIN -ErrorAction SilentlyContinue; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'not signed in and declining: shows the exact manual steps' {
    $env:STUB_LOGIN = 'none'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "n`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'not signed in to a Claude account'
    $r.Out | Should -Match '1\. Say Yes below'
    $r.Out | Should -Match 'Claude account with subscription'
    $r.Out | Should -Match '1\. In this terminal run: claude auth login'
    $r.Out | Should -Match 'paid Claude plan \(Pro or Max\)'
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agents add'
  }
  It 'sign-in that does not finish explains the common reasons' {
    $env:STUB_LOGIN = 'none'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "y`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'sign-in did not finish'
    $r.Out | Should -Match 'closed before you clicked Authorize'
  }
  It 'an API key login explains the bill and how to switch' {
    $env:STUB_LOGIN = 'api'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "n`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'signed in with an API key'
    $r.Out | Should -Match 'Remove-Item Env:ANTHROPIC_API_KEY'
    $r.Out | Should -Match 'claude auth logout'
  }
  It 'when no model answers it lists the likely causes, including no subscription' {
    $env:STUB_WORKING = ''
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'What this usually means'
    $r.Out | Should -Match 'plan does not include Claude Code'
    $r.Out | Should -Match 'claude\.ai/settings/billing'
  }
}

Describe 'chat app steps and the WhatsApp QR code' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
  }
  AfterEach { foreach ($v in 'CLAW_AUTO_CHAT', 'CLAW_GATEWAY_WAIT', 'CLAW_OPEN_LOG') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'every supported app has step-by-step help with the key facts' {
    . "$script:Root\lib\Ui.ps1"
    $want = @{ telegram = @('@BotFather', '/newbot', 'token'); discord = @('discord.com/developers', 'Message Content Intent', 'Authorize')
      slack = @('api.slack.com/apps', 'xapp-', 'xoxb-', 'Socket Mode'); whatsapp = @('QR code', 'Linked devices', 'Link a device'); signal = @('signal-cli', 'Linked devices') }
    foreach ($app in $want.Keys) {
      $t = (Write-GuideChannel $app 6>&1 | Out-String)
      foreach ($w in $want[$app]) { $t | Should -BeLike "*$w*" }
      $t | Should -Match '1\. '
    }
  }
  It 'picking Telegram in Simple shows the BotFather steps before anything is created' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n1`n123456789:ABCdefGHIjklMNOpqrSTUvwxYZ_0123456`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    $r.Out | Should -Match '@BotFather'
    $r.Out.IndexOf('@BotFather') | Should -BeLessThan $r.Out.IndexOf('Ready to create your agent')
    $r.Out | Should -Match 'Paste your Telegram bot token'
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'channels add --channel telegram --agent helper --token 123456789:ABCdefGHIjklMNOpqrSTUvwxYZ_0123456'
    $log | Should -Not -Match 'plugins install'
  }
  It 'a token that does not look right is asked for again, and three bad tries save nothing' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n1`nnope`nnope`nnope`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'That does not look right'
    $r.Out | Should -Match 'nothing was saved'
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agents add|onboard'
  }
  It 'Discord and Slack: tokens go to OpenClaw as options, after installing the add-on' {
    $d = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n2`n$('D' * 60)`ny`n" -ExtraArgs @('-Mode', 'simple')
    $d.Code | Should -Be 0
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'plugins install npm:@openclaw/discord'
    $log | Should -Match "channels add --channel discord --agent helper --token $('D' * 60)"
    Set-Content -LiteralPath (Join-Path $script:H '.openclaw\agents.txt') -Value ''
    Set-Content -Path (Join-Path $script:Tmp 'stub.log') -Value '' -NoNewline
    $s = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n3`nxoxb-111-abc`nxapp-222-def`ny`n" -ExtraArgs @('-Mode', 'simple')
    $s.Code | Should -Be 0
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'plugins install npm:@openclaw/slack'
    $log | Should -Match 'channels add --channel slack --agent helper --bot-token xoxb-111-abc --app-token xapp-222-def'
  }
  It 'Signal asks for the phone number' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n5`n+15551234567`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    Get-StubLog -Tmp $script:Tmp | Should -Match 'channels add --channel signal --agent helper --signal-number \+15551234567'
  }
  It 'a failed add-on install saves nothing and restores settings' {
    $env:STUB_FAIL_PLUGIN = '1'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n4`ny`n" -ExtraArgs @('-Mode', 'simple')
    Remove-Item Env:STUB_FAIL_PLUGIN -ErrorAction SilentlyContinue
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'Setup failed'
  }
  It 'WhatsApp: starts the Gateway, then shows the QR code step and links the agent' {
    $env:CLAW_AUTO_CHAT = '1'; $env:CLAW_GATEWAY_WAIT = '6'; $env:CLAW_OPEN_LOG = Join-Path $script:Tmp 'open.log'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n4`ny`ny`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    $r.Out | Should -Match 'Linked devices'
    $r.Out | Should -Match 'QR code appears below'
    $r.Out | Should -Match 'QR code would be shown here'
    $wlog = Get-StubLog -Tmp $script:Tmp
    $wlog | Should -Match 'channels login --channel whatsapp --agent helper'
    $wlog | Should -Match 'plugins install npm:@openclaw/whatsapp'
  }
}

Describe 'uninstall' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    $script:AgentsTxt = Join-Path $script:H '.openclaw\agents.txt'
    Set-Content -LiteralPath $script:AgentsTxt -Value @('alpha', 'beta', 'other')
    New-Item -ItemType Directory -Force "$env:CLAW_HOME\agents" | Out-Null
    foreach ($n in 'alpha', 'beta') { [IO.File]::WriteAllText("$env:CLAW_HOME\agents\$n.conf", "NAME=$n`nMODEL=claude-cli/claude-sonnet-5-5`nCHANNEL=terminal`nMODE=simple`n") }
    function script:Have { @(Get-Content -LiteralPath $script:AgentsTxt | Where-Object { $_ }) }
    function script:ConfExists { param($n) Test-Path "$env:CLAW_HOME\agents\$n.conf" }
    function script:Un { param([string]$A) Invoke-Wizard -ScriptName 'claw-uninstall.ps1' -Answers $A }
  }
  AfterEach { Remove-Item Env:STUB_FAIL_DELETE -ErrorAction SilentlyContinue; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'lists the agents and marks the ones QuickClaw made' {
    $r = Un "4`n"
    $r.Code | Should -Be 0
    $r.Out | Should -Match '- alpha  \(made by QuickClaw\)'
    $r.Out | Should -Match '- other\r?\n'
    (Have) -join ',' | Should -Be 'alpha,beta,other'
  }
  It 'removes one chosen agent and its QuickClaw settings, after a backup' {
    $r = Un "1`n2`ny`n"
    $r.Code | Should -Be 0
    (Have) -join ',' | Should -Be 'alpha,other'
    Get-StubLog -Tmp $script:Tmp | Should -Match 'agents delete beta --force'
    ConfExists 'beta' | Should -BeFalse
    ConfExists 'alpha' | Should -BeTrue
    $r.Out | Should -Match 'Settings backed up to'
    $r.Out | Should -Match 'Removed: beta'
  }
  It 'removes all agents made by QuickClaw and leaves other agents alone' {
    $r = Un "2`ny`n"
    $r.Code | Should -Be 0
    (Have) -join ',' | Should -Be 'other'
    ConfExists 'alpha' | Should -BeFalse
  }
  It 'answering No removes nothing' {
    $r = Un "2`nn`n"
    $r.Code | Should -Be 1
    (Have) -join ',' | Should -Be 'alpha,beta,other'
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agents delete'
  }
  It 'removing every OpenClaw agent needs the exact words DELETE ALL' {
    $r = Un "3`nyes`n"
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'Not confirmed'
    (Have) -join ',' | Should -Be 'alpha,beta,other'
    $r = Un "3`nDELETE ALL`n"
    $r.Code | Should -Be 0
    (Have).Count | Should -Be 0
  }
  It 'reports an agent that could not be removed and keeps its settings' {
    $env:STUB_FAIL_DELETE = '1'
    $r = Un "1`n1`ny`n"
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'Could not remove: alpha'
    ConfExists 'alpha' | Should -BeTrue
  }
}

Describe 'uninstall leftovers' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
  }
  AfterEach { Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'clears the empty folder OpenClaw leaves behind under agents/NAME' {
    Set-Content -LiteralPath (Join-Path $script:H '.openclaw\agents.txt') -Value 'solo'
    $left = Join-Path $script:H '.openclaw\agents\solo'
    New-Item -ItemType Directory -Force $left | Out-Null
    $r = Invoke-Wizard -ScriptName 'claw-uninstall.ps1' -Answers "1`n1`ny`n"
    $r.Code | Should -Be 0
    Test-Path -LiteralPath $left | Should -BeFalse
  }
}

Describe 'add-on download sources' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
  }
  AfterEach { Remove-Item Env:STUB_FAIL_NPM, Env:STUB_FAIL_PLUGIN -ErrorAction SilentlyContinue; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'uses npm first and does not touch ClawHub when npm works' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n4`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'plugins install npm:@openclaw/whatsapp'
    $log | Should -Not -Match 'clawhub:'
    $r.Out | Should -Match 'from npm'
  }
  It 'falls back to ClawHub by itself when npm does not work' {
    $env:STUB_FAIL_NPM = '1'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n4`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'plugins install npm:@openclaw/whatsapp'
    $log | Should -Match 'plugins install clawhub:@openclaw/whatsapp'
    $r.Out | Should -Match 'Could not get it from npm'
    $r.Out | Should -Match 'from ClawHub'
  }
  It 'when neither source works it says so plainly and saves nothing' {
    $env:STUB_FAIL_PLUGIN = '1'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n4`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'could not be installed from npm or ClawHub'
  }
}

Describe 'uninstall: removing the last or every agent resets OpenClaw' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    $script:AgentsTxt = Join-Path $script:H '.openclaw\agents.txt'
    Set-Content -LiteralPath $script:AgentsTxt -Value 'only'
    New-Item -ItemType Directory -Force "$env:CLAW_HOME\agents" | Out-Null
    [IO.File]::WriteAllText("$env:CLAW_HOME\agents\only.conf", "NAME=only`nMODEL=claude-cli/claude-sonnet-5-5`nCHANNEL=terminal`nMODE=simple`n")
  }
  AfterEach { Remove-Item Env:STUB_FAIL_RESET -ErrorAction SilentlyContinue; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'a single remaining agent is explained up front and removed by a reset, not a failing delete' {
    $r = Invoke-Wizard -ScriptName 'claw-uninstall.ps1' -Answers "1`n1`ny`n"
    $r.Code | Should -Be 0
    $r.Out | Should -Match 'never deletes its last remaining agent'
    $r.Out | Should -Match 'Reset OpenClaw now\?'
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'reset --non-interactive --scope config\+creds\+sessions --yes'
    $log | Should -Not -Match 'agents delete'
    @(Get-Content -LiteralPath $script:AgentsTxt | Where-Object { $_ }).Count | Should -Be 0
    Test-Path "$env:CLAW_HOME\agents\only.conf" | Should -BeFalse
    $r.Out | Should -Match 'OpenClaw was reset'
  }
  It 'answering No to the reset changes nothing' {
    $r = Invoke-Wizard -ScriptName 'claw-uninstall.ps1' -Answers "1`n1`nn`n"
    $r.Code | Should -Be 1
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'reset|agents delete'
    ([string](Get-Content -Raw -LiteralPath $script:AgentsTxt)).Trim() | Should -Be 'only'
  }
  It 'a failed reset says so and keeps the agent' {
    $env:STUB_FAIL_RESET = '1'
    $r = Invoke-Wizard -ScriptName 'claw-uninstall.ps1' -Answers "1`n1`ny`n"
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'could not be reset, so nothing was removed'
    ([string](Get-Content -Raw -LiteralPath $script:AgentsTxt)).Trim() | Should -Be 'only'
  }
}

Describe 'a chat account that another agent already uses' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    $env:STUB_BINDINGS = 'other:whatsapp'
  }
  AfterEach { foreach ($v in 'STUB_BINDINGS', 'CLAW_AUTO_CHAT', 'CLAW_GATEWAY_WAIT', 'CLAW_OPEN_LOG') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'says which agent has it and offers its own separate account' {
    $env:CLAW_AUTO_CHAT = '1'; $env:CLAW_GATEWAY_WAIT = '6'; $env:CLAW_OPEN_LOG = Join-Path $script:Tmp 'open.log'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n4`n1`ny`ny`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    $r.Out | Should -Match 'Your Whatsapp is already connected to the agent "other"'
    $r.Out | Should -Match 'second phone number'
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match '--bind whatsapp:helper'
    $log | Should -Match 'channels login --channel whatsapp --agent helper --account helper'
  }
  It 'terminal only: creates the agent without the chat app' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n4`n2`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'agents add helper'
    $log | Should -Not -Match '--bind|plugins install|channels (add|login)'
  }
  It 'cancel saves nothing' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n2`n4`n3`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agents add|onboard'
  }
}

Describe 'the "none of the models answered" message names the real cause' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    $env:STUB_WORKING = ''
  }
  AfterEach { foreach ($v in 'STUB_CLAUDE_ERROR', 'STUB_LOWMEM_FIRST', 'CLAW_MEM_RETRY_WAIT') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'a plan limit: says nothing is wrong, shows the reset time, hides the misleading plan advice' {
    $env:STUB_CLAUDE_ERROR = "You've hit your 5-hour limit · resets 4pm (Asia/Jerusalem)"
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'Nothing is wrong with your setup'
    $r.Out | Should -Match 'resets 4pm \(Asia/Jerusalem\)'
    $r.Out | Should -Not -Match 'plan does not include Claude Code'
  }
  It 'low memory is named on its own' {
    $env:STUB_LOWMEM_FIRST = '99'; $env:CLAW_MEM_RETRY_WAIT = '0'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'The computer is low on memory'
    $r.Out | Should -Not -Match 'plan does not include Claude Code'
  }
  It 'signed-out is named on its own' {
    $env:STUB_CLAUDE_ERROR = 'Invalid API key · Please run /login'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'not signed in, or the sign-in expired'
  }
  It 'when only the normal "requires usage credits" shows, the general list is kept' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Out | Should -Match 'plan does not include Claude Code'
  }
}
