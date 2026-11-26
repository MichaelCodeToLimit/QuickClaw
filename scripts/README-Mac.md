# QuickClaw for Mac

Sets up an [OpenClaw](https://docs.openclaw.ai) agent on your **Claude subscription** by asking a few questions. It only saves a Claude model after sending it a real test message, so you never end up with a model that does not work.

> **AI disclaimer:** QuickClaw was made with AI (Claude). It may contain mistakes and comes with no warranty. Back up your OpenClaw settings and use it at your own risk. It has **not been tested on a Mac yet**.

## What you need

1. [OpenClaw](https://docs.openclaw.ai) installed.
2. [Claude Code](https://claude.com/claude-code) installed and logged in with your subscription. In Terminal: `claude auth login`.
3. [Node.js](https://nodejs.org) 18 or newer (OpenClaw already needs it). No other packages.

## Run it

1. Unzip this folder and keep it together.
2. Double-click **`claw-setup.command`**.

### If macOS says it "cannot be opened"

Files downloaded from the web are blocked until you allow them. Pick one:

- Right-click `claw-setup.command`, choose **Open**, then **Open** again. Do the same once for `claw-customize.command` and `claw-uninstall.command`.
- Or in Terminal, from this folder:

```
xattr -dr com.apple.quarantine .
chmod +x claw-setup.command claw-customize.command claw-uninstall.command
```

### Or run it from Terminal

```
cd path/to/quickclaw-mac
node bin/quickclaw.mjs setup
node bin/quickclaw.mjs setup --mode advanced
node bin/quickclaw.mjs customize
```

## After setup

The window stays open so you can read the result. Start the OpenClaw Gateway with `openclaw gateway run`, then talk to your agent with `openclaw agent --agent NAME --message "Hello"`.

To change an agent later, double-click `claw-customize.command`. To remove agents, double-click `claw-uninstall.command`.

## More

Full step-by-step guides, safety details and troubleshooting: https://quickclaw.onrender.com

MIT licence, see `LICENSE`.
