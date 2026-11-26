# UI, text and conf helpers. Prompts go to the host; answers are returned.
function Get-UserHome { if ($env:USERPROFILE) { return $env:USERPROFILE } else { return $env:HOME } }
function Get-ClawRoot { if ($env:CLAW_ROOT) { return $env:CLAW_ROOT } else { return (Split-Path -Parent $PSScriptRoot) } }

function Get-Text {
  param([string]$En)
  if ($env:CLAW_LANG -and $env:CLAW_LANG -ne 'en') {
    $f = Join-Path (Join-Path (Get-ClawRoot) 'lang') "$($env:CLAW_LANG).txt"
    if (Test-Path -LiteralPath $f) {
      foreach ($line in [IO.File]::ReadAllLines($f)) {
        $parts = $line -split "`t", 2
        if ($parts.Count -eq 2 -and $parts[0] -eq $En) { return $parts[1] }
      }
    }
  }
  return $En
}
function Write-Say { param([string]$En) Write-Host (Get-Text $En) }
function Write-Tip { param([string]$En) Write-Host ('Tip: ' + (Get-Text $En)) }

# ---- style (interactive terminals only; plain mode stays unstyled)
# Non-ASCII glyphs are built from code points so the file survives Windows PowerShell 5.1.
$script:Esc = [string][char]27
# Some older Windows consoles cannot draw the bullet, so fall back to a plain asterisk there.
$script:Bullet = [string][char]0x2A
if ($env:WT_SESSION -or ($PSVersionTable.PSEdition -eq 'Core' -and -not $IsWindows)) { $script:Bullet = [string][char]0x2022 }
$script:G = @{ Diamond = $script:Bullet; Bar = [string][char]0x2502; On = $script:Bullet; Off = [string][char]0x00B7; End = [string][char]0x2514; Block = [string][char]0x2588 }
function Enable-Vt {
  if ($script:VtDone) { return }
  $script:VtDone = $true
  try {
    Add-Type -Namespace QuickClaw -Name Vt -MemberDefinition '[DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int h); [DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr h, out int m); [DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr h, int m);' -ErrorAction Stop
    $h = [QuickClaw.Vt]::GetStdHandle(-11); $m = 0
    if ([QuickClaw.Vt]::GetConsoleMode($h, [ref]$m)) { [void][QuickClaw.Vt]::SetConsoleMode($h, ($m -bor 4)) }
  } catch { }
}
function Format-Col { param([int]$N, [string]$T) return "$($script:Esc)[38;5;${N}m$T$($script:Esc)[0m" }
function Format-Green { param([string]$T) return (Format-Col 46 $T) }
function Format-Dim { param([string]$T) return "$($script:Esc)[2m$T$($script:Esc)[0m" }
function Format-Bold { param([string]$T) return "$($script:Esc)[1m$T$($script:Esc)[0m" }

function Show-Banner {
  param([string]$Subtitle = 'AGENT SETUP WIZARD')
  if (Test-PlainMode) { return }
  Enable-Vt
  $font = @{
    C = @(' ####', '#    ', '#    ', '#    ', ' ####'); L = @('#    ', '#    ', '#    ', '#    ', '#####')
    A = @(' ### ', '#   #', '#####', '#   #', '#   #'); W = @('#   #', '#   #', '# # #', '## ##', '#   #')
    Q = @(' ### ', '#   #', '# # #', '#  # ', ' ## #'); U = @('#   #', '#   #', '#   #', '#   #', ' ### ')
    I = @('#####', '  #  ', '  #  ', '  #  ', '#####'); K = @('#   #', '#  # ', '###  ', '#  # ', '#   #')
  }
  $greens = 22, 28, 34, 40, 46
  [Console]::Write("`n")
  for ($r = 0; $r -lt 5; $r++) {
    $row = foreach ($ch in 'QUICKCLAW'.ToCharArray()) { Format-Col $greens[$r] ($font[[string]$ch][$r].Replace('#', $script:G.Block)) }
    [Console]::Write(' ' + ($row -join '  ') + "`n")
  }
  [Console]::Write("`n   " + (Format-Dim (($Subtitle.ToCharArray()) -join ' ')) + "`n`n")
}

function Test-PlainMode { return (($env:CLAW_TEST -eq '1') -or [Console]::IsInputRedirected) }
function Assert-Terminal {
  if (($env:CLAW_TEST -eq '1') -or (-not [Console]::IsInputRedirected)) { return }
  Write-Host (Get-Text 'This wizard needs a terminal. Run it from a terminal window.')
  exit 2
}
function Read-Line {
  $l = [Console]::In.ReadLine()
  if ($null -eq $l) { return '' }
  return $l
}

# Read-Menu "prompt" @("a","b") -> 1-based number
function Read-Menu {
  param([string]$Prompt, [string[]]$Options)
  $n = $Options.Count
  if (Test-PlainMode) {
    Write-Host $Prompt
    for ($j = 1; $j -le $n; $j++) { Write-Host ("  $j) " + $Options[$j - 1]) }
    $v = 0
    if (-not [int]::TryParse((Read-Line), [ref]$v) -or $v -lt 1 -or $v -gt $n) { $v = 1 }
    return $v
  }
  Enable-Vt
  $e = $script:Esc; $g = $script:G
  $sel = 1; $first = $true
  [Console]::Write("$e[?25l" + (Format-Green "$($g.Diamond) ") + (Format-Bold $Prompt) + "`n")
  try {
    while ($true) {
      if (-not $first) { [Console]::Write("$e[$($n + 1)A") }
      $first = $false
      for ($i = 1; $i -le $n; $i++) {
        if ($i -eq $sel) { $line = (Format-Green "$($g.On) ") + (Format-Bold $Options[$i - 1]) } else { $line = Format-Dim "$($g.Off) $($Options[$i - 1])" }
        [Console]::Write("$e[2K" + (Format-Green "$($g.Bar) ") + $line + "`n")
      }
      [Console]::Write("$e[2K" + (Format-Green $g.End) + "`n")
      $k = [Console]::ReadKey($true)
      if ($k.Key -eq 'UpArrow') { if ($sel -gt 1) { $sel-- } }
      elseif ($k.Key -eq 'DownArrow') { if ($sel -lt $n) { $sel++ } }
      elseif ($k.Key -eq 'Enter') { return $sel }
      elseif ($k.KeyChar -ge '1' -and $k.KeyChar -le '9' -and ([int][string]$k.KeyChar) -le $n) { $sel = [int][string]$k.KeyChar }
    }
  } finally { [Console]::Write("$e[?25h") }
}

function Read-YesNo {
  param([string]$Prompt, [string]$Default = 'y')
  $hint = '[Y/n]'; if ($Default -eq 'n') { $hint = '[y/N]' }
  if (Test-PlainMode) { Write-Host "$Prompt $hint " -NoNewline } else { Enable-Vt; [Console]::Write((Format-Green "$($script:G.Diamond) ") + (Format-Bold $Prompt) + ' ' + (Format-Dim $hint) + ' ') }
  $a = Read-Line
  if ($a -eq '') { $a = $Default }
  return ($a -match '^[Yy]')
}

function Read-Text {
  param([string]$Prompt, [string]$Default = '')
  if (Test-PlainMode) {
    if ($Default -ne '') { Write-Host "$Prompt [$Default]: " -NoNewline } else { Write-Host "${Prompt}: " -NoNewline }
  } else {
    Enable-Vt
    $d = ''; if ($Default -ne '') { $d = ' ' + (Format-Dim "[$Default]") }
    [Console]::Write((Format-Green "$($script:G.Diamond) ") + (Format-Bold $Prompt) + $d + ': ')
  }
  $a = Read-Line
  if ($a -eq '') { return $Default }
  return $a
}

$script:Utf8 = New-Object System.Text.UTF8Encoding($false)
function Set-Conf {
  param([string]$Key, [string]$Value)
  $f = $env:CLAW_CONF
  if (-not $f) { throw 'CLAW_CONF not set' }
  New-Item -ItemType Directory -Force (Split-Path -Parent $f) | Out-Null
  $lines = @()
  if (Test-Path -LiteralPath $f) { $lines = @([IO.File]::ReadAllLines($f) | Where-Object { -not $_.StartsWith("$Key=") }) }
  $lines += "$Key=$Value"
  $tmp = "$f.tmp.$PID"
  [IO.File]::WriteAllText($tmp, (($lines -join "`n") + "`n"), $script:Utf8)
  Move-Item -LiteralPath $tmp -Destination $f -Force
}
function Get-Conf {
  param([string]$Key)
  $f = $env:CLAW_CONF
  if (-not $f -or -not (Test-Path -LiteralPath $f)) { return '' }
  $hit = @([IO.File]::ReadAllLines($f) | Where-Object { $_.StartsWith("$Key=") })
  if ($hit.Count -eq 0) { return '' }
  return $hit[-1].Substring($Key.Length + 1)
}
# ---- Plain, numbered help for every "cannot continue" moment (same wording as the Node edition) ----
$script:NeedPlan = 'You need a paid Claude plan (Pro or Max). A free Claude account cannot run Claude Code. See plans: https://claude.com/pricing'
function Write-GuideLines { param([string[]]$Lines) foreach ($l in $Lines) { if ($l -eq '') { Write-Host '' } else { Write-Say $l } } }
function Write-GuideInstallOpenClaw {
  Write-GuideLines @(
    'OpenClaw is not installed on this computer yet, and QuickClaw sets up agents for it.',
    'To install it:',
    '  1. Install Node.js 22 or newer from https://nodejs.org (skip if you already have it).',
    '  2. Open a NEW terminal window.',
    '  3. Run: npm install -g openclaw@latest',
    '  4. Run QuickClaw again.',
    'Help: https://docs.openclaw.ai')
}
function Write-GuideInstallClaude {
  Write-GuideLines @(
    'Claude Code is not installed on this computer yet. QuickClaw uses it to sign in to your Claude account.',
    'To install it:',
    '  1. Go to https://claude.com/claude-code and follow the install steps for your system',
    '     (or, if you have Node.js, run: npm install -g @anthropic-ai/claude-code).',
    '  2. Close this window and open a NEW terminal window.',
    '  3. Run QuickClaw again. It will then help you sign in.',
    $script:NeedPlan)
}
function Write-GuideLoginIntro {
  Write-GuideLines @(
    'Claude Code is not signed in to a Claude account yet. QuickClaw needs that to run your agent on your Claude subscription.',
    'Here is exactly what happens next:',
    '  1. Say Yes below. A page opens in your web browser (claude.ai). If it does not open, copy the web address shown in this window into your browser.',
    '  2. If it asks how to sign in, choose "Claude account with subscription" (not "Anthropic Console" or API).',
    '  3. Sign in with the email you use for Claude, then click Authorize.',
    '  4. Come back to this window. QuickClaw carries on by itself and starts the agent setup.',
    $script:NeedPlan,
    '')
}
function Write-GuideLoginManual {
  param([bool]$Failed)
  if ($Failed) {
    Write-Say 'The sign-in did not finish, so nothing was set up.'
    Write-Say 'Common reasons: the browser page was closed before you clicked Authorize, you signed in to a different account, or the account has no paid plan.'
  } else { Write-Say 'OK. Nothing was set up, because QuickClaw needs a signed-in Claude account.' }
  Write-GuideLines @(
    'To do it yourself, step by step:',
    '  1. In this terminal run: claude auth login',
    '  2. Choose "Claude account with subscription", sign in in your browser and click Authorize.',
    '  3. Check it worked: run claude auth status (it should show your email and your plan).',
    '  4. Run QuickClaw again.',
    $script:NeedPlan)
}
function Write-GuideApiKey {
  Write-GuideLines @(
    'Claude Code is signed in with an API key, not a Claude subscription.',
    'That means every message your agent sends is billed to your API account instead of being covered by your Claude plan.',
    'To switch to your subscription:',
    '  1. Remove the key. In PowerShell: Remove-Item Env:ANTHROPIC_API_KEY   (Mac/Linux: unset ANTHROPIC_API_KEY).',
    '     To remove it for good, delete ANTHROPIC_API_KEY from your environment variables (Windows: Start menu, search "environment variables").',
    '  2. Run: claude auth logout   then   claude auth login   and choose "Claude account with subscription".',
    '  3. Run QuickClaw again.',
    $script:NeedPlan)
}
# No model answered the test message. Read the reasons and say plainly which one applies. Rows: Model, Status, Reason.
# Fable asking for usage credits is normal on Pro, so it is never treated as the cause.
function Write-GuideNoModel {
  param($Rows = @())
  $reasons = @($Rows | Where-Object { ($_.Status -eq 'fail') -and ($_.Model -notmatch '(?i)fable') } | ForEach-Object { [string]$_.Reason })
  $all = $reasons -join "`n"
  $found = @()
  if (($all -match '(?i)(hit|reached) (your|the)[^\n.]{0,40}limit') -or ($all -match '(?i)usage limit')) {
    $when = ''; if ($all -match '(?i)resets?\s+([^\r\n·]+)') { $when = $Matches[1].Trim() }
    $found += 'Nothing is wrong with your setup. You have used up your Claude plan limit for now.'
    if ($when) { $found += "Your limit resets $when. Run QuickClaw again after that. See your usage: https://claude.ai/settings/usage" }
    else { $found += 'Try again later. See when it resets: https://claude.ai/settings/usage' }
  }
  if ($all -match '(?i)memory is too low') { $found += 'The computer is low on memory. Close other programs (many browser tabs use a lot), then run QuickClaw again.' }
  if ($all -match '(?i)not logged in|please run /login|invalid api key|authentication|\b401\b') { $found += 'Claude Code is not signed in, or the sign-in expired. Run: claude auth login   then run QuickClaw again.' }
  if ($found.Count -gt 0) { Write-GuideLines (@('') + $found + @('The reason shown next to each model above is where this comes from.')); return }
  Write-GuideLines @(
    '',
    'What this usually means, and what to do:',
    '  1. Your Claude plan does not include Claude Code. You need Pro or Max (a free account is not enough). Check your plan at https://claude.ai/settings/billing or see https://claude.com/pricing',
    '  2. You used up your plan limit for now. Check https://claude.ai/settings/usage and try again later.',
    '  3. Claude Code is signed in to a different account than you expect. Run: claude auth status. To switch accounts: claude auth logout, then claude auth login.',
    '  4. The computer is low on memory. Close other programs and run QuickClaw again.',
    'The reason shown next to each model above tells you which one applies.')
}

# ---- Chat apps: exactly what to do in each app to get what OpenClaw asks for next (same wording as the Node edition).
$script:ChannelSteps = @{
  telegram = @(
    'Telegram: you need a bot token. Takes about 1 minute.',
    '  1. Open Telegram and search for @BotFather (the one with the blue tick). Press Start.',
    '  2. Send: /newbot',
    '  3. Type a display name, then a username that ends in "bot" (for example MyHelper_bot).',
    '  4. BotFather replies with a token that looks like 123456789:ABCdef... Copy it.',
    '  5. Paste it when QuickClaw asks for the bot token in the next step.',
    '  6. When the agent is ready, open your new bot in Telegram, press Start and say hi.')
  discord = @(
    'Discord: you need a bot token and to add the bot to your server. Takes about 5 minutes.',
    '  1. Go to https://discord.com/developers/applications and click New Application. Name it.',
    '  2. Open the Bot tab, click Reset Token and copy the token. Keep it secret.',
    '  3. On the same tab turn ON "Message Content Intent" (under Privileged Gateway Intents) and Save.',
    '  4. Open OAuth2, then URL Generator. Tick "bot". Tick View Channels, Send Messages and Read Message History.',
    '  5. Open the generated link at the bottom, choose your server and click Authorize.',
    '  6. Paste the token when QuickClaw asks for it in the next step.')
  slack = @(
    'Slack: you need an app in your workspace and two tokens. Takes about 10 minutes.',
    '  1. Go to https://api.slack.com/apps, click Create New App, then From scratch. Pick your workspace.',
    '  2. Open Socket Mode and turn it on. Create an app-level token with the scope connections:write. Copy it (starts with xapp-).',
    '  3. Open OAuth & Permissions. Under Bot Token Scopes add: chat:write, app_mentions:read, im:history, im:read, im:write, channels:history.',
    '  4. Click Install to Workspace, then copy the Bot User OAuth Token (starts with xoxb-).',
    '  5. Open Event Subscriptions, turn it on, and subscribe to the bot events app_mention and message.im.',
    '  6. Open App Home and allow users to send messages from the Messages tab.',
    '  7. Paste the two tokens when QuickClaw asks for them in the next step.')
  whatsapp = @(
    'WhatsApp: you link it by scanning a QR code with your phone. No token is needed.',
    '  1. Have your phone ready with WhatsApp open.',
    '  2. QuickClaw installs the WhatsApp add-on for OpenClaw, creates the agent, starts the Gateway and shows a QR code in this window.',
    '  3. On your phone: Android: tap the three dots, then Linked devices, then Link a device.',
    '     iPhone: open Settings, then Linked devices, then Link a device.',
    '  4. Scan the QR code on this screen. Wait for it to say linked.')
  signal = @(
    'Signal: OpenClaw talks to Signal through signal-cli, which links like another device. Takes about 10 minutes.',
    '  1. Install signal-cli and Java (see https://github.com/AsamK/signal-cli). A spare phone number is best, so it does not mix with your own chats.',
    '  2. Link it to your Signal app: run signal-cli link -n QuickClaw. It prints a link or QR code.',
    '  3. On your phone: Signal, then Settings, then Linked devices, then + and scan it.',
    '  4. Enter the phone number you linked when QuickClaw asks for it in the next step.')
}
function Write-GuideChannel {
  param([string]$Channel)
  if (-not $script:ChannelSteps.ContainsKey($Channel)) { Write-Say "OpenClaw will ask for what $Channel needs in the next step. Help: https://docs.openclaw.ai"; return }
  Write-GuideLines (@('') + $script:ChannelSteps[$Channel] + @('Not sure? OpenClaw explains each question as it asks. Help: https://docs.openclaw.ai', ''))
}
# Shown right before the WhatsApp QR code appears.
function Write-GuideWhatsAppQr {
  Write-GuideLines @(
    'Next: a QR code appears below. Scan it with WhatsApp on your phone',
    '(Android: three dots, Linked devices, Link a device. iPhone: Settings, Linked devices, Link a device).',
    'If the QR code looks broken, make this window bigger and run: openclaw channels login --channel whatsapp')
}
