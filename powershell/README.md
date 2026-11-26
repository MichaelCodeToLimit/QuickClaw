# QuickClaw, PowerShell edition

Sets up an [OpenClaw](https://docs.openclaw.ai) agent on your **Claude subscription** by asking a few questions. It only saves a Claude model after sending it a real test message, so you never end up with a model that does not work.

> **AI disclaimer:** QuickClaw was made with AI (Claude). It may contain mistakes and comes with no warranty. Back up your OpenClaw settings and use it at your own risk.

## What you need

1. [OpenClaw](https://docs.openclaw.ai) installed.
2. [Claude Code](https://claude.com/claude-code) installed and logged in with your subscription: `claude auth login`.
3. Windows PowerShell 5.1 (already on Windows) or PowerShell 7. Nothing else to install.

## Run it

Keep this folder together.

- **Windows:** double-click `claw-setup.bat`.
- **From a terminal:**

```
powershell -ExecutionPolicy Bypass -File claw-setup.ps1
powershell -ExecutionPolicy Bypass -File claw-setup.ps1 -Mode advanced
powershell -ExecutionPolicy Bypass -File claw-customize.ps1
```

(Use `pwsh` instead of `powershell` for PowerShell 7, which also runs on Mac and Linux.)

To change an agent later, double-click `claw-customize.bat`. To remove agents, double-click `claw-uninstall.bat`.

The window stays open at the end so you can read the result. After setup, start the OpenClaw Gateway with `openclaw gateway run`, then talk to your agent with `openclaw agent --agent NAME --message "Hello"`.

## More

Full step-by-step guides, safety details and troubleshooting: https://quickclaw.onrender.com

MIT licence, see `LICENSE`.
