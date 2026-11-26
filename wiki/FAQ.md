# FAQ

**Does this need an API key?**
No. It uses your Claude subscription through your logged-in Claude Code.

**Does QuickClaw see my Claude login?**
No. OpenClaw runs Claude Code, which holds the login. QuickClaw never reads, copies or stores it.

**Does it need ChatGPT or other providers?**
No. Only Claude is supported.

**Which edition should I use?**
PowerShell if you are on Windows and want nothing extra. Node.js if you are on Mac or Linux, or already use Node. They behave the same.

**Simple or Advanced?**
Simple if you just want a working agent. Advanced if you want to choose the model, fallbacks, several chat apps, workspace, personality and autostart.

**Why does it test models?**
So you never end up with a model that does not work. Only a model that answered a real message is saved.

**Why is Fable failing for me?**
On a Pro plan it needs extra usage credits. Opus, Sonnet and Haiku can still work.

**Will it use up my plan?**
Agent use counts toward your usage limits. See [Your Claude Subscription](Your-Claude-Subscription.md).

**Can it break my existing OpenClaw setup?**
It backs up your config first and restores it if anything fails or you press Ctrl+C. It never overwrites an existing agent. See [Backups and Safety](Backups-and-Safety.md).

**Does it start the Gateway?**
Only if you say yes. After the agent is created it asks "Start the Gateway now?" (starting it also brings your other agents and chat apps online), then offers to open a chat window.

**How do I delete an agent?**
`openclaw agents delete NAME --force`.

**Can I change the agent later?**
Yes, with the [Customise Tool](Customise-Tool.md).

**Other languages?**
The text system supports `lang/<code>.txt` files (tab-separated English and translation), but only English ships so far.

**Something did not work. What do I do?**
See [Troubleshooting](Troubleshooting.md) and [What Is Verified](What-Is-Verified.md), then open an issue on GitHub.
