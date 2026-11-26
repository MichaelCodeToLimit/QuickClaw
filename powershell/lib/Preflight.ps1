# Invoke-Preflight: Claude Code installed and logged in on a subscription; OpenClaw installed.
function Invoke-Preflight {
  if (-not (Test-OcInstalled)) { Write-GuideInstallOpenClaw; return $false }
  if (-not (Test-ClaudeInstalled)) { Write-GuideInstallClaude; return $false }
  $kind = Get-ClaudeLoginKind
  if ($kind -eq 'none') {
    Write-GuideLoginIntro
    if (-not (Read-YesNo (Get-Text 'Sign in to Claude now?') 'y')) { Write-GuideLoginManual $false; return $false }
    $p = Start-Process -FilePath (Get-Exe 'claude') -ArgumentList 'auth login' -NoNewWindow -Wait -PassThru
    if ($p.ExitCode -ne 0) { Write-GuideLoginManual $true; return $false }
    $kind = Get-ClaudeLoginKind
    if ($kind -eq 'none') { Write-GuideLoginManual $true; return $false }
    Write-Say 'Signed in. Continuing with the agent setup.'
  }
  if ($kind -eq 'api') {
    Write-Say 'Claude Code is using an API key, which bills per use. This tool is meant for a Claude subscription.'
    if (Read-YesNo (Get-Text 'Continue anyway?') 'n') { return $true }
    Write-GuideApiKey
    return $false
  }
  Write-Say "Using your Claude subscription. Agent use counts toward your plan's usage limits."
  return $true
}
