# How Models Are Tested

The most annoying problem with agent tools is picking a model that then does not work. QuickClaw never saves a model it has not tested.

## The test

For each candidate model it runs one real, one-turn OpenClaw message:

```
openclaw agent exec "Reply with the single word OK." --model claude-cli/<model> --json --isolated --no-auth-env-only --cwd <temp folder> --timeout <seconds>
```

- A model **passes** only if the command succeeds and returns a non-empty reply.
- `--isolated` means it does not touch any existing agent or workspace.
- It runs through OpenClaw's **Claude CLI** route, i.e. your installed, logged-in Claude Code.
- Each test takes about **40 to 50 seconds** (OpenClaw startup), with a **120 second** limit by default.

## Candidates (best first)

1. `claude-cli/claude-fable-5-2`
2. `claude-cli/claude-opus-5-5`
3. `claude-cli/claude-sonnet-5-5`
4. `claude-cli/claude-haiku-5-5`

Simple mode stops at the first pass. Advanced mode and the customise tool test all four.

## Failure reasons

Failures are shown in plain words, for example:

- `Fable 5.2 requires usage credits` (not included in a Pro plan)
- `model X is not available on this plan`
- `timed out after 120s`

Models that fail cannot be selected.

## Why the `claude-cli/` prefix

Testing showed `anthropic/<model>` ids do **not** work with a Claude Code login: isolated runs fail with "No API key found for provider anthropic", and non-isolated runs hung. Only the `claude-cli/` route worked.

## Changing the timeout

Set an environment variable before starting: `CLAW_TEST_TIMEOUT=200` (seconds). Useful on slow machines.

## Why models can stop working

Plans, usage credits and model availability change. Use the [Customise Tool](Customise-Tool.md) to re-test.

## Why it is fast

Testing runs in two stages, and starts as soon as the Claude Code checks pass, while you are still answering the questions:

1. **Fast screen (about 10 seconds).** All four models are asked directly through Claude Code at the same time. Models that cannot work (for example "requires usage credits") are dropped here, with the reason.
2. **Real test through OpenClaw (about 45 to 60 seconds).** Only models that passed the screen get the real test message. Simple mode tests the best one first; Advanced mode and the customise tool test the survivors at the same time.

The slow part is OpenClaw starting up, so overlapping it with your questions hides most of the wait. The screen is only a filter: a model is saved only if it passes the real test.
