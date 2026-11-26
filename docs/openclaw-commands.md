# OpenClaw / Claude commands used by QuickClaw

Verified on 2026-11-24 against **OpenClaw 2026.10.7** and **Claude Code 2.1.282** on Windows 11.

Legend: **[ran]** = executed here and output seen. **[help]** = taken from `--help` output of this version, not yet executed with a live Claude login (the dev machine's `claude auth status` said `Login: Expired`). Anything marked **[help]** must be re-checked once with a live login (Task 10, step 4).

## Findings that shape the design
- `openclaw --help` (top level) and `openclaw models list --provider anthropic` / `channels list --all --json` each took **more than 45-60 s or hung** here. Every `openclaw` call from the wizard therefore goes through a timeout wrapper, and the wizard does **not** depend on `models list` for its candidate models; it uses a fixed best-first list (`MODEL_ORDER`) and tests each one.
- `openclaw onboard` has `--auth-choice anthropic-cli` (reuse the Claude Code login) and many unrelated provider flags. The wizard only ever passes `anthropic-cli`.
- `openclaw agent --local` is documented as running "using configured provider credentials or local CLI logins", which is the Claude CLI route.

## claude-auth-status  [ran]
`claude auth status --text`
- Logged out / expired: prints `Login: Expired — log in again` and `Not logged in. Run claude auth login to authenticate.`
- Parsing rule: login kind is `none` if the output contains `Not logged in`; otherwise `api` if it mentions an API key (builder: confirm exact wording with a live login, and also try `claude auth status --json`); otherwise `subscription`.
- `claude --version` prints `2.1.282 (Claude Code)` [ran].

## test-message  [help]
```
openclaw agent --local --agent <id> --model anthropic/<model> --message "Reply with the single word OK." --json --timeout <seconds>
```
Success = exit code 0 and a non-empty reply in the JSON. Failure = non-zero exit or empty reply. An alternative that needs no agent is `openclaw agent exec "<message>" --model anthropic/<model> --json --timeout <seconds>` (isolated, one headless turn). The library tries `agent exec` first (no agent has to exist yet during setup).

## list-models  [help, but slow]
`openclaw models list --provider anthropic --json` (also `--refresh`, `--plain`). Timed out at 60 s here. Not used for Simple mode.

## set-model  [help]
`openclaw models set <model>` (model id or alias). Fallbacks: `openclaw models fallbacks add <model>`, `list`, `remove`, `clear`.

## pin-claude-cli-runtime  [help]
`openclaw onboard --non-interactive --accept-risk --auth-choice anthropic-cli ...` sets up the Claude CLI route. Per OpenClaw docs, `claude-cli/*` model ids select the native Claude runtime explicitly while `anthropic/*` can run through either; the wizard saves `claude-cli/<model>`-style ids only if `models list` or the test shows them; otherwise `anthropic/<model>` after onboarding with `anthropic-cli`. Builder: confirm with `openclaw models status --json`.

## list-channels  [help]
`openclaw channels list --all` (slow). Known delivery channels from `openclaw agent --help`: telegram, whatsapp, discord, irc, googlechat, slack, signal, imessage, feishu, nostr, msteams, mattermost, nextcloud-talk, matrix, line, zalo, x, sms, twitch, and others. Add one: `openclaw channels add --channel <name> --token <token>` (non-interactive) or `openclaw channels add` (guided). Tokens are typed by the user in OpenClaw's own prompt; the wizard never stores them.

## onboard-noninteractive  [help]
```
openclaw onboard --non-interactive --accept-risk --auth-choice anthropic-cli --agent-name <name> --workspace <dir> --skip-channels --skip-daemon --skip-skills --skip-health
```
Optional: `--install-daemon` (autostart the Gateway service), `--flow quickstart|advanced`.

## agent-create  [help]
`openclaw agents add <name> --non-interactive --workspace <dir> --model <id> [--bind <channel[:accountId]>]`; list with `openclaw agents list`; delete with `openclaw agents delete <name>`.

## config-path  [ran]
`openclaw config file` → `C:\Users\<you>\.openclaw\openclaw.json`. Validate with `openclaw config validate`; change with `openclaw config set <path> <value>` or `openclaw config patch --stdin`.

## health / readiness  [help]
`openclaw models status --check` exits 1 when auth/runtime is missing, expired, unavailable or incompatible, 2 when expiring. `openclaw models status --probe` does a live auth check.

## Live verification (2026-11-24, Claude Pro login, OpenClaw 2026.10.7)

**Verified live**
- `claude auth status --text` for a subscription login prints `Login method: Claude Pro account` (no "not logged in", no "api key"), so the wizard classifies it as `subscription`.
- Model test that works: `openclaw agent exec "Reply with the single word OK." --model claude-cli/<model> --json --isolated --no-auth-env-only --cwd <tmp> --timeout <s>` returns `"ok": true`, `"final": "OK"`, `"provider": "claude-cli"`. It takes about 40-50 s per model (OpenClaw startup), so the wizard's per-model timeout is 120 s.
- `--model anthropic/<model>` with `--isolated` fails with "No API key found for provider anthropic", and without `--isolated` it hung for 120 s. Only the `claude-cli/` route works with the Claude Code login.
- Results on a Pro plan: `claude-cli/claude-opus-5-5` OK, `claude-sonnet-5-5` OK, `claude-haiku-5-5` OK, `claude-fable-5-2` fails with "Fable 5.2 requires usage credits". The wizard shows that reason and picks the next model.
- `openclaw agents list` format: `Agents:` then `- <name> (default) (<identity>)` blocks (name is the second token of each `- ` line). The wizard's word-match check works with it.
- A full Simple-mode run (Node edition) tested the models, picked `claude-cli/claude-opus-5-5`, and a "No" at the summary left `openclaw.json` byte-identical.

**Verified live with a throwaway agent (created through the Node wizard, then deleted)**
- `openclaw agents add <name> --non-interactive --workspace <dir> --model claude-cli/claude-opus-5-5` works on an existing OpenClaw setup. `agents list` then shows `Model: claude-cli/claude-opus-5-5`, and the existing agents are unchanged.
- `openclaw agents delete <name> --force` removes the agent and moves its workspace and state to the Recycle Bin; the config file afterwards was byte-identical to before.
- A full wizard run took 276 s here (model tests are most of it).

**Not verified**
1. Chatting with the new agent. `openclaw agent --agent <name> ...` needs the Gateway running (it was not: ECONNREFUSED on 127.0.0.1:18789), and `openclaw agent --local --agent <name> ...` did not return within 200 s. The Gateway also drives the user's Discord/WhatsApp agents, so it was not started.
2. `openclaw models --agent <name> set <model>` (customise tool), `openclaw gateway install` (autostart), `openclaw agents bind` + `openclaw channels add` (chat apps).
3. Whether OpenClaw reads `<workspace>/SOUL.md` as the personality.