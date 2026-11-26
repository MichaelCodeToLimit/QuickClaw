<p align="center"><img src="assets/ai-disclaimer.svg" alt="Warning: this tool was made with AI" width="100%"></p>

> [!CAUTION]
> # ⚠️ AI DISCLAIMER
> **This tool was made with AI (Claude).** The code, scripts and docs were written by an AI assistant and may contain mistakes. It is provided **as is, with no warranty**. Read the code, back up your OpenClaw settings, and use it at your own risk.

# QuickClaw

Sets up an [OpenClaw](https://docs.openclaw.ai) agent on your **Claude subscription** by asking a few questions. It only saves a Claude model after sending it a real test message, so you never end up with a model that does not work.

## Documentation

Full step-by-step guides are in the [wiki folder](wiki/Home.md): [Installation](wiki/Installation.md), [Simple Setup](wiki/Simple-Setup.md), [Advanced Setup](wiki/Advanced-Setup.md), [Customise Tool](wiki/Customise-Tool.md), [Troubleshooting](wiki/Troubleshooting.md) and [FAQ](wiki/FAQ.md).

## Pick an edition

Both editions do exactly the same thing. Use whichever suits you.

| Edition | Runs on | You need | Start it |
| --- | --- | --- | --- |
| **PowerShell** (`powershell/`) | Windows (also PowerShell 7 on Mac and Linux) | nothing extra | double-click `powershell\claw-setup.bat` |
| **Node.js** (`node/`) | Windows, Mac, Linux | Node.js 18 or newer (OpenClaw already needs it) | double-click `node/claw-setup.bat` (Windows) or `node/claw-setup.command` (Mac), or run `node node/bin/quickclaw.mjs setup` |

## Features

- **Simple** (about 4 screens) or **Advanced** (every option, each with a tip)
- Uses OpenClaw's official **Claude CLI** route: your installed, logged-in Claude Code. QuickClaw never reads, copies or stores your Claude login
- Tests Claude models in order and keeps the best one that answers; failed models are shown with the reason and cannot be picked
- Fallback models, chat apps (Telegram, Discord, Slack, WhatsApp, Signal and more), workspace folder, personality, autostart
- A **customise tool** to change an agent later, with a backup of your OpenClaw settings first

## Before you start

1. Install [OpenClaw](https://docs.openclaw.ai) and [Claude Code](https://claude.com/claude-code).
2. Log in to Claude Code with your subscription: `claude auth login`.

## Run it

**PowerShell edition (Windows):** keep the `powershell` folder together and double-click **`claw-setup.bat`**. To change an agent later, double-click **`claw-customize.bat`**. From a terminal: `pwsh powershell/claw-setup.ps1 -Mode simple` (or `-Mode advanced`).

**Node.js edition:** keep the `node` folder together.

- Windows: double-click `claw-setup.bat` / `claw-customize.bat`.
- Mac: double-click `claw-setup.command` / `claw-customize.command`. The first time macOS may say it "cannot be opened": right-click it, choose **Open**, then **Open** again. If double-click does nothing: `chmod +x claw-setup.command`.
- Any system, from a terminal: `node bin/quickclaw.mjs setup [--mode simple|advanced]` and `node bin/quickclaw.mjs customize`.

## Simple or Advanced

- **Simple:** checks Claude Code, asks for a name and where you will talk to the agent (terminal or one chat app), then tests the models and picks the best working one for you.
- **Advanced:** you choose the main model, fallbacks, chat apps, workspace folder, personality and autostart.

## Change an agent later

The customise tool can re-test models (models can stop working after a plan or app update), change the main model, edit the personality, add a chat app, or turn on autostart. Your OpenClaw settings are backed up before each change and restored if it fails.

## About your subscription

Agent use counts toward your Claude plan's usage limits, so a busy agent can use them up faster than normal chatting. Anthropic's rules for third-party tools have changed several times in 2026. Read the current terms before leaving an agent running unattended. See [OpenClaw's Anthropic page](https://docs.openclaw.ai/providers/anthropic).

If Claude Code is logged in with an **API key** (or `ANTHROPIC_API_KEY` is set), QuickClaw warns you, because that bills per use.

## Where things are saved

- Your answers: `~/.quickclaw/agents/<name>.conf`
- Backups: `~/.quickclaw/backups/`
- The agent itself is created by OpenClaw in its own folders.

## Developing

- Node edition: `cd node && node --test` (no dependencies; uses Node's built-in test runner).
- PowerShell edition: `Invoke-Pester -Path powershell/tests` with [Pester 5](https://pester.dev), in PowerShell 7 or Windows PowerShell 5.1.
- Both use the fake `openclaw` and `claude` programs in `fakes/`. The OpenClaw commands used are in `docs/openclaw-commands.md`.

## License

MIT, see `LICENSE`.