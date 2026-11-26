# QuickClaw, Node.js edition

Sets up an [OpenClaw](https://docs.openclaw.ai) agent on your **Claude subscription** by asking a few questions. It only saves a Claude model after sending it a real test message, so you never end up with a model that does not work.

> **AI disclaimer:** QuickClaw was made with AI (Claude). It may contain mistakes and comes with no warranty. Back up your OpenClaw settings and use it at your own risk.

## What you need

1. [OpenClaw](https://docs.openclaw.ai) installed.
2. [Claude Code](https://claude.com/claude-code) installed and logged in with your subscription: `claude auth login`.
3. Node.js 18 or newer (OpenClaw already needs it). No other packages.

## Run it

Keep this folder together.

- **Windows:** double-click `claw-setup.bat`.
- **Mac:** double-click `claw-setup.command`. The first time macOS may say it cannot be opened: right-click it, choose **Open**, then **Open** again. If nothing happens: `chmod +x claw-setup.command`.
- **Any system, from a terminal:**

```
node bin/quickclaw.mjs setup
node bin/quickclaw.mjs setup --mode advanced
node bin/quickclaw.mjs customize
```

To change an agent later, run `claw-customize.bat` / `claw-customize.command` (or the `customize` command above). To remove agents, run `claw-uninstall.bat` / `claw-uninstall.command` (or `node bin/quickclaw.mjs uninstall`).

The window stays open at the end so you can read the result. After setup, start the OpenClaw Gateway with `openclaw gateway run`, then talk to your agent with `openclaw agent --agent NAME --message "Hello"`.

## More

Full step-by-step guides, safety details and troubleshooting: https://quickclaw.onrender.com

MIT licence, see `LICENSE`.
