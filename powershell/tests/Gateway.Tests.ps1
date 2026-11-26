BeforeAll {
  . "$PSScriptRoot\TestHelpers.ps1"
  foreach ($f in 'Ui', 'OpenClaw', 'Models', 'Preflight') { . "$script:Root\lib\$f.ps1" }
  function script:Get-FreePort { $l = New-Object System.Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l.Start(); $p = $l.LocalEndpoint.Port; $l.Stop(); return $p }
}

Describe 'Gateway and chat launch (library)' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
  }
  AfterEach { Remove-Item Env:CLAW_GATEWAY_PORT -ErrorAction SilentlyContinue; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }

  It 'Test-OcGatewayUp is false when nothing listens and true when something does' {
    $l = New-Object System.Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l.Start()
    $env:CLAW_GATEWAY_PORT = [string]$l.LocalEndpoint.Port
    Test-OcGatewayUp | Should -BeTrue
    $l.Stop()
    Test-OcGatewayUp | Should -BeFalse
  }
  It 'Windows uses a new Windows Terminal tab when wt exists' {
    $ws = 'C:\Users\Jo Smith\.openclaw\workspace-bot'
    $l = Get-ChatLaunch -Platform 'win32' -Name 'bot' -Ws $ws -Has @('wt')
    $l.Cmd | Should -Be 'wt'
    $l.Args[0..2] -join ' ' | Should -Be '-w 0 new-tab'
    $l.Args | Should -Contain $ws
    $l.Args[-3..-1] -join ' ' | Should -Be '/k openclaw tui'
  }
  It 'Windows falls back to a new cmd window without wt' {
    $l = Get-ChatLaunch -Platform 'win32' -Name 'bot' -Ws 'C:\x y\workspace-bot' -Has @()
    $l.Shell | Should -BeTrue
    $l.Cmd | Should -Be 'start "QuickClaw bot" /D "C:\x y\workspace-bot" cmd /k openclaw tui'
  }
  It 'Mac opens Terminal with a script that changes into the agent folder' {
    $l = Get-ChatLaunch -Platform 'darwin' -Name 'bot' -Ws '/Users/jo/.openclaw/workspace-bot' -Has @()
    $l.Cmd | Should -Be 'osascript'
    ($l.Args -join ' ') | Should -BeLike '*cd "/Users/jo/.openclaw/workspace-bot" && openclaw tui*'
  }
  It 'Linux picks the first terminal it finds, or none' {
    (Get-ChatLaunch -Platform 'linux' -Name 'bot' -Ws '/home/jo/ws' -Has @('konsole')).Cmd | Should -Be 'konsole'
    Get-ChatLaunch -Platform 'linux' -Name 'bot' -Ws '/home/jo/ws' -Has @() | Should -BeNullOrEmpty
  }
  It 'refuses folders and names that could break out of a command line' {
    Get-ChatLaunch -Platform 'win32' -Name 'bot' -Ws 'C:\a&b' -Has @('wt') | Should -BeNullOrEmpty
    Get-ChatLaunch -Platform 'darwin' -Name 'bot' -Ws '/tmp/a"b' -Has @() | Should -BeNullOrEmpty
    Get-ChatLaunch -Platform 'darwin' -Name 'bot' -Ws "/tmp/it's" -Has @() | Should -BeNullOrEmpty
    Get-ChatLaunch -Platform 'linux' -Name 'b;ot' -Ws '/tmp/ok' -Has @('xterm') | Should -BeNullOrEmpty
  }
}

Describe 'Gateway and chat window (flow)' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    $script:Listener = $null
    $env:CLAW_GATEWAY_PORT = [string](Get-FreePort)
    $env:CLAW_AUTO_CHAT = '1'; $env:CLAW_GATEWAY_WAIT = '4'
    $env:CLAW_OPEN_LOG = Join-Path $script:Tmp 'open.log'
    function script:Setup { param([string]$A) Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers $A -ExtraArgs @('-Mode', 'simple') }
    function script:Opened { if (Test-Path -LiteralPath $env:CLAW_OPEN_LOG) { [IO.File]::ReadAllText($env:CLAW_OPEN_LOG) } else { '' } }
  }
  AfterEach {
    if ($script:Listener) { $script:Listener.Stop() }
    if ($script:Fake) { Stop-Process -Id $script:Fake.Id -Force -ErrorAction SilentlyContinue; $script:Fake = $null }
    foreach ($v in 'CLAW_GATEWAY_PORT', 'CLAW_GATEWAY_WAIT', 'CLAW_AUTO_CHAT', 'CLAW_OPEN_LOG', 'STUB_GATEWAY_FAIL') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
    Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue
  }

  It 'starts the Gateway when it is down, then opens the chat window in the agent folder' {
    $r = Setup "helper`n1`ny`ny`ny`n"
    $r.Code | Should -Be 0
    $r.Out | Should -Match 'Gateway is not running'
    Get-StubLog -Tmp $script:Tmp | Should -Match 'gateway start'
    $r.Out | Should -Match 'Gateway is running'
    Opened | Should -Match 'workspace-helper'
    $r.Out | Should -Match 'Opened\. Type your message'
  }
  It 'a running Gateway is stopped before the agent is created and started again afterwards' {
    $script:Fake = Start-FakeGateway -Port ([int]$env:CLAW_GATEWAY_PORT) -Dir $script:Tmp
    $r = Setup "helper`n1`ny`ny`ny`n"
    $r.Code | Should -Be 0
    $r.Out | Should -Match 'Gateway is running\. OpenClaw can only change agents while it is stopped'
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'gateway stop'
    $log.IndexOf('gateway stop') | Should -BeLessThan $log.IndexOf('agents add')
    $log.IndexOf('agents add') | Should -BeLessThan $log.IndexOf('gateway start')
    $r.Out | Should -Match 'Gateway is running again'
    Opened | Should -Match 'workspace-helper'
  }
  It 'refusing to stop the running Gateway changes nothing' {
    $script:Fake = Start-FakeGateway -Port ([int]$env:CLAW_GATEWAY_PORT) -Dir $script:Tmp
    $r = Setup "helper`n1`ny`nn`n"
    $r.Code | Should -Be 1
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'agents add|onboard'
    $r.Out | Should -Match 'Nothing was changed'
  }
  It 'declining to start the Gateway starts nothing and shows the manual steps' {
    $r = Setup "helper`n1`ny`nn`n"
    $r.Code | Should -Be 0
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'gateway start'
    Opened | Should -Be ''
    $r.Out | Should -Match 'openclaw gateway run'
  }
  It 'a Gateway that does not come up is reported and no window is opened' {
    $env:STUB_GATEWAY_FAIL = '1'
    $r = Setup "helper`n1`ny`ny`n"
    $r.Code | Should -Be 0
    $r.Out | Should -Match 'did not start'
    Opened | Should -Be ''
  }
  It 'in plain mode it never starts the Gateway or opens a window' {
    Remove-Item Env:CLAW_AUTO_CHAT
    $r = Setup "helper`n1`ny`n"
    $r.Code | Should -Be 0
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'gateway start'
    $r.Out | Should -Match 'openclaw gateway run'
  }
}

Describe 'Proactive check removal' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    $env:CLAW_GATEWAY_PORT = [string](Get-FreePort); $env:CLAW_GATEWAY_WAIT = '6'
    $script:Fake = Start-FakeGateway -Port ([int]$env:CLAW_GATEWAY_PORT) -Dir $script:Tmp
    $env:CLAW_AUTO_CHAT = '1'; $env:CLAW_OPEN_LOG = Join-Path $script:Tmp 'open.log'
  }
  AfterEach {
    if ($script:Fake) { Stop-Process -Id $script:Fake.Id -Force -ErrorAction SilentlyContinue; $script:Fake = $null }
    foreach ($v in 'CLAW_GATEWAY_PORT', 'CLAW_AUTO_CHAT', 'CLAW_OPEN_LOG', 'STUB_PROACTIVE') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
    Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue
  }
  It 'removes the 30-minute Proactive check of the new agent, and only that one' {
    $env:STUB_PROACTIVE = 'helper'
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`ny`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'automations rm 5a92fd46-bdf7-4d3b-9746-63fe77692c23'
    $log | Should -Not -Match 'automations rm ff280562'
    $r.Out | Should -Match 'Turned off the automatic 30-minute check'
  }
  It 'leaves automations alone when the agent has no Proactive check' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`ny`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    Get-StubLog -Tmp $script:Tmp | Should -Not -Match 'automations rm'
  }
}

Describe 'Gateway fallback when the service will not start' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
    $env:CLAW_GATEWAY_PORT = [string](Get-FreePort); $env:CLAW_GATEWAY_WAIT = '6'; $env:STUB_GATEWAY_START_FAIL = '1'
    $env:CLAW_AUTO_CHAT = '1'; $env:CLAW_OPEN_LOG = Join-Path $script:Tmp 'open.log'
  }
  AfterEach {
    foreach ($v in 'CLAW_GATEWAY_PORT', 'CLAW_GATEWAY_WAIT', 'STUB_GATEWAY_START_FAIL', 'CLAW_AUTO_CHAT', 'CLAW_OPEN_LOG') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
    Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue
  }
  It 'runs the Gateway itself when `gateway start` does nothing (stale service)' {
    $r = Invoke-Wizard -ScriptName 'claw-setup.ps1' -Answers "helper`n1`ny`ny`ny`n" -ExtraArgs @('-Mode', 'simple')
    $r.Code | Should -Be 0
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'gateway start'
    $log | Should -Match 'gateway run'
    $r.Out | Should -Match 'Gateway is running'
  }
}
