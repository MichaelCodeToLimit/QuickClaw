# Remove one agent, all agents made by QuickClaw, or every OpenClaw agent. Always asks first and backs up the config.
function Test-MadeByQuickClaw { param([string]$Name) return (Test-Path -LiteralPath (Get-AgentConfPath $Name)) }

function Invoke-UninstallFlow {
  if (-not (Test-OcInstalled)) { Write-GuideInstallOpenClaw; return 1 }
  $all = @(Get-OcAgentNames)
  if ($all.Count -eq 0) { Write-Say 'OpenClaw has no agents, so there is nothing to remove.'; return 0 }
  $mine = @($all | Where-Object { Test-MadeByQuickClaw $_ })
  Write-Say 'Agents found in OpenClaw:'
  foreach ($n in $all) { if (Test-MadeByQuickClaw $n) { Write-Host "  - $n  (made by QuickClaw)" } else { Write-Host "  - $n" } }

  $what = Read-Menu (Get-Text 'What do you want to remove?') @(
    (Get-Text 'One agent'), ((Get-Text 'All agents made by QuickClaw') + " ($($mine.Count))"), ((Get-Text 'Every OpenClaw agent') + " ($($all.Count))"), (Get-Text 'Cancel'))
  $targets = @()
  if ($what -eq 1) { $targets = @($all[(Read-Menu (Get-Text 'Which agent?') $all) - 1]) }
  elseif ($what -eq 2) { $targets = $mine }
  elseif ($what -eq 3) { $targets = $all }
  else { Write-Say 'Cancelled. Nothing was removed.'; return 0 }
  if ($targets.Count -eq 0) { Write-Say 'There are no agents made by QuickClaw. Nothing was removed.'; return 0 }

  # OpenClaw never deletes its last remaining agent. Removing every agent therefore means resetting OpenClaw itself.
  $wipesAll = ($targets.Count -ge $all.Count)
  Write-Host ''
  if ($wipesAll) { Write-Say 'These agents will be removed (by resetting OpenClaw):' } else { Write-Say 'These agents will be removed:' }
  foreach ($n in $targets) { Write-Host "  - $n" }
  if ($wipesAll) {
    Write-Say 'OpenClaw never deletes its last remaining agent, so removing every agent means resetting OpenClaw itself.'
    Write-Say 'A reset clears your OpenClaw settings, saved sign-ins and the chat history of ALL agents. OpenClaw and Claude Code stay installed. This cannot be undone. Your OpenClaw settings are backed up first.'
  } else { Write-Say 'Removing deletes each agent, its files and its chat history. This cannot be undone. Your OpenClaw settings are backed up first.' }
  if ($what -eq 3) {
    $typed = Read-Text (Get-Text 'Type DELETE ALL to confirm') ''
    if ($typed -cne 'DELETE ALL') { Write-Say 'Not confirmed. Nothing was removed.'; return 1 }
  } else {
    $q = 'Remove them now?'; if ($wipesAll) { $q = 'Reset OpenClaw now?' }
    if (-not (Read-YesNo (Get-Text $q) 'n')) { Write-Say 'Cancelled. Nothing was removed.'; return 1 }
  }

  $gw = Stop-GatewayForChange
  if (-not $gw.Ok) { return 1 }
  $backup = Backup-OcConfig
  Write-Say "Settings backed up to: $backup"

  if ($wipesAll) {
    if (-not (Reset-OpenClaw)) {
      Restart-GatewayIfStopped $gw.Stopped
      Write-Say 'OpenClaw could not be reset, so nothing was removed. Try: openclaw reset'
      return 1
    }
    foreach ($n in $targets) {
      Remove-Item -LiteralPath (Get-AgentConfPath $n) -Force -ErrorAction SilentlyContinue
      # The reset keeps the agents' own folders; they belong to agents that no longer exist.
      foreach ($d in @((Join-Path (Join-Path (Join-Path (Get-UserHome) '.openclaw') 'agents') $n), (Join-Path (Join-Path (Get-UserHome) '.openclaw') "workspace-$n"))) {
        Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue
      }
    }
    Write-Host ''
    Write-Say ('Removed: ' + ($targets -join ', ') + '. OpenClaw was reset.')
    Write-Say 'The Gateway is left stopped. Your next QuickClaw setup starts it again.'
    return 0
  }

  $removed = @(); $failed = @()
  foreach ($n in $targets) {
    if (Remove-OcAgent $n) {
      $removed += $n; Remove-Item -LiteralPath (Get-AgentConfPath $n) -Force -ErrorAction SilentlyContinue
      # Windows sometimes refuses to move part of the agent's folder to the Recycle Bin and leaves it behind.
      $left = Join-Path (Join-Path (Join-Path (Get-UserHome) '.openclaw') 'agents') $n
      if (Test-Path -LiteralPath $left) {
        Remove-Item -LiteralPath $left -Recurse -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $left) { Write-Say "OpenClaw left a folder behind that could not be deleted. It is safe to delete by hand: $left" }
      }
    } else { $failed += $n }
  }
  Restart-GatewayIfStopped $gw.Stopped
  Write-Host ''
  if ($removed.Count) { Write-Say ('Removed: ' + ($removed -join ', ')) }
  if ($failed.Count) {
    Write-Say ('Could not remove: ' + ($failed -join ', ') + '. Try: openclaw agents delete NAME')
    Write-Say 'OpenClaw never deletes its last remaining agent. To start completely fresh, run: openclaw reset  (it asks what to clear and offers a backup first).'
    return 1
  }
  return 0
}
