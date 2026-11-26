# What Is Verified

Honest status for **v0.1.0**. Checked on Windows 11 with **OpenClaw 2026.10.7 and 2026.11.10**, **Claude Code 2.1.282** and a **Claude Pro** login. Nothing here is claimed unless it was seen working.

## Verified on the real tools

**Setup and models (2026-11-24, OpenClaw 2026.10.7)**
- Login detection: a logged-out Claude Code stops the wizard; a Pro login is classed as a subscription.
- Model tests through the `claude-cli/` route: Opus 5.5, Sonnet 5.5 and Haiku 5.5 passed; Fable 5.2 failed with "requires usage credits", and the wizard showed that reason and moved on.
- A full Simple run created a real agent; `openclaw agents list` showed it with the right model and the existing agents unchanged.
- Deleting a test agent worked and left the OpenClaw config byte-identical to before.
- Answering "No" at the summary leaves the config byte-identical.

**Gateway, chat window and fixes (2026-11-25, OpenClaw 2026.11.10)**
- Chatting works: `openclaw agent --agent NAME --message "Hello"` got an answer in about 10 seconds.
- The Gateway starts with `openclaw gateway run` (about 45 seconds). `openclaw gateway start` did not work with a leftover service, so QuickClaw falls back to running the Gateway itself.
- QuickClaw opens a chat window running `openclaw tui` in the agent folder.
- `openclaw models --agent NAME set` is not supported; QuickClaw uses `openclaw config set agents.entries.NAME.model MODEL`, which worked.
- On a fresh install `openclaw onboard --agent-name NAME` already creates the agent, so QuickClaw only sets its model.
- The Windows "cleanup failed (EBUSY)" error after a model answered is counted as a pass.
- "Host memory is too low" is explained in plain words.

**Chat apps, Gateway and removal (2026-11-26, OpenClaw 2026.11.10)**
- **WhatsApp works end to end.** The QR code linked a phone, and the agent answered in the owner's own WhatsApp chat. (The first two messages hit OpenClaw's "host is low on memory" refusal on a PC with little free RAM; the third worked.)
- **Stopping and restarting the Gateway** around creating and deleting agents worked on the real OpenClaw. OpenClaw only changes agents while its Gateway is stopped, and refuses with "Cannot admit agents.create" otherwise.
- **The uninstall tool** removed a chosen agent, backed up the settings first, and restarted the Gateway.
- **Removing the last agent:** OpenClaw refuses to delete its last agent, so the tool resets OpenClaw (`openclaw reset`) after an up-front explanation. This ran on the real OpenClaw.
- **Low-memory retry:** with about 1 GB of free memory the wizard tested models one at a time after the parallel run was refused, and finished.

## Verified only against fake programs

Automated tests use fake `openclaw` and `claude` programs: **Node 104 pass (1 skipped); PowerShell 94 pass on both PowerShell 7 and Windows PowerShell 5.1.** They cover backups and rollback, failures, name checks, timeouts, unsafe characters, and both editions. Features checked **only** this way:

- Telegram, Discord, Slack and Signal setup (QuickClaw asks for the token or number and passes it to `openclaw channels add`).
- Downloading a chat-app add-on from npm, then from ClawHub if npm fails.
- A chat account already used by another agent: the plain explanation and the separate-account option.
- The step-by-step help for a missing or signed-out Claude Code, an API key, and the "none of the models answered" message that names a plan limit (with its reset time), low memory or a signed-out login.
- Removal of OpenClaw's 30-minute "Proactive check" job for a new agent.

## Not verified

1. Telegram, Discord, Slack and Signal against real accounts, and the other chat apps (iMessage, Matrix, Teams, Google Chat, LINE, IRC, Mattermost), which use OpenClaw's own screens.
2. A second WhatsApp number as a separate account for a second agent.
3. QuickClaw's autostart option (`openclaw gateway install`).
4. Whether OpenClaw reads `SOUL.md` as the personality.
5. macOS and Linux, folder names with non-English characters, and the GitHub Actions test workflow on all systems (the newest tests have not been seen passing on GitHub's machines).
6. The whole wizard from a fresh install to a chat window in one uninterrupted run (each step was checked, but separately).

## Known gaps

- Ctrl+C rollback is in setup but not in the customise tool.
- English only; translation files are supported (`lang/<code>.txt`) but none are shipped.
- A reset (used to remove the last agent) clears all of OpenClaw's settings, sign-ins and chats, including a WhatsApp link.

If you hit a problem with any item above, please open an issue with what you saw.
