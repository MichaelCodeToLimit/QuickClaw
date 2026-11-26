# Backups and Safety

## What is backed up

Before QuickClaw changes your OpenClaw settings it copies your OpenClaw config file (`openclaw.json`) to:

```
~/.quickclaw/backups/<timestamp>-<id>/
    openclaw.json   (the copy)
    path.txt        (where the original lives)
    none            (only present if you had no config yet)
```

## When it is restored

- Any step of creating the agent fails.
- You press **Ctrl+C** during setup (the running OpenClaw command is stopped first, then the config is restored).
- An unexpected error occurs.
- If you had **no** config before, restoring removes the config the failed run created.

The result is a byte-for-byte copy of your original file. This was checked live: after a real create-and-delete test the config hash was identical to before.

## What it will never do

- It never reads, copies or stores your Claude login.
- It never asks for or stores chat-app tokens (OpenClaw asks for them).
- It never replaces or deletes an existing agent (names already in use are refused).
- It only passes safe characters to commands (`"`, `%`, `&`, `|`, `<`, `>`, `^`, `` ` `` and newlines are rejected in folder names).
- It only starts the OpenClaw Gateway if you say yes when it asks (starting it also brings your other agents and chat apps online).

## Removing an agent

QuickClaw has no delete button on purpose. Use OpenClaw: `openclaw agents delete NAME --force`. This removes the agent and moves its workspace and state to the Recycle Bin (Windows). Then delete `~/.quickclaw/agents/NAME.conf` if you like.

## Restoring by hand

Copy the `openclaw.json` from a backup folder back to the location written in that folder's `path.txt`.
