# Under the Hood

Every call to `openclaw` or `claude` lives in one library per edition (`node/src/oc.mjs`, `powershell/lib/OpenClaw.ps1`), each with a timeout. Nothing else in the wizard runs those programs.

## Commands QuickClaw runs

| Purpose | Command |
| --- | --- |
| Is OpenClaw / Claude Code installed | `openclaw --version`, `claude --version` |
| Login type | `claude auth status --text` (none if it says "Not logged in"; api if it mentions an API key or `ANTHROPIC_API_KEY` is set; otherwise subscription) |
| Log in | `claude auth login` |
| Test a model | `openclaw agent exec "Reply with the single word OK." --model claude-cli/<model> --json --isolated --no-auth-env-only --cwd <tmp> --timeout <s>` |
| Config location | `openclaw config file` |
| First-time setup (only if no config) | `openclaw onboard --non-interactive --accept-risk --auth-choice anthropic-cli --agent-name NAME --workspace DIR --skip-channels --skip-daemon --skip-skills --skip-health` |
| List agents | `openclaw agents list` |
| Create agent | `openclaw agents add NAME --non-interactive --workspace DIR --model claude-cli/<model> [--bind CHANNEL]` |
| Add chat app | `openclaw channels add --channel CHANNEL` (OpenClaw prompts for the token) |
| Fallback model | `openclaw models fallbacks add MODEL` |
| Change agent model | `openclaw config set agents.entries.NAME.model MODEL` (`openclaw models set` is global and rejects `--agent`) |
| Start the Gateway | `openclaw gateway start`; if nothing is listening after a short wait, `openclaw gateway run` (hidden, detached). QuickClaw checks the port with a plain TCP connect (default 18789) |
| Open a chat | `openclaw tui`, started in the agent's workspace folder in a new terminal window |
| Bind chat app to agent | `openclaw agents bind --agent NAME --bind CHANNEL` |
| Autostart | `openclaw gateway install` |

The personality is not a command: QuickClaw appends your line to `SOUL.md` in the agent's workspace.

## Environment variables

| Variable | Meaning |
| --- | --- |
| `CLAW_TEST_TIMEOUT` | Seconds allowed per model test (default 120) |
| `CLAW_LANG` | Language code for `lang/<code>.txt` (English only so far) |
| `CLAW_HOME` | Where QuickClaw keeps its data (default `~/.quickclaw`) |
| `CLAW_BACKUP_ROOT` | Where backups go |
| `CLAW_WORKSPACE` | Default workspace for Simple mode |
| `CLAW_TEST=1` | Plain mode: one answer per line, no colours (used by tests) |

## Plain mode

If input is piped or `CLAW_TEST=1` is set, menus print numbered options and read one answer per line, with no colours. This is how the automated tests drive the wizard.

## Two editions

The Node and PowerShell editions are written to do the same thing and are tested against the same fake `openclaw` and `claude` programs (`fakes/`).
