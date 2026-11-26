// Plain, numbered help for every "cannot continue" moment, so nobody is left guessing what the problem is.
import { say, out } from './ui.mjs';

const lines = (arr) => arr.filter((l) => l !== null).forEach((l) => (l === '' ? out('\n') : say(l)));

export const NEED_PLAN = 'You need a paid Claude plan (Pro or Max). A free Claude account cannot run Claude Code. See plans: https://claude.com/pricing';

export function guideInstallOpenClaw() {
  lines([
    'OpenClaw is not installed on this computer yet, and QuickClaw sets up agents for it.',
    'To install it:',
    '  1. Install Node.js 22 or newer from https://nodejs.org (skip if you already have it).',
    '  2. Open a NEW terminal window.',
    '  3. Run: npm install -g openclaw@latest',
    '  4. Run QuickClaw again.',
    'Help: https://docs.openclaw.ai',
  ]);
}

export function guideInstallClaude() {
  lines([
    'Claude Code is not installed on this computer yet. QuickClaw uses it to sign in to your Claude account.',
    'To install it:',
    '  1. Go to https://claude.com/claude-code and follow the install steps for your system',
    '     (or, if you have Node.js, run: npm install -g @anthropic-ai/claude-code).',
    '  2. Close this window and open a NEW terminal window.',
    '  3. Run QuickClaw again. It will then help you sign in.',
    NEED_PLAN,
  ]);
}

// Shown before the sign-in starts, so the person knows exactly what will happen.
export function guideLoginIntro() {
  lines([
    'Claude Code is not signed in to a Claude account yet. QuickClaw needs that to run your agent on your Claude subscription.',
    'Here is exactly what happens next:',
    '  1. Say Yes below. A page opens in your web browser (claude.ai). If it does not open, copy the web address shown in this window into your browser.',
    '  2. If it asks how to sign in, choose "Claude account with subscription" (not "Anthropic Console" or API).',
    '  3. Sign in with the email you use for Claude, then click Authorize.',
    '  4. Come back to this window. QuickClaw carries on by itself and starts the agent setup.',
    NEED_PLAN,
    '',
  ]);
}

// The person chose not to sign in now (failed = the sign-in started but did not finish).
export function guideLoginManual(failed) {
  lines([
    failed ? 'The sign-in did not finish, so nothing was set up.' : 'OK. Nothing was set up, because QuickClaw needs a signed-in Claude account.',
    failed ? 'Common reasons: the browser page was closed before you clicked Authorize, you signed in to a different account, or the account has no paid plan.' : null,
    'To do it yourself, step by step:',
    '  1. In this terminal run: claude auth login',
    '  2. Choose "Claude account with subscription", sign in in your browser and click Authorize.',
    '  3. Check it worked: run claude auth status (it should show your email and your plan).',
    '  4. Run QuickClaw again.',
    NEED_PLAN,
  ]);
}

export function guideApiKey() {
  lines([
    'Claude Code is signed in with an API key, not a Claude subscription.',
    'That means every message your agent sends is billed to your API account instead of being covered by your Claude plan.',
    'To switch to your subscription:',
    '  1. Remove the key. In PowerShell: Remove-Item Env:ANTHROPIC_API_KEY   (Mac/Linux: unset ANTHROPIC_API_KEY).',
    '     To remove it for good, delete ANTHROPIC_API_KEY from your environment variables (Windows: Start menu, search "environment variables").',
    '  2. Run: claude auth logout   then   claude auth login   and choose "Claude account with subscription".',
    '  3. Run QuickClaw again.',
    NEED_PLAN,
  ]);
}

// No model answered the test message. Read the reasons and say plainly which one applies. rows: [{ model, status, reason }]
// Fable asking for usage credits is normal on Pro, so it is never treated as the cause.
export function guideNoModel(rows = []) {
  const reasons = rows.filter((r) => r.status === 'fail' && !/fable/i.test(r.model || '')).map((r) => String(r.reason || ''));
  const all = reasons.join('\n');
  const found = [];
  const limit = /(?:hit|reached) (?:your|the)[^\n.]{0,40}limit/i.test(all) || /usage limit/i.test(all);
  if (limit) {
    const when = (all.match(/resets?\s+([^\n\r·]+)/i) || [])[1];
    found.push('Nothing is wrong with your setup. You have used up your Claude plan limit for now.');
    found.push(when ? `Your limit resets ${when.trim()}. Run QuickClaw again after that. See your usage: https://claude.ai/settings/usage` : 'Try again later. See when it resets: https://claude.ai/settings/usage');
  }
  if (/memory is too low/i.test(all)) {
    found.push('The computer is low on memory. Close other programs (many browser tabs use a lot), then run QuickClaw again.');
  }
  if (/not logged in|please run \/login|invalid api key|authentication|\b401\b/i.test(all)) {
    found.push('Claude Code is not signed in, or the sign-in expired. Run: claude auth login   then run QuickClaw again.');
  }
  if (found.length) { lines(['', ...found, 'The reason shown next to each model above is where this comes from.']); return; }
  lines([
    '',
    'What this usually means, and what to do:',
    '  1. Your Claude plan does not include Claude Code. You need Pro or Max (a free account is not enough). Check your plan at https://claude.ai/settings/billing or see https://claude.com/pricing',
    '  2. You used up your plan limit for now. Check https://claude.ai/settings/usage and try again later.',
    '  3. Claude Code is signed in to a different account than you expect. Run: claude auth status. To switch accounts: claude auth logout, then claude auth login.',
    '  4. The computer is low on memory. Close other programs and run QuickClaw again.',
    'The reason shown next to each model above tells you which one applies.',
  ]);
}

// ---- Chat apps: exactly what to do in each app to get what OpenClaw asks for next.
const CHANNEL_STEPS = {
  telegram: [
    'Telegram: you need a bot token. Takes about 1 minute.',
    '  1. Open Telegram and search for @BotFather (the one with the blue tick). Press Start.',
    '  2. Send: /newbot',
    '  3. Type a display name, then a username that ends in "bot" (for example MyHelper_bot).',
    '  4. BotFather replies with a token that looks like 123456789:ABCdef... Copy it.',
    '  5. Paste it when QuickClaw asks for the bot token in the next step.',
    '  6. When the agent is ready, open your new bot in Telegram, press Start and say hi.',
  ],
  discord: [
    'Discord: you need a bot token and to add the bot to your server. Takes about 5 minutes.',
    '  1. Go to https://discord.com/developers/applications and click New Application. Name it.',
    '  2. Open the Bot tab, click Reset Token and copy the token. Keep it secret.',
    '  3. On the same tab turn ON "Message Content Intent" (under Privileged Gateway Intents) and Save.',
    '  4. Open OAuth2, then URL Generator. Tick "bot". Tick View Channels, Send Messages and Read Message History.',
    '  5. Open the generated link at the bottom, choose your server and click Authorize.',
    '  6. Paste the token when QuickClaw asks for it in the next step.',
  ],
  slack: [
    'Slack: you need an app in your workspace and two tokens. Takes about 10 minutes.',
    '  1. Go to https://api.slack.com/apps, click Create New App, then From scratch. Pick your workspace.',
    '  2. Open Socket Mode and turn it on. Create an app-level token with the scope connections:write. Copy it (starts with xapp-).',
    '  3. Open OAuth & Permissions. Under Bot Token Scopes add: chat:write, app_mentions:read, im:history, im:read, im:write, channels:history.',
    '  4. Click Install to Workspace, then copy the Bot User OAuth Token (starts with xoxb-).',
    '  5. Open Event Subscriptions, turn it on, and subscribe to the bot events app_mention and message.im.',
    '  6. Open App Home and allow users to send messages from the Messages tab.',
    '  7. Paste the two tokens when QuickClaw asks for them in the next step.',
  ],
  whatsapp: [
    'WhatsApp: you link it by scanning a QR code with your phone. No token is needed.',
    '  1. Have your phone ready with WhatsApp open.',
    '  2. QuickClaw installs the WhatsApp add-on for OpenClaw, creates the agent, starts the Gateway and shows a QR code in this window.',
    '  3. On your phone: Android: tap the three dots, then Linked devices, then Link a device.',
    '     iPhone: open Settings, then Linked devices, then Link a device.',
    '  4. Scan the QR code on this screen. Wait for it to say linked.',
  ],
  signal: [
    'Signal: OpenClaw talks to Signal through signal-cli, which links like another device. Takes about 10 minutes.',
    '  1. Install signal-cli and Java (see https://github.com/AsamK/signal-cli). A spare phone number is best, so it does not mix with your own chats.',
    '  2. Link it to your Signal app: run signal-cli link -n QuickClaw. It prints a link or QR code.',
    '  3. On your phone: Signal, then Settings, then Linked devices, then + and scan it.',
    '  4. Enter the phone number you linked when QuickClaw asks for it in the next step.',
  ],
};
export function guideChannel(channel) {
  const steps = CHANNEL_STEPS[channel];
  if (!steps) { lines([`OpenClaw will ask for what ${channel} needs in the next step. Help: https://docs.openclaw.ai`]); return; }
  lines(['', ...steps, 'Not sure? OpenClaw explains each question as it asks. Help: https://docs.openclaw.ai', '']);
}
// Shown right before the WhatsApp QR code appears.
export function guideWhatsAppQr() {
  lines([
    'Next: a QR code appears below. Scan it with WhatsApp on your phone',
    '(Android: three dots, Linked devices, Link a device. iPhone: Settings, Linked devices, Link a device).',
    'If the QR code looks broken, make this window bigger and run: openclaw channels login --channel whatsapp',
  ]);
}
