# Your Claude Subscription

QuickClaw uses OpenClaw's official **Claude CLI** route. OpenClaw runs your installed, logged-in Claude Code. QuickClaw does not use a proxy, a pasted token, or an API key.

## Usage limits

Agent use counts toward your Claude plan's usage limits. A busy agent can use them up much faster than chatting. Larger models use them fastest. On a Pro plan, if limits matter to you, consider choosing a smaller model in [Advanced Setup](Advanced-Setup.md) (Simple mode picks the best working model, which is often Opus on Pro).

## Which models are included

It depends on your plan and changes over time. On a Pro plan during testing: Opus 5.5, Sonnet 5.5 and Haiku 5.5 worked; Fable 5.2 failed with "requires usage credits". Re-test with the [Customise Tool](Customise-Tool.md).

## Anthropic's rules

Anthropic's rules for third-party tools changed several times in 2026. Read the current terms before leaving an agent running unattended. See OpenClaw's page: <https://docs.openclaw.ai/providers/anthropic>.

## API key warning

If Claude Code is logged in with an API key, or `ANTHROPIC_API_KEY` is set, QuickClaw warns that usage bills per use and asks before continuing (default No).
