#!/usr/bin/env bash
# Double-click launcher for macOS (also works on Linux). Finder starts this with a short PATH,
# so add the usual places Node, OpenClaw and Claude Code are installed.
cd "$(dirname "$0")" || exit 1
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.claude/local:$HOME/.npm-global/bin:$PATH"
[ -s "$HOME/.nvm/nvm.sh" ] && . "$HOME/.nvm/nvm.sh" >/dev/null 2>&1
if ! command -v node >/dev/null 2>&1; then
  echo "Node.js is required. Install it from https://nodejs.org and run this again."
  read -n 1 -s -r -p "Press any key to close..."
  exit 1
fi
node bin/quickclaw.mjs uninstall "$@"
code=$?
echo
read -n 1 -s -r -p "Press any key to close..."
exit $code
