# Removing agents (uninstall tool)

Run the uninstall tool to delete agents you no longer want.

- PowerShell: double-click `powershell\claw-uninstall.bat`, or `pwsh powershell/claw-uninstall.ps1`.
- Node.js: double-click `node\claw-uninstall.bat` (Windows) or `claw-uninstall.command` (Mac), or `node node/bin/quickclaw.mjs uninstall`.

## What it offers
1. **One agent**: pick it from the list.
2. **All agents made by QuickClaw**: leaves agents you made some other way alone.
3. **Every OpenClaw agent**: you must type `DELETE ALL` exactly.
4. **Cancel**.

The list marks agents made by QuickClaw. You always see exactly which agents will go, and you must confirm. **Removing deletes the agent, its files and its chat history, and cannot be undone.**

## What it does
1. Stops the OpenClaw Gateway if it is running (OpenClaw can only delete agents while it is stopped), after asking.
2. Backs up your OpenClaw settings (the path is shown).
3. Runs `openclaw agents delete NAME --force` for each agent and removes QuickClaw's saved settings for it.
4. Starts the Gateway again.
5. Lists what was removed and anything that failed.

It never removes OpenClaw or Claude Code themselves, only agents.
