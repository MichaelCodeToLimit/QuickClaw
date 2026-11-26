BeforeAll {
  . "$PSScriptRoot\TestHelpers.ps1"
  foreach ($f in 'Ui','OpenClaw','Models','Preflight') { . "$script:Root\lib\$f.ps1" }
}
Describe 'PowerShell library' {
BeforeEach {
  $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force $script:Tmp | Out-Null
  $script:H = New-TestEnv -Tmp $script:Tmp
}
AfterEach { Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }

Context 'Ui' {
  It 'Get-Text returns the English text when there is no lang file' {
    $env:CLAW_LANG = 'xx'
    Get-Text 'Hello there' | Should -Be 'Hello there'
    Remove-Item Env:CLAW_LANG
  }
  It 'Get-Text returns the translation from lang/xx.txt' {
    $root = Join-Path $script:Tmp 'root'; New-Item -ItemType Directory -Force "$root\lang" | Out-Null
    [IO.File]::WriteAllText("$root\lang\xx.txt", "Hello there`tHola ahi`n")
    $env:CLAW_LANG = 'xx'; $env:CLAW_ROOT = $root
    Get-Text 'Hello there' | Should -Be 'Hola ahi'
    Remove-Item Env:CLAW_LANG, Env:CLAW_ROOT
  }
  It 'Set-Conf and Get-Conf round-trip in a path with a space, leaving one file' {
    $env:CLAW_CONF = Join-Path $script:Tmp 'a b\claw-setup.conf'
    Set-Conf NAME 'my agent'; Set-Conf MODEL 'm1'; Set-Conf NAME 'second'
    Get-Conf NAME | Should -Be 'second'
    Get-Conf MODEL | Should -Be 'm1'
    (Get-ChildItem (Join-Path $script:Tmp 'a b')).Count | Should -Be 1
  }
}

Context 'OpenClaw library' {
  It 'Get-ClaudeLoginKind reports subscription, api and none' {
    $env:STUB_LOGIN = 'subscription'; Get-ClaudeLoginKind | Should -Be 'subscription'
    $env:STUB_LOGIN = 'api';          Get-ClaudeLoginKind | Should -Be 'api'
    $env:STUB_LOGIN = 'none';         Get-ClaudeLoginKind | Should -Be 'none'
  }
  It 'an ANTHROPIC_API_KEY in the environment is reported as an api login' {
    $env:STUB_LOGIN = 'subscription'; $env:ANTHROPIC_API_KEY = 'sk-test'
    try { Get-ClaudeLoginKind | Should -Be 'api' } finally { Remove-Item Env:ANTHROPIC_API_KEY }
  }
  It 'ConvertTo-ArgString protects paths with spaces and a trailing backslash' {
    ConvertTo-ArgString @('C:\a b\', 'x') | Should -Be '"C:\a b\\" x'
    ConvertTo-ArgString @('say "hi"') | Should -Be '"say \"hi\""'
  }
  It 'Test-OcModel succeeds for a working model' {
    (Test-OcModel -Model 'claude-cli/claude-sonnet-5-5' -TimeoutSec 5).Ok | Should -BeTrue
  }
  It 'Test-OcModel fails with a reason for an unavailable model' {
    $r = Test-OcModel -Model 'claude-cli/claude-opus-5-5' -TimeoutSec 5
    $r.Ok | Should -BeFalse
    $r.Reason | Should -BeLike '*not available*'
    $r.Reason | Should -Not -Match '^\s*[\{\[]'
  }
  It 'Test-OcModel uses the isolated Claude CLI route' {
    Test-OcModel -Model 'claude-cli/claude-sonnet-5-5' -TimeoutSec 5 | Out-Null
    (Get-StubLog -Tmp $script:Tmp) | Should -Match 'agent exec .* --model claude-cli/claude-sonnet-5-5 --json --isolated --no-auth-env-only --cwd '
  }
  It 'Test-OcModel times out a hung model' {
    $env:STUB_HANG = 'claude-haiku-5-5'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = Test-OcModel -Model 'claude-cli/claude-haiku-5-5' -TimeoutSec 2
    $r.TimedOut | Should -BeTrue
    $r.Reason | Should -BeLike '*timed out*'
    $sw.Elapsed.TotalSeconds | Should -BeLessThan 8
  }
  It 'Save-OcAgent onboards with the Claude CLI route, adds the agent and never pastes a token' {
    Save-OcAgent -Name 'helper' -Model 'claude-cli/claude-sonnet-5-5' -Channels @('terminal') | Should -BeTrue
    $log = Get-StubLog -Tmp $script:Tmp
    $log | Should -Match 'onboard --non-interactive --accept-risk --auth-choice anthropic-cli'
    $log | Should -Match 'agents add helper'
    $log | Should -Match '--model claude-cli/claude-sonnet-5-5'
    $log | Should -Not -Match 'paste-token'
    $log | Should -Not -Match 'paste-api-key'
  }
  It 'Backup-OcConfig then Restore-OcConfig restores the file byte for byte' {
    $cfg = Join-Path $script:H '.openclaw\openclaw.json'
    [IO.File]::WriteAllBytes($cfg, [byte[]](1,2,0,3,10))
    $dir = Backup-OcConfig
    [IO.File]::WriteAllText($cfg, 'changed')
    Restore-OcConfig -Dir $dir
    [Convert]::ToBase64String([IO.File]::ReadAllBytes($cfg)) | Should -Be ([Convert]::ToBase64String([byte[]](1,2,0,3,10)))
  }
  It 'restoring a backup taken when no config existed removes the new config' {
    $dir = Backup-OcConfig
    $cfg = Join-Path $script:H '.openclaw\openclaw.json'
    Set-Content $cfg 'new'
    Restore-OcConfig -Dir $dir
    Test-Path $cfg | Should -BeFalse
  }
  It 'Test-OcAgentExists finds a saved agent' {
    Save-OcAgent -Name 'helper' -Model 'claude-cli/claude-sonnet-5-5' -Channels @('terminal') | Out-Null
    Test-OcAgentExists 'helper' | Should -BeTrue
    Test-OcAgentExists 'other' | Should -BeFalse
  }
}

Context 'Preflight and models' {
  It 'Invoke-Preflight passes for a subscription login' {
    $env:STUB_LOGIN = 'subscription'
    Invoke-Preflight | Should -BeTrue
  }
  It 'Invoke-Preflight warns about an API-key login and stops on No' {
    $env:STUB_LOGIN = 'api'
    Mock Read-Line { 'n' }
    Invoke-Preflight | Should -BeFalse
  }
  It 'Invoke-Preflight fails when not logged in and the user declines to log in' {
    $env:STUB_LOGIN = 'none'
    Mock Read-Line { 'n' }
    Invoke-Preflight | Should -BeFalse
  }
  It 'Get-FirstOkModel returns the first working model' {
    Get-FirstOkModel | Should -Be 'claude-cli/claude-sonnet-5-5'
  }
  It 'Get-FirstOkModel returns nothing when no model works' {
    $env:STUB_WORKING = ''
    Get-FirstOkModel | Should -BeNullOrEmpty
  }
  It 'Test-AllModels marks a hung model as failed with a timed out reason' {
    $env:STUB_HANG = 'claude-opus-5-5'; $env:CLAW_TEST_TIMEOUT = '2'
    $rows = Test-AllModels
    ($rows | Where-Object Model -eq 'claude-cli/claude-opus-5-5').Reason | Should -BeLike '*timed out*'
    ($rows | Where-Object Model -eq 'claude-cli/claude-sonnet-5-5').Status | Should -Be 'ok'
  }
}
}

Describe 'failure hints' {
  It 'low host memory gets a plain-words hint' {
    Get-FailReason '{"error":{"message":"Host memory is too low for another CLI live session."}}' | Should -BeLike '*Close some programs*'
  }
  It 'a Windows locked-file cleanup error gets a plain-words hint' {
    Get-FailReason '"message": "Agent exec cleanup failed: EBUSY: resource busy or locked, unlink x"' | Should -BeLike '*antivirus*'
  }
}

Describe 'answered but temp cleanup failed (OpenClaw 2026.11 on Windows)' {
  BeforeEach {
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('claw-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $script:Tmp | Out-Null
    $script:H = New-TestEnv -Tmp $script:Tmp
  }
  AfterEach { Remove-Item Env:STUB_CLEANUP_FAIL -ErrorAction SilentlyContinue; Restore-TestEnv; Remove-Item -Recurse -Force $script:Tmp -ErrorAction SilentlyContinue }
  It 'counts a model that answered even though OpenClaw could not delete its temp folder' {
    $env:STUB_CLEANUP_FAIL = 'claude-sonnet-5-5'
    (Test-OcModel -Model 'claude-cli/claude-sonnet-5-5' -TimeoutSec 5).Ok | Should -BeTrue
  }
  It 'still fails a model that did not answer' {
    $env:STUB_CLEANUP_FAIL = 'claude-sonnet-5-5'
    (Test-OcModel -Model 'claude-cli/claude-opus-5-5' -TimeoutSec 5).Ok | Should -BeFalse
  }
  It 'needs both a reply and a cleanup error' {
    Test-AnsweredButCleanupFailed '"final": "OK", "error": {"kind": "cleanup"}' | Should -BeTrue
    Test-AnsweredButCleanupFailed '"final": "", "error": {"kind": "cleanup"}' | Should -BeFalse
    Test-AnsweredButCleanupFailed '"final": "OK", "error": {"kind": "exception"}' | Should -BeFalse
  }
}
