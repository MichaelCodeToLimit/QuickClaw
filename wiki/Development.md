# Development

## Run the tests

**Node edition** (no dependencies):

```
cd node
node --test
```

**PowerShell edition** (needs [Pester 5](https://pester.dev); works in PowerShell 7 and Windows PowerShell 5.1):

```
Invoke-Pester -Path powershell/tests
```

Both use the fake `openclaw` and `claude` programs in `fakes/`, so no real accounts are touched. The fakes read these environment variables: `STUB_LOG` (command log file), `STUB_LOGIN` (`subscription`, `api` or `none`), `STUB_WORKING` (which models answer), `STUB_HANG` (a model that never answers), `STUB_CONFIG`, `STUB_SLOW_ADD`, `STUB_FAIL_ADD`.

## Rules the code follows

- All `openclaw` / `claude` calls go through one library per edition.
- A model is saved only after a real test message succeeds.
- Config is backed up before changes and restored on failure or Ctrl+C.
- Agent names match `^[A-Za-z0-9_-]+$`, 3 tries, never replaced.
- On Windows, `.cmd` programs run through a shell, so arguments containing `"` `%` `&` `|` `<` `>` `^` `` ` `` or newlines are rejected.
- Plain mode (`CLAW_TEST=1` or piped input) has no colours and one answer per line.

## Style

Colours and the banner are only shown in an interactive terminal. See `node/src/ui.mjs` and `powershell/lib/Ui.ps1`. The banner word is in `banner()` / `Show-Banner`.

## Continuous integration

`.github/workflows/test.yml` runs Node tests on Ubuntu, macOS and Windows (Node 18 and 22) and Pester on PowerShell 7 and 5.1. It has not been run on GitHub yet.

## More

- Verified OpenClaw commands: `docs/openclaw-commands.md`
- Design and plan: `docs/superpowers/`
