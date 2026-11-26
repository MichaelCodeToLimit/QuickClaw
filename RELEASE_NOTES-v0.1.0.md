# QuickClaw v0.1.0

First release. QuickClaw is a wizard that sets up an OpenClaw agent on your **Claude subscription** (no API key). It saves a model only after a real test message gets an answer.

**Downloads (attached):** `quickclaw.zip` (everything), `quickclaw-powershell.zip`, `quickclaw-node.zip`, `quickclaw-mac.zip`.

## What it does
- Simple and Advanced modes, in two editions with identical behaviour: PowerShell (Windows PowerShell 5.1 and 7) and Node.js (Windows, macOS, Linux).
- Tests the Claude models first (fast screen, then a real test through OpenClaw) and only saves one that answers.
- Backs up your OpenClaw settings first and restores them if anything fails or you press Ctrl+C.
- Starts the Gateway for you and opens a chat window for the new agent.
- Chat apps: it explains each app step by step, asks for the token itself, installs the add-on automatically (npm, then ClawHub) and shows the WhatsApp QR code.
- Plain-words help for every blocker: Claude Code missing or signed out, an API key instead of a subscription, a plan limit (with the reset time), low memory, and more.
- A customise tool and an uninstall tool (one agent, all QuickClaw agents, or reset OpenClaw).

## Verified and not verified
Seen working on a real OpenClaw 2026.11.10: setup, model tests, the Gateway, chatting, **WhatsApp end to end**, stopping and restarting the Gateway around changes, and removing agents. **Not yet tried on real accounts:** Telegram, Discord, Slack, Signal. macOS and Linux are untested. Details: the wiki page "What Is Verified".

## Needs
A Claude **Pro or Max** subscription, Claude Code, and OpenClaw installed.
