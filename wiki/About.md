# About QuickClaw

**QuickClaw is a setup wizard that creates an [OpenClaw](https://docs.openclaw.ai) agent that runs on your Claude subscription, with no API key and no per-message bill.** It asks a few plain questions, sends every Claude model a real test message, and saves an agent only with a model that actually answered.

- **Version:** 0.1.0 (first public release)
- **License:** MIT
- **Source:** <https://github.com/MichaelCodeToLimit/QuickClaw>
- **Downloads:** <https://github.com/MichaelCodeToLimit/QuickClaw/releases>
- **Website:** <https://quickclaw.onrender.com>

> **AI disclaimer:** QuickClaw was made with AI (Claude). It may contain mistakes and comes with no warranty. Back up your OpenClaw settings and use it at your own risk.

## Why it exists

OpenClaw can run on a Claude subscription through Claude Code, but setting that up by hand means knowing the right commands, model names and options, and a wrong choice can leave a half-made agent or silently bill an API key. QuickClaw does those steps for you, checks that the result really works, and explains every problem in plain words.

## What it does

- **Two ways to set up.** **Simple** is about four screens. **Advanced** lets you pick the main model, fallback models, chat apps, workspace folder, personality and autostart.
- **Tests before it saves.** A quick direct check, then a real test message through OpenClaw, for Fable 5.2, Opus 5.5, Sonnet 5.5 and Haiku 5.5. A model that does not answer is never saved. While you answer questions, the tests run in the background.
- **Keeps your settings safe.** Your OpenClaw settings are backed up first and restored if anything fails or you press Ctrl+C.
- **Starts the Gateway and opens a chat window.** When the agent is ready it starts OpenClaw's Gateway (asking first) and opens a chat window for it. If the Gateway is already running, it asks before stopping it, because OpenClaw can only change agents while it is stopped, and starts it again afterwards.
- **Chat apps, in plain steps.** For Telegram, Discord, Slack, WhatsApp and Signal it prints the exact steps, asks for the token or number itself, installs the OpenClaw add-on (npm first, then ClawHub) and, for WhatsApp, shows the QR code. If another agent already uses that chat account it says so and offers a separate account, terminal only, or cancel.
- **Explains every blocker.** Claude Code missing or signed out, an API key instead of a subscription, no paid plan, a plan limit (with the time it resets), a low-memory computer, a locked temp file. Each one gets numbered steps.
- **Customise tool.** Change an agent's main model, fallbacks, personality, chat apps or autostart later.
- **Uninstall tool.** Remove one agent, all agents made by QuickClaw, or reset OpenClaw (needed for the last agent, which OpenClaw refuses to delete).

## Two editions, same behaviour

| | PowerShell edition | Node.js edition |
|---|---|---|
| Runs on | Windows (PowerShell 5.1 and 7) | Windows, macOS, Linux |
| Needs | nothing extra | Node.js 18 or newer |
| Start with | `claw-setup.bat` | `claw-setup.bat` or `claw-setup.command` |

Each edition also has `claw-customize` and `claw-uninstall` launchers. Both are built from the same specification and tested against the same fake programs, so they behave the same.

## What you need

1. A **Claude Pro or Max** subscription. A free Claude account cannot run Claude Code.
2. **Claude Code**, signed in to that account.
3. **OpenClaw**.

See [Installation](Installation.md). QuickClaw tells you exactly what is missing if something is not ready.

## How a setup goes

1. It checks OpenClaw and Claude Code are installed and Claude Code is signed in to a **subscription** (not an API key).
2. It starts testing the models in the background.
3. You name the agent and choose where you will talk to it.
4. If you choose a chat app, it shows the steps and asks for the token.
5. It shows what it will create and waits for your yes.
6. It backs up your settings, stops the Gateway if needed, creates the agent, and starts the Gateway again.
7. It links WhatsApp (QR code) if you chose it, then opens a chat window.

Details: [Simple Setup](Simple-Setup.md), [Advanced Setup](Advanced-Setup.md), [How Models Are Tested](How-Models-Are-Tested.md).

## Safety and privacy

- A model is saved **only after a real test message gets an answer**.
- Your OpenClaw settings are **backed up before every change** and restored on failure or Ctrl+C. See [Backups and Safety](Backups-and-Safety.md).
- QuickClaw makes **no network requests of its own** and has no telemetry. It only runs the `claude` and `openclaw` programs on your computer. Anything downloaded (chat-app add-ons) is downloaded by OpenClaw from npm or ClawHub.
- Tokens you type are passed straight to OpenClaw. **QuickClaw does not save them.**
- It never stops the Gateway, resets OpenClaw or deletes anything without asking, and it never touches the OpenClaw or Claude Code installations themselves.
- It refuses unsafe characters in names and folders, and never replaces an existing agent.

## Status: what is and is not verified

This is a first release. Setup, model tests, the Gateway, chatting, **WhatsApp end to end**, stopping and restarting the Gateway, and removing agents were checked on a real OpenClaw 2026.11.10 on Windows 11. Telegram, Discord, Slack and Signal, the other chat apps, and macOS and Linux have **not** been tried on real accounts or machines. The honest list is on [What Is Verified](What-Is-Verified.md).

## Known limits

- English only (translation files are supported but none are shipped).
- Ctrl+C rollback is in setup but not in the customise tool.
- Resetting OpenClaw (used to remove the last agent) clears all its settings, sign-ins and chats, including a WhatsApp link.

## Help and contributing

- Something wrong? Read [Troubleshooting](Troubleshooting.md) and the [FAQ](FAQ.md), then open an issue at <https://github.com/MichaelCodeToLimit/QuickClaw/issues> with what you saw.
- Want to change it? See [Development](Development.md) for how to run the tests and the rules the code follows.
- How it works inside: [Under the Hood](Under-the-Hood.md) and [Files and Folders](Files-and-Folders.md).

QuickClaw is not made by or affiliated with Anthropic or the OpenClaw project.
