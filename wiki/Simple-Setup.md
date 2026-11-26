# Simple Setup, Step by Step

Simple mode is about four screens. It picks the best Claude model that actually answers, so you never choose one that fails.

Time: about **1 to 5 minutes**, mostly waiting for model tests (each test takes roughly 40 to 50 seconds because OpenClaw has to start up).

## Controls

The wizard opens with a green **QUICKCLAW** banner. Use **Up/Down** to move, **Enter** to choose, or press a number key. Press **Ctrl+C** at any time to stop; your OpenClaw settings are restored if anything was half done.

## Screen 1: How do you want to set up?

```
• How do you want to set up?
│ • Simple (recommended)
│ · Advanced
└
```

Choose **Simple**. (If you started with `--mode simple` this screen is skipped.)

## Automatic check: Claude Code and OpenClaw

Before asking anything, QuickClaw checks:

1. **OpenClaw is installed.** If not: "OpenClaw is not installed. Install it first (see docs.openclaw.ai), then run this again." and it stops.
2. **Claude Code is installed.** If not, it tells you where to get it and stops.
3. **You are logged in.**
   - Not logged in: it says so and asks **Log in now? [Y/n]**. Yes runs `claude auth login` for you.
   - Logged in with an API key: it warns and asks **Continue anyway? [y/N]** (default No).
   - Logged in with a subscription: you see "Using your Claude subscription. Agent use counts toward your plan's usage limits." and it carries on.

## Screen 2: Name your agent

```
• Name your agent [claw]:
```

- Press Enter to accept `claw`, or type a name.
- Allowed: letters, numbers, `-` and `_`. Nothing else.
- If an OpenClaw agent already has that name, it asks again. You get **3 tries**; after that nothing is saved.

## Screen 3: Where will you talk to your agent?

```
• Where will you talk to your agent?
│ • Terminal only
│ · Add a chat app
└
```

- **Terminal only:** no chat app. You talk to the agent from the command line.
- **Add a chat app:** a second menu lists Telegram, Discord, Slack, WhatsApp, Signal. Pick one. OpenClaw asks you for that app's token itself during creation; QuickClaw never sees or stores it.

## Automatic: model test

"Testing Claude models. This can take a few minutes..." QuickClaw tries the models best first and **stops at the first one that answers**:

1. `claude-cli/claude-fable-5-2`
2. `claude-cli/claude-opus-5-5`
3. `claude-cli/claude-sonnet-5-5`
4. `claude-cli/claude-haiku-5-5`

On a Pro plan, Fable typically fails with "requires usage credits" and Opus succeeds. Failures show the reason. If **none** answer, nothing is saved and the reasons are listed. See [How Models Are Tested](How-Models-Are-Tested.md).

## Screen 4: Summary

```
Ready to create your agent:
  Name: claw
  Model (tested OK): claude-cli/claude-opus-5-5
  Chat: terminal
• Create it? [Y/n]
```

- **Yes:** QuickClaw backs up your OpenClaw settings, then creates the agent.
- **No:** "Cancelled. Nothing was saved."

## Automatic: creating the agent

1. Your OpenClaw config is backed up (see [Backups and Safety](Backups-and-Safety.md)).
2. If OpenClaw has never been set up, it is onboarded with the Claude CLI route.
3. The agent is added with the tested model.
4. If you chose a chat app, OpenClaw's own prompts for that app appear. Answer them there.
5. Your answers are saved to `~/.quickclaw/agents/<name>.conf`.

If anything fails, your previous OpenClaw settings are restored and you see "Setup failed. Your previous OpenClaw settings were restored."

## Done: Gateway and chat window (automatic)

Once the agent is created, QuickClaw gets you chatting:

1. **Gateway check.** It checks whether the OpenClaw Gateway is running. If it is not, it tells you so and asks **Start the Gateway now? [Y/n]**. Starting it also brings any other OpenClaw agents and chat apps you already have online (Discord, WhatsApp and so on), which is why it asks first. Yes runs `openclaw gateway start` and waits up to a minute until it is ready.
2. **Chat window.** It asks **Open a chat with NAME in a new window now? [Y/n]**. Yes opens a new terminal tab or window (Windows Terminal tab if you have it, otherwise a new Command Prompt window; Terminal on Mac; your usual terminal on Linux) running `openclaw tui` inside the agent's folder, which makes OpenClaw pick that agent. Type your message there.

If you say No, or something fails, you get the manual steps instead:

```
openclaw gateway run                              (in one terminal, leave it open)
openclaw agent --agent NAME --message "Hello"     (in another)
openclaw tui                                      (from the agent's folder, for a chat window)
```

This step only runs in an interactive terminal. It is skipped in scripted or piped runs.

## Next

- Want more control? [Advanced Setup](Advanced-Setup.md)
- Change it later: [Customise Tool](Customise-Tool.md)
