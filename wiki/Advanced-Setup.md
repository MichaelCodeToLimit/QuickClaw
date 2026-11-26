# Advanced Setup, Step by Step

Advanced mode asks for every option. Each question is preceded by a **Tip** line explaining it. Time: about **3 to 6 minutes**, because it tests **all four** models (Simple stops at the first that works).

Start it with `--mode advanced` (Node) or `-Mode advanced` (PowerShell), or pick **Advanced** on the first menu. Controls are the same as in [Simple Setup](Simple-Setup.md#controls).

## Step 1: Automatic checks

The same checks as Simple: OpenClaw installed, Claude Code installed, logged in on a subscription (see [Simple Setup](Simple-Setup.md#automatic-check-claude-code-and-openclaw)).

## Step 2: Name

Tip: *The name is how you pick this agent later. Letters, numbers, - and _ only.*

`Name your agent [claw]:` Three tries, then nothing is saved. Names already used by an OpenClaw agent are refused (QuickClaw never replaces an agent, because deleting one wipes its workspace).

## Step 3: Model test (all models)

QuickClaw tests all four models and prints a table:

```
  OK    claude-cli/claude-opus-5-5
  FAIL  claude-cli/claude-fable-5-2 - Fable 5.2 requires usage credits
  OK    claude-cli/claude-sonnet-5-5
  OK    claude-cli/claude-haiku-5-5
```

If none are OK, nothing is saved.

## Step 4: Main model

Tip: *The main model answers your messages. Only models that passed the test are listed.*

Pick one from the list. Models that failed are not offered. Bigger models are smarter but use your plan's limits faster (see [Your Claude Subscription](Your-Claude-Subscription.md)).

## Step 5: Fallback models

Tip: *Fallbacks take over if the main model fails. They apply to every OpenClaw agent. Order matters.*

A menu repeats: **Done (no more)** plus the remaining working models. Pick models one at a time in the order you want them tried; choose **Done** to stop. Each pick is removed from the list.

> Fallbacks are an OpenClaw-wide setting, not per agent. Adding them here changes them for your other agents too.

## Step 6: Chat apps

Tip: *Chat apps let you talk to the agent outside the terminal. OpenClaw will ask for each app's token itself.*

A menu repeats with **Done (no more)** and: telegram, discord, slack, whatsapp, signal, imessage, matrix, msteams, googlechat, line, irc, mattermost. Pick any number. Choose Done with nothing picked for terminal only.

## Step 7: Workspace folder

Tip: *The workspace folder holds this agent's files and memory.*

`Workspace folder [C:\Users\you\.openclaw\workspace-NAME]:` Press Enter for the default. Folder names containing `"` `%` `&` `|` `<` `>` `^` `` ` `` or line breaks are refused (they could break out of a Windows command line), and nothing is saved.

## Step 8: Personality

Tip: *Personality: one line telling the agent how to behave. Press Enter to skip.*

Example: `Be brief and friendly. Reply in British English.` It is appended to `SOUL.md` in the workspace.

> Whether OpenClaw reads `SOUL.md` as the personality has not been verified live. See [What Is Verified](What-Is-Verified.md).

## Step 9: Autostart

Tip: *Autostart installs OpenClaw's background service so the agent is available after a restart.*

`Start OpenClaw automatically at login? [y/N]` Default No. Yes runs `openclaw gateway install`.

## Step 10: Summary and confirm

```
Ready to create your agent:
  Name: work
  Main model: claude-cli/claude-opus-5-5
  Fallbacks: claude-cli/claude-sonnet-5-5
  Chat: telegram
  Workspace: C:\Users\you\.openclaw\workspace-work
  Autostart: 0
Tip: Your current OpenClaw settings are backed up first and restored if anything fails.
• Create it? [Y/n]
```

## Step 11: Creating (automatic)

In order, inside a backup/rollback wrapper:

1. Back up OpenClaw config.
2. Onboard OpenClaw if it was never set up.
3. `agents add` with the main model and chat bindings; `channels add` for each chat app (OpenClaw prompts for tokens).
4. Add each fallback.
5. Write the personality.
6. Install autostart if chosen.

Any failure restores your previous settings. On success your answers are saved to `~/.quickclaw/agents/<name>.conf`.

## Step 12: Done

Same as Simple: QuickClaw checks the Gateway (asking before it starts it) and offers to open a chat window. See [Simple Setup](Simple-Setup.md#done-gateway-and-chat-window-automatic).
