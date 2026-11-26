# Installation

QuickClaw has **two editions that behave identically**. Pick one.

| Edition | Folder | Needs | Works on |
| --- | --- | --- | --- |
| PowerShell | `powershell/` | nothing extra | Windows (PowerShell 5.1 or 7); PowerShell 7 on Mac/Linux |
| Node.js | `node/` | Node.js 18 or newer | Windows, Mac, Linux |

OpenClaw itself needs Node.js, so if OpenClaw is installed you already have it.

## Step 1: Install OpenClaw

1. Follow the install guide at <https://docs.openclaw.ai>.
2. Open a terminal and check: `openclaw --version`. It should print a version (this wiki was verified against 2026.10.7).
3. If the command is "not found", close and reopen the terminal, then try again.

## Step 2: Install Claude Code

1. Install it from <https://claude.com/claude-code>.
2. Check: `claude --version` (verified against 2.1.282).

## Step 3: Log in to Claude Code with your subscription

1. Run `claude auth login`.
2. A browser opens. Sign in with the Claude account that has your **Pro or Max** plan.
3. Check: `claude auth status --text`. For a subscription you will see a line like `Login method: Claude Pro account`.

> Do **not** use an API key. If Claude Code is logged in with a key, or `ANTHROPIC_API_KEY` is set in your environment, QuickClaw warns you, because that bills per use.

QuickClaw can also offer to run the login for you if it finds you are logged out.

## Step 4: Get QuickClaw

Either:

- Download the ZIP from the GitHub repo (green **Code** button, then **Download ZIP**) and unzip it, or
- `git clone https://github.com/MichaelCodeToLimit/QuickClaw.git`

Keep the `powershell` or `node` folder **together** (the scripts use files next to them).

## Step 5: Start it

**PowerShell edition (Windows)**

- Double-click `powershell\claw-setup.bat`, or
- In a terminal: `pwsh powershell/claw-setup.ps1` (add `-Mode simple` or `-Mode advanced` to skip the first question).

**Node.js edition**

- Windows: double-click `node\claw-setup.bat`.
- Mac: double-click `node/claw-setup.command`. The first time macOS may say it cannot be opened: right-click it, choose **Open**, then **Open** again. If double-click does nothing, run `chmod +x claw-setup.command`.
- Any system: `node node/bin/quickclaw.mjs setup` (add `--mode simple` or `--mode advanced`).

If Node.js is missing, the Windows launcher tells you to install it from <https://nodejs.org> and waits.

## Step 6: Next

Go to [Simple Setup](Simple-Setup.md).

## Mac

Download **quickclaw-mac.zip** from the website. It is the Node.js edition without the Windows files, plus a Mac README.

1. Install OpenClaw, Claude Code (log in with `claude auth login`) and [Node.js](https://nodejs.org) 18 or newer.
2. Unzip and double-click `claw-setup.command`.
3. If macOS says it "cannot be opened", right-click it, choose **Open**, then **Open** again. Or in Terminal, from the folder: `xattr -dr com.apple.quarantine .` then `chmod +x claw-setup.command claw-customize.command`.

The launcher adds the usual places Node, OpenClaw and Claude Code are installed (Homebrew, `/usr/local`, `~/.local/bin`, nvm) to its PATH, because Finder starts it with a short one. **QuickClaw has not been tested on a Mac yet**, so please report anything that does not work.
