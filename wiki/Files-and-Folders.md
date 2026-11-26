# Files and Folders

## In the repo

```
README.md             overview
wiki/                 these pages
docs/                 design, plan, verified OpenClaw commands
fakes/                fake openclaw and claude programs for tests
lang/                 translations (English only for now)
node/                 Node.js edition
  bin/quickclaw.mjs   entry point
  src/                ui, conf, oc, models, preflight, simple, advanced, customize, cli
  claw-setup.bat/.command, claw-customize.bat/.command, claw-uninstall.bat/.command
  test/               node:test tests (no dependencies)
powershell/           PowerShell edition
  claw-setup.ps1/.bat, claw-customize.ps1/.bat, claw-uninstall.ps1/.bat
  lib/                Ui, OpenClaw, Models, Preflight, Simple, Advanced, Customize
  tests/              Pester tests
```

## On your computer after you use it

| Path | What |
| --- | --- |
| `~/.quickclaw/agents/NAME.conf` | Your answers for that agent (name, model, chat apps, workspace, personality, autostart, mode, backup folder) as `KEY=value` lines |
| `~/.quickclaw/backups/...` | OpenClaw config backups (see [Backups and Safety](Backups-and-Safety.md)) |
| `~/.openclaw/openclaw.json` | OpenClaw's own config (path may differ; ask `openclaw config file`) |
| `~/.openclaw/workspace-NAME/` | The agent's workspace, created by OpenClaw; `SOUL.md` holds the personality line |

`~` is your user folder, for example `C:\Users\you` on Windows.
