# QuickClaw: a setup wizard for OpenClaw agents (design)

Working name: **QuickClaw** (my call; rename freely). Date: 2026-11-24.

## Intent and why
Michael wants a text wizard, in the style of his MCSQuick (github.com/MichaelCodeToLimit/MCSQuick), that sets up an OpenClaw agent which runs on his **existing Claude subscription**, not API keys. The wizard builds the agent from whatever the user picks in it.

His stated pain: picking a model in OpenClaw and finding out later that it does not work. So the wizard's central promise is: **a model is only saved if it was proven to answer through the exact route the agent will use.**

## Goals
- Two modes. **Simple**: very short, everything else chosen for him. **Advanced**: very detailed, every option.
- Claude subscription via OpenClaw's official **Claude CLI** route (installed `claude`, logged in with `claude auth login`).
- Verify, never assume: check Claude Code is installed and logged in; test models with a real message; save only what passed.
- A "customise later" tool that changes an existing agent, with a backup first (as in MCSQuick).
- Windows, macOS and Linux. Same feel as MCSQuick (arrow keys, Enter, clear screens, launchers per OS).

## Non-goals
- No proxy, no token copying, no custom auth. The wizard never reads, stores or forwards Claude credentials.
- Not a replacement for OpenClaw; it drives the `openclaw` and `claude` programs.
- ChatGPT subscriptions and Hermes are out of scope for v1 (not yet researched).

## Anti-goals (failure even if it "works")
- Using `openclaw models auth paste-token` or the community `claude-max-api-proxy` (circumvents the official CLI; restricted by Anthropic's terms).
- Silently saving a model that was not tested, or silently falling back to API-key billing.
- Overwriting an existing OpenClaw config without a backup.

## Constraints
- Anthropic's policy on third-party use of subscriptions has changed several times in 2026. Current understanding (per OpenClaw docs, June 15 2026 update): Agent SDK, `claude -p` and third-party app usage draw from the subscription's normal limits. The wizard shows a one-line note about this and a link, and does not make legal claims.
- OpenClaw can list the same Claude model under both an **API** route and a **Claude CLI** route. The wizard must only offer/test the Claude CLI route and label it clearly.
- Dependency-free like MCSQuick: only shell/PowerShell plus the `openclaw` and `claude` programs themselves.

## Approaches considered
- **A. Shell + PowerShell pair (chosen by Michael).** Zero dependencies, same feel as MCSQuick. Cost: every feature is written and tested twice.
- B. One Node.js program. Half the code, nicer menus. Recommended by me, declined by Michael in favour of A.
- C. Python. Adds a runtime OpenClaw users may not have. Dropped.

## Design

### Files (same layout idea as MCSQuick)
`claw-setup.{sh,ps1,bat,command}` and `claw-customize.{sh,ps1,bat,command}`; shared strings in `lang/<code>.txt` (`English<TAB>translation` lines); `README.md`; MIT licence. English first; other languages added later using MCSQuick's format.

### Simple mode (about 4 screens)
1. **Check Claude Code**: installed? logged in (`claude auth status`)? If not, explain and offer to run `claude auth login`. Show the billing note.
2. **Name** the agent.
3. **Where you talk to it**: terminal only, or add one chat app (a short list).
4. **Model**: automatic. Test candidate Claude models in a fixed order (best first); keep the first that answers; show "Using <model> (tested OK)". If none work, show the plain reason and stop without saving.
Then a summary screen and one confirm.

### Advanced mode
Everything in Simple, plus choices for: model and ordered fallbacks (each tested), the agent's personality/instructions text, tools and permissions, all supported chat channels, memory, workspace folder, autostart (systemd user service on Linux, Task Scheduler on Windows, launchd on Mac), and where files are saved. Each choice has a one-line explanation and a sensible default.

### Model test (the core feature)
For each candidate model, send a short real message through the Claude CLI route and require a reply within a timeout. Results are shown as a list: works / failed (with a plain reason, e.g. not logged in, model not available on this plan, timeout). Only passing models can be selected or saved. Exact commands are for the builder to find and verify (see below).

### Customise tool
Finds agents made by the wizard, opens the Advanced menus, backs up first, changes only what was touched. Includes "re-test models" (models can stop working after plan or CLI updates).

### Config handling
Prefer driving OpenClaw through its own commands (`openclaw onboard`, `openclaw models set/list/status`, `openclaw config`) over editing its files directly. Where a file must be edited, back it up first. Keep the wizard's own answers in a `claw-setup.conf`.

## Left to the builder (verify against current OpenClaw docs, do not assume)
- The exact `openclaw` command(s) that send a one-off test message on the Claude CLI route and return non-zero on failure.
- Whether `openclaw models list --refresh` / `models status --json` can supply the candidate model list; otherwise use a fixed list.
- The config key/command that pins the Claude CLI runtime for `anthropic/*` models.
- The list of supported chat channels and what each needs.
- Non-interactive flags on `openclaw onboard` so the wizard can run it for the user.

## Settled calls (mine, not Michael's)
- Name QuickClaw; English-only for v1; Simple asks "terminal only or one chat app"; Advanced lists every channel; the wizard drives `openclaw` commands rather than editing config; a fixed best-first model order for Simple's auto-pick.

## Open
- How Michael's failed models actually failed (error, silence, or API billing). Not yet answered; the test step handles all three, but the builder should reproduce it if possible.
