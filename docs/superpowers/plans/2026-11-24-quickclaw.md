# QuickClaw Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Simple/Advanced text wizard (bash + PowerShell) that sets up an OpenClaw agent on a Claude subscription and only saves models proven to answer.

**Architecture:** Every command that touches `openclaw` or `claude` lives in one small library per language (`lib/openclaw.sh`, `lib/OpenClaw.ps1`), so unverified CLI details are fixed in one place. Flows (Simple, Advanced, Customise) call that library. Tests run the real scripts against stub `openclaw`/`claude` programs on `PATH`.

**Tech Stack:** bash 3.2+ (macOS-safe), PowerShell 5.1+, bats-core (bash tests), Pester 5 (PowerShell tests). No runtime dependencies for users.

**Spec:** `docs/superpowers/specs/2026-11-24-quickclaw-design.md`

## Global Constraints

- Dependency-free for users: only shell/PowerShell plus the `openclaw` and `claude` programs.
- Claude CLI route only. Never read, store, copy or forward Claude credentials; never call `openclaw models auth paste-token`; never use `claude-max-api-proxy`.
- A model is saved only after a real test message through the Claude CLI route succeeded.
- Back up existing OpenClaw config before any change; never silently overwrite.
- Windows, macOS (bash 3.2) and Linux. English-only strings for v1, but all user text goes through `t "English text"` (`Get-Text` in PowerShell) so `lang/<code>.txt` (`English<TAB>translation`) works later.
- File names: `claw-setup.{sh,ps1,bat,command}`, `claw-customize.{sh,ps1,bat,command}`, `lang/`, `lib/`, `tests/`. Answers saved in `claw-setup.conf` (`KEY=value` lines). MIT licence.
- Simple mode is at most 4 screens plus a summary confirm.

## Review Focus

1. Paths containing spaces or non-ASCII characters (e.g. `C:\Users\Jo Smith\`) must work everywhere.
2. Ctrl-C or a failure mid-setup must leave the previous OpenClaw config intact (no half-written state).
3. `claude` logged in with an **API key** (not a subscription) must be warned about, not treated as success.
4. A hung model test must time out and count as "failed", not freeze the wizard.
5. An agent name that already exists, or an existing OpenClaw config, must prompt rather than overwrite.
(Also: running without a terminal must exit with a clear message; PowerShell 5.1 must work, not just 7.)

---

### Task 1: Discover the real OpenClaw commands (spike, kept as a doc)

**Files:**
- Create: `docs/openclaw-commands.md`, project skeleton (`git init`, `LICENSE`, `.gitignore`, `README.md` stub)

**Interfaces:**
- Produces: `docs/openclaw-commands.md` with these headings, each holding the exact verified command and sample output: `test-message`, `list-models`, `set-model`, `pin-claude-cli-runtime`, `list-channels`, `onboard-noninteractive`, `agent-create`, `config-path`, `claude-auth-status` (how subscription vs API login is shown).

- [ ] **Step 1:** Install OpenClaw and Claude Code on the dev machine; run `claude auth login`.
- [ ] **Step 2:** For each heading above, find the command in the OpenClaw docs (`docs.openclaw.ai`, Models and CLI Backends pages) and run it. Record command, exit code on success, exit code on failure.
- [ ] **Step 3:** For `test-message`, run it once with a valid model and once with a bogus one. Record both exit codes and output. If no single command exists, record the closest working method.
- [ ] **Step 4:** Commit: `git add -A && git commit -m "docs: verified OpenClaw commands"`.

Verification: a reader can run every command in the doc verbatim and get the recorded result.

### Task 2: Shell core library (UI, text, conf)

**Files:**
- Create: `lib/ui.sh`, `lib/text.sh`, `lib/conf.sh`, `tests/core.bats`

**Interfaces:**
- Produces: `t "English text"` (prints translation from `lang/$CLAW_LANG.txt`, else the English), `ask_menu "prompt" opt1 opt2 ...` (arrow keys/number, prints chosen index to stdout), `ask_yesno "prompt" default` (returns 0/1), `ask_text "prompt" default` (prints answer), `conf_set KEY value`, `conf_get KEY`, `need_tty` (exits 2 with a message if stdin is not a terminal; skipped when `CLAW_TEST=1`).

- [ ] **Step 1:** Write `core.bats` tests: `t` returns English when no lang file; returns translation when `lang/xx.txt` has a line; `conf_set`/`conf_get` round-trip a value with spaces in the path (`/tmp/a b/claw-setup.conf`); `conf_set` is atomic (writes temp file then `mv`); `ask_menu` with `CLAW_TEST=1` and piped input `2` prints `2`; `need_tty` exits 2 when stdin is not a tty and `CLAW_TEST` unset.
- [ ] **Step 2:** Run `bats tests/core.bats`; expect FAIL (files missing).
- [ ] **Step 3:** Implement the functions with the signatures above; keep bash 3.2 compatible (no associative arrays, no `mapfile`).
- [ ] **Step 4:** Run `bats tests/core.bats`; expect all PASS.
- [ ] **Step 5:** Commit.

### Task 3: Stubs and the OpenClaw/Claude library (shell)

**Files:**
- Create: `tests/stubs/claude`, `tests/stubs/openclaw`, `lib/openclaw.sh`, `tests/openclaw.bats`

**Interfaces:**
- Consumes: Task 1 doc; Task 2 `conf_*`.
- Produces: `claude_installed` (0/1), `claude_login_kind` (prints `subscription`, `api`, or `none`), `oc_installed`, `oc_list_models` (one model id per line), `oc_test_model <model> <timeout_s>` (0 = got a reply; 1 = failed; prints a one-line plain reason to stderr; 124 on timeout), `oc_save_agent <name> <model> <channel>`, `oc_backup_config` (prints backup dir), `oc_restore_config <dir>`.
- Stubs behave per env vars: `STUB_LOGIN=subscription|api|none`, `STUB_WORKING="modelA modelB"`, `STUB_HANG="modelC"` (sleeps 30s), and log every call to `$STUB_LOG`.

- [ ] **Step 1:** Write `openclaw.bats` tests: `claude_login_kind` returns each of the three values for the matching `STUB_LOGIN`; `oc_test_model` returns 0 for a working model, 1 with reason "not available" for an unlisted one, and **124 within 3 seconds for a hung model with timeout 2**; `oc_save_agent` calls only commands from `docs/openclaw-commands.md` (assert `$STUB_LOG` never contains `paste-token`); `oc_backup_config` then `oc_restore_config` restores a modified file byte-for-byte; all of the above with `HOME` set to a path containing a space.
- [ ] **Step 2:** Run `bats tests/openclaw.bats`; expect FAIL.
- [ ] **Step 3:** Implement using the exact commands from Task 1; wrap tests in `timeout` (use a bash fallback if `timeout` is missing, as on macOS).
- [ ] **Step 4:** Run; expect PASS.
- [ ] **Step 5:** Commit.

### Task 4: Preflight and model picking logic (shell)

**Files:**
- Create: `lib/preflight.sh`, `lib/models.sh`, `tests/preflight.bats`

**Interfaces:**
- Consumes: Task 3 functions.
- Produces: `preflight` (returns 0 only when `claude` installed and login kind is `subscription`; for `api` prints the warning "Claude Code is using an API key, which bills per use" and asks whether to continue; for `none` offers to run `claude auth login`), `MODEL_ORDER` (fixed best-first list, defined once in `lib/models.sh`), `models_test_all` (prints `model<TAB>ok|fail<TAB>reason` per candidate, in order), `models_pick_first_ok` (prints first ok model or returns 1).

- [ ] **Step 1:** Write tests: preflight with `STUB_LOGIN=api` prints the warning and returns 1 when the answer is No; `STUB_LOGIN=none` and answer No returns 1; `models_pick_first_ok` returns the first working model in `MODEL_ORDER` when the first two fail; returns 1 when none work; `models_test_all` marks the hung model `fail` with reason containing "timed out".
- [ ] **Step 2:** Run; expect FAIL. **Step 3:** Implement. **Step 4:** Run; expect PASS. **Step 5:** Commit.

### Task 5: Simple mode (shell)

**Files:**
- Create: `claw-setup.sh`, `tests/simple.bats`

**Interfaces:**
- Consumes: Tasks 2-4. Produces: `claw-setup.sh [--lang xx] [--mode simple|advanced]`; sets `CLAW_MODE`; Simple flow = preflight → name → channel (terminal / one chat app) → auto model → summary → confirm → `oc_backup_config` then `oc_save_agent`; on any error or SIGINT calls `oc_restore_config`.

- [ ] **Step 1:** Tests with piped answers and stubs: happy path ends with `oc_save_agent` called once with the first working model; when no model works, nothing is saved (`$STUB_LOG` has no save call) and the exit code is 1 with the plain reason shown; SIGINT sent after backup restores the original config byte-for-byte; a name that already exists asks "replace?" and answering No saves nothing; install folder with spaces works; no tty and no `CLAW_TEST` exits 2.
- [ ] **Step 2:** Run; expect FAIL. **Step 3:** Implement the flow; a `trap` restores on INT/TERM/ERR. **Step 4:** Run; expect PASS. **Step 5:** Commit.

### Task 6: Advanced mode (shell)

**Files:**
- Modify: `claw-setup.sh`; Create: `lib/advanced.sh`, `tests/advanced.bats`

**Interfaces:**
- Consumes: Task 5. Produces: `advanced_flow` collecting, each with a one-line explanation and default: ordered model list (each tested; failing ones cannot be selected), personality text, tools/permissions, channels (full list from Task 1 `list-channels`), memory, workspace folder, autostart (systemd user service / launchd plist / left to PowerShell on Windows), save location.

- [ ] **Step 1:** Tests: a model that fails its test cannot be added to the fallback list (menu re-asks); chosen fallbacks are saved in the entered order; autostart "yes" writes a systemd user unit to `$XDG_CONFIG_HOME/systemd/user/` (path with a space); every prompt has a non-empty explanation line; choosing all defaults yields the same agent as Simple.
- [ ] **Step 2-5:** Run fail, implement, run pass, commit.

### Task 7: Customise tool (shell)

**Files:**
- Create: `claw-customize.sh`, `tests/customize.bats`

**Interfaces:**
- Consumes: Tasks 3, 6. Produces: finds agents via `claw-setup.conf` files (or browse for a folder); opens the Advanced menus pre-filled; `oc_backup_config` before any change; only changed keys are written; "Re-test models" option.

- [ ] **Step 1:** Tests: untouched keys are byte-identical after a change; a backup directory exists before the first write; "re-test models" reports a model that now fails and refuses to keep it as primary; two agents are both listed.
- [ ] **Step 2-5:** Run fail, implement, run pass, commit.

### Task 8: PowerShell library and preflight

**Files:**
- Create: `lib/Ui.ps1`, `lib/OpenClaw.ps1`, `lib/Models.ps1`, `tests/stubs-win/claude.cmd`, `tests/stubs-win/openclaw.cmd`, `tests/Core.Tests.ps1`

**Interfaces:**
- Produces the PowerShell mirror of Tasks 2-4 with the same behaviour and env vars: `Get-Text`, `Read-Menu`, `Read-YesNo`, `Read-Text`, `Set-Conf`, `Get-Conf`, `Test-ClaudeInstalled`, `Get-ClaudeLoginKind`, `Test-OcModel -Model -TimeoutSec` (returns object with `Ok`, `Reason`, `TimedOut`), `Backup-OcConfig`, `Restore-OcConfig`, `Invoke-Preflight`, `Get-FirstOkModel`. Must run on Windows PowerShell 5.1 (no `?:`, `??`, `&&`).

- [ ] **Step 1:** Pester tests mirroring Task 3 and 4 tests (login kinds, hung model times out within 3s for timeout 2, backup/restore byte-for-byte, path with a space in `$env:USERPROFILE`, API-login warning).
- [ ] **Step 2:** Run `Invoke-Pester tests` in `powershell.exe` (5.1) and `pwsh`; expect FAIL. **Step 3:** Implement. **Step 4:** Both PASS. **Step 5:** Commit.

### Task 9: PowerShell Simple, Advanced and Customise

**Files:**
- Create: `claw-setup.ps1`, `claw-customize.ps1`, `lib/Advanced.ps1`, `tests/Flows.Tests.ps1`

**Interfaces:**
- Consumes: Task 8. Produces the same flows as Tasks 5-7. Autostart uses a Task Scheduler task named `QuickClaw-<agent>` created with `Register-ScheduledTask` (per-user, no admin).

- [ ] **Step 1:** Pester tests mirroring `simple.bats`, `advanced.bats`, `customize.bats` (happy path; none-work saves nothing; Ctrl-C/exception restores config; existing name prompts; spaces in path; autostart task created and removable).
- [ ] **Step 2-5:** Run fail, implement, run pass in 5.1 and 7, commit.

### Task 10: Launchers, README, CI

**Files:**
- Create: `claw-setup.bat`, `claw-setup.command`, `claw-customize.bat`, `claw-customize.command`, `README.md`, `.github/workflows/test.yml`, `lang/README.md`

**Interfaces:**
- `.bat` runs `powershell -NoProfile -ExecutionPolicy Bypass -File claw-setup.ps1 %*` (keeps window open on error); `.command` does `cd "$(dirname "$0")"` and `exec ./claw-setup.sh "$@"`.

- [ ] **Step 1:** Add a test that each launcher exists, `.command`/`.sh` files are executable in git (`git ls-files -s` mode 100755), and paths with spaces launch (shell: run `./claw-setup.command` from a copied folder named `a b`).
- [ ] **Step 2:** Write `README.md` in MCSQuick's order: Features, Run it (per OS), Simple or Advanced, Customise later, Where it is saved, the billing/terms note with links, Languages, License.
- [ ] **Step 3:** CI matrix: ubuntu and macos run `bats tests`; windows runs Pester on 5.1 and 7.
- [ ] **Step 4:** Manual check on real Windows with real OpenClaw: run Simple end to end, confirm the agent answers, then `claw-customize.bat` and change the name; confirm backup folder exists.
- [ ] **Step 5:** Commit and tag `v0.1.0`.
