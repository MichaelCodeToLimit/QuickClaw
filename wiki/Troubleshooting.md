# Troubleshooting

## The window closes immediately

Run it from a terminal instead of double-clicking, so you can read the message:

- Node: `node node/bin/quickclaw.mjs setup`
- PowerShell: `pwsh powershell/claw-setup.ps1` (or `powershell` for Windows PowerShell)

The `.bat` launchers pause on errors, so a message normally stays visible.

## "Node.js is required"

Install it from <https://nodejs.org> (version 18 or newer) and run again. Or use the PowerShell edition, which needs nothing extra.

## "OpenClaw is not installed" or "Claude Code is not installed"

Install them (see [Installation](Installation.md)), close and reopen the terminal so the new command is found, then run again. Check with `openclaw --version` and `claude --version`.

## "Claude Code is not logged in"

Run `claude auth login`, or answer **Y** when the wizard offers to do it. Check with `claude auth status --text`.

## "Claude Code is using an API key"

You are logged in with a key, or `ANTHROPIC_API_KEY` is set. That bills per use. To use your subscription: remove the variable (`$env:ANTHROPIC_API_KEY=$null` in PowerShell) and run `claude auth login` with your Claude account.

## Every model fails

Read the reason next to each model.

- `requires usage credits` or `not available on this plan`: that model is not in your plan. Others may work.
- `timed out`: OpenClaw is slow to start. Set a longer limit, e.g. `$env:CLAW_TEST_TIMEOUT=240` (PowerShell) or `CLAW_TEST_TIMEOUT=240` (Mac/Linux), then run again.
- Everything fails fast: run `claude auth status --text` and confirm you are logged in. Try `openclaw agent exec "hi" --model claude-cli/claude-sonnet-5-5 --isolated --no-auth-env-only` by hand to see OpenClaw's own error.

## The test takes minutes

Normal. Each model test takes about 40 to 50 seconds because OpenClaw starts up each time. Simple mode stops at the first model that works.

## "An agent with that name already exists"

Pick another name. QuickClaw never overwrites an agent. To remove the old one: `openclaw agents delete NAME --force` (this removes its workspace, to the Recycle Bin on Windows).

## "That folder name has characters that are not allowed"

Advanced mode refuses folder names containing `"` `%` `&` `|` `<` `>` `^` `` ` `` or line breaks. Use a simpler folder name.

## "Setup failed. Your previous OpenClaw settings were restored."

One of the OpenClaw commands failed (its own message is just above). Your settings are back as they were. Fix what OpenClaw reported (for example a wrong chat-app token) and run again. Backups are in `~/.quickclaw/backups/`.

## The agent does not answer

`openclaw agent --agent NAME ...` needs the Gateway running. Start it with `openclaw gateway run` in another terminal. Starting the Gateway also brings your other OpenClaw agents and chat apps online.

## Mac: "cannot be opened"

Right-click `claw-setup.command`, choose **Open**, then **Open**. If nothing happens: `chmod +x claw-setup.command`.

## The colours or box characters look broken

Use Windows Terminal or a current terminal. Very old console windows may not show colours; the wizard still works. Plain mode (`CLAW_TEST=1`) turns styling off.

## Undo everything QuickClaw did

Restore the backup (see [Backups and Safety](Backups-and-Safety.md)) and/or delete the agent with `openclaw agents delete NAME --force`.

## "Cannot admit agents.create ... requires exclusive offline state ownership"

OpenClaw can only add or delete an agent while its Gateway is stopped. QuickClaw now asks to stop it, makes the change, and starts it again. If you stop it yourself instead: `openclaw gateway stop`, or end the `openclaw gateway run` program in Task Manager, then run QuickClaw again.
