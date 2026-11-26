# Customise Tool

Changes an agent you made with QuickClaw. It only touches what you ask it to change, and backs up your OpenClaw settings before each change.

## Start it

- PowerShell: double-click `powershell\claw-customize.bat`, or `pwsh powershell/claw-customize.ps1`.
- Node.js: double-click `node\claw-customize.bat` (Windows) or `claw-customize.command` (Mac), or `node node/bin/quickclaw.mjs customize`.

## Step by step

1. **Checks.** Same Claude Code and OpenClaw checks as setup.
2. **Pick the agent.** It lists agents made by QuickClaw (from `~/.quickclaw/agents/`). With one agent it is chosen for you. With none: "No agents made by QuickClaw were found."
3. **Menu**, repeated until you choose Quit:

| Choice | What it does |
| --- | --- |
| **Re-test models** | Tests all four models again. If your current main model still works, it says so. If not, it offers the models that work and changes the main model. Use this after a plan or app update. |
| **Change main model** | Tests all models, lists the working ones, and switches this agent to your pick (`openclaw config set agents.entries.NAME.model MODEL`). |
| **Edit personality** | Asks for one line and appends it to `SOUL.md` in the agent's workspace. Empty input does nothing. |
| **Add a chat app** | Pick from 12 apps. Binds it to the agent and runs OpenClaw's own `channels add` (you give the token to OpenClaw, not QuickClaw). |
| **Turn on autostart** | Runs `openclaw gateway install`. |
| **Quit** | Exits. |

## Safety

- A config backup is taken before changes that touch OpenClaw settings. If the OpenClaw command fails, the backup is restored automatically.
- Note: Ctrl+C rollback is built into setup but not yet into the customise tool.

## Not yet verified on a live system

Autostart, adding chat apps and the personality file were tested against fake OpenClaw programs but not against the real one. Changing the model was checked live on OpenClaw 2026.11.10. See [What Is Verified](What-Is-Verified.md).
