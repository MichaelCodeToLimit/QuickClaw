// preflight: Claude Code installed and logged in on a subscription; OpenClaw installed.
import { say, getText, yesNo } from './ui.mjs';
import { claudeInstalled, ocInstalled, claudeLoginKind, runInherit } from './oc.mjs';
import { guideInstallOpenClaw, guideInstallClaude, guideLoginIntro, guideLoginManual, guideApiKey } from './guide.mjs';

export async function preflight() {
  if (!ocInstalled()) { guideInstallOpenClaw(); return false; }
  if (!claudeInstalled()) { guideInstallClaude(); return false; }
  let kind = await claudeLoginKind();
  if (kind === 'none') {
    guideLoginIntro();
    if (!(await yesNo(getText('Sign in to Claude now?'), 'y'))) { guideLoginManual(false); return false; }
    if (!(await runInherit('claude', ['auth', 'login']))) { guideLoginManual(true); return false; }
    kind = await claudeLoginKind();
    if (kind === 'none') { guideLoginManual(true); return false; }
    say('Signed in. Continuing with the agent setup.');
  }
  if (kind === 'api') {
    say('Claude Code is using an API key, which bills per use. This tool is meant for a Claude subscription.');
    if (await yesNo(getText('Continue anyway?'), 'n')) return true;
    guideApiKey();
    return false;
  }
  say("Using your Claude subscription. Agent use counts toward your plan's usage limits.");
  return true;
}