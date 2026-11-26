// Simple mode: about 4 screens.
import { say, out, getText, menu, text, yesNo, isPlain } from './ui.mjs';
import { setConf, agentConfPath } from './conf.mjs';
import * as oc from './oc.mjs';
import { firstOk, showResults } from './models.mjs';
import { preflight } from './preflight.mjs';
import { guideNoModel, guideChannel, guideWhatsAppQr } from './guide.mjs';

export const CHANNELS = ['telegram', 'discord', 'slack', 'whatsapp', 'signal'];
export const ADV_CHANNELS = ['telegram', 'discord', 'slack', 'whatsapp', 'signal', 'imessage', 'matrix', 'msteams', 'googlechat', 'line', 'irc', 'mattermost'];

// Returns an unused, safe agent name, or null after 3 tries.
export async function askAgentName() {
  for (let tries = 0; tries < 3; tries++) {
    const name = await text(getText('Name your agent'), 'claw');
    if (!/^[A-Za-z0-9_-]+$/.test(name)) say('Use only letters, numbers, - and _.');
    else if (await oc.agentExists(name)) say('An agent with that name already exists. Choose another name.');
    else return name;
  }
  return null;
}

// What QuickClaw asks for in its own words, per chat app, and the OpenClaw option each answer goes to.
const CHANNEL_ASKS = {
  telegram: [{ flag: '--token', label: 'Paste your Telegram bot token', ok: /^\d+:[\w-]{20,}$/, hint: 'It looks like 123456789:ABCdef... and comes from @BotFather.' }],
  discord: [{ flag: '--token', label: 'Paste your Discord bot token', ok: /^\S{50,}$/, hint: 'Copy it from the Bot tab of your app on the Discord developer page.' }],
  slack: [
    { flag: '--bot-token', label: 'Paste your Slack bot token (starts with xoxb-)', ok: /^xoxb-\S+$/, hint: 'It is the Bot User OAuth Token under OAuth & Permissions.' },
    { flag: '--app-token', label: 'Paste your Slack app token (starts with xapp-)', ok: /^xapp-\S+$/, hint: 'It is the app-level token you made under Socket Mode.' },
  ],
  signal: [{ flag: '--signal-number', label: 'Your Signal phone number with country code, for example +15551234567', ok: /^\+\d{7,15}$/, hint: 'Start with + and the country code, digits only.' }],
  whatsapp: [], // linked by QR code after the agent is created, nothing to type
};
// -> { args } for apps QuickClaw handles itself, undefined for other apps (OpenClaw asks), null if the answers were not usable
export async function askChannelCreds(channel) {
  const asks = CHANNEL_ASKS[channel];
  if (!asks) return undefined;
  if (asks.length) say('QuickClaw does not save what you type next. It goes straight to OpenClaw, which stores it.');
  const args = [];
  for (const a of asks) {
    let value = '';
    for (let tries = 0; tries < 3 && !value; tries++) {
      const v = (await text(getText(a.label), '')).trim();
      if (a.ok.test(v) && oc.isSafeArg(v)) value = v; else say(`That does not look right. ${a.hint}`);
    }
    if (!value) { say('Could not read a usable answer, so nothing was saved.'); return null; }
    args.push(a.flag, value);
  }
  return { args };
}

// One account of a chat app can talk to only one agent. If another agent already has it, say so plainly and let the
// person choose. -> { channel, account } to use, or null to cancel
export async function resolveChannelOwner(name, channel) {
  if (channel === 'terminal') return { channel, account: '' };
  const owner = await oc.channelOwner(channel);
  if (!owner) return { channel, account: '' };
  const label = channel.charAt(0).toUpperCase() + channel.slice(1);
  say(`Your ${label} is already connected to the agent "${owner}". One ${label} account can only talk to one agent.`);
  const second = channel === 'whatsapp' ? 'phone number' : 'bot';
  const c = await menu(getText(`What do you want to do for ${name}?`), [
    getText(`Give ${name} its own separate ${label} account (a second ${second})`), getText('Chat in the terminal only'), getText('Cancel')]);
  if (c === 1) return { channel, account: name };
  if (c === 2) return { channel: 'terminal', account: '' };
  say('Cancelled. Nothing was saved.');
  return null;
}

async function askChannel() {
  const c = await menu(getText('Where will you talk to your agent?'), [getText('Terminal only'), getText('Add a chat app')]);
  if (c === 1) return 'terminal';
  const a = await menu(getText('Which chat app?'), ['Telegram', 'Discord', 'Slack', 'WhatsApp', 'Signal']);
  guideChannel(CHANNELS[a - 1]);
  return CHANNELS[a - 1];
}

// OpenClaw can only add or delete an agent while the Gateway is stopped. If it is running, ask, stop it for the
// moment, and remember to start it again. -> { ok, stopped }
export async function stopGatewayForChange() {
  if (!(await oc.gatewayUp())) return { ok: true, stopped: false };
  say('The OpenClaw Gateway is running. OpenClaw can only change agents while it is stopped, so QuickClaw will stop it now and start it again afterwards. Your chat apps pause for about a minute.');
  if (!(await yesNo(getText('Stop the Gateway now?'), 'y'))) {
    say('Nothing was changed. Stop the Gateway yourself (close its window, or run: openclaw gateway stop), then run QuickClaw again.');
    return { ok: false, stopped: false };
  }
  say('Stopping the Gateway...');
  if (!(await oc.stopGateway())) {
    say('The Gateway did not stop, so nothing was changed. Stop it yourself (run: openclaw gateway stop, or end the "openclaw gateway run" program in Task Manager), then run QuickClaw again.');
    return { ok: false, stopped: false };
  }
  return { ok: true, stopped: true };
}
export async function restartGatewayIfStopped(stopped) {
  if (!stopped) return;
  say('Starting the Gateway again. This can take up to a minute...');
  say((await oc.startGateway()) ? 'The Gateway is running again.' : 'The Gateway did not start. Start it with: openclaw gateway run');
}

// Backs up the OpenClaw config, runs work(); restores on failure, exception or SIGINT/SIGTERM.
export async function withRollback(work) {
  const backup = await oc.backupConfig();
  let done = false;
  const onSig = async () => {
    oc.abortCurrent();
    await oc.restoreConfig(backup);
    say('Stopped. Your previous OpenClaw settings were restored.');
    process.exit(130);
  };
  process.on('SIGINT', onSig); process.on('SIGTERM', onSig);
  try { done = await work(); return { ok: done, backup }; }
  finally {
    process.off('SIGINT', onSig); process.off('SIGTERM', onSig);
    if (!done) await oc.restoreConfig(backup);
  }
}

function manualChat(name, ws) {
  say('To talk to it, start the OpenClaw Gateway (openclaw gateway run), then:');
  out(`  openclaw agent --agent ${name} --message "Hello"\n`);
  out(`  ${getText('or, for a chat window, run this from the agent folder')} (${ws}): openclaw tui\n`);
}

// After the agent is created: make sure the Gateway is running, then open a chat window for it.
// Only in an interactive terminal (or CLAW_AUTO_CHAT=1 for tests).
export async function afterCreate(name, ws, channels = [], accounts = {}) {
  out('\n');
  if (isPlain() && process.env.CLAW_AUTO_CHAT !== '1') { say('Done! To talk to it, start the OpenClaw Gateway (openclaw gateway run), then:'); out(`  openclaw agent --agent ${name} --message "Hello"\n`); return; }
  say('Done! Your agent is ready.');
  if (!(await oc.gatewayUp())) {
    say('The OpenClaw Gateway is not running, and it is needed to chat. Starting it also brings your other OpenClaw agents and chat apps online.');
    if (!(await yesNo(getText('Start the Gateway now?'), 'y'))) { manualChat(name, ws); return; }
    say('Starting the Gateway. This can take up to a minute...');
    if (!(await oc.startGateway())) { say('The Gateway did not start.'); manualChat(name, ws); return; }
    say('The Gateway is running.');
  }
  if ((await oc.removeProactiveChecks(name)) > 0) say(getText('Turned off the automatic 30-minute check, which fails when memory is low.'));
  if (channels.includes('whatsapp')) {
    guideWhatsAppQr();
    if (!(await oc.linkChannel(name, 'whatsapp', accounts.whatsapp))) say('WhatsApp was not linked. Link it later with: openclaw channels login --channel whatsapp');
  }
  if (!(await yesNo(`${getText('Open a chat with')} ${name} ${getText('in a new window now?')}`, 'y'))) { manualChat(name, ws); return; }
  if (await oc.openChat(name, ws)) { say('Opened. Type your message in the new window.'); return; }
  say('Could not open a new window.');
  manualChat(name, ws);
}

export async function simpleFlow() {
  if (!(await preflight())) return 1;
  // Start the slow parts now so they run while the user answers the questions.
  oc.warmAgents();
  let finished = false;
  const testing = firstOk().then((r) => { finished = true; return r; });
  const name = await askAgentName();
  if (!name) { say('No free name chosen. Nothing was saved.'); return 1; }
  let channel = await askChannel();
  const accounts = {};
  if (channel !== 'terminal') {
    const res = await resolveChannelOwner(name, channel);
    if (!res) return 1;
    channel = res.channel;
    if (res.account) accounts[channel] = res.account;
  }
  const creds = {};
  if (channel !== 'terminal') {
    const c = await askChannelCreds(channel);
    if (c === null) return 1;
    if (c) creds[channel] = c;
  }
  if (!finished) say('Testing Claude models. This can take a minute...');
  const { model, results } = await testing;
  if (!model) { say('None of the Claude models answered, so nothing was saved:'); showResults(results); guideNoModel(results); return 1; }
  out('\n'); say('Ready to create your agent:');
  out(`  ${getText('Name')}: ${name}\n  ${getText('Model (tested OK)')}: ${model}\n  ${getText('Chat')}: ${channel}\n`);
  if (!(await yesNo(getText('Create it?'), 'y'))) { say('Cancelled. Nothing was saved.'); return 1; }

  const gw = await stopGatewayForChange();
  if (!gw.ok) return 1;
  say('Creating your agent. OpenClaw can take a minute or two, please wait...');
  const { ok, backup } = await withRollback(() => oc.saveAgent({ name, model, channels: [channel], creds, accounts }));
  await restartGatewayIfStopped(gw.stopped);
  if (!ok) { say('Setup failed. Your previous OpenClaw settings were restored.'); return 1; }
  const f = agentConfPath(name);
  setConf(f, 'NAME', name); setConf(f, 'MODEL', model); setConf(f, 'CHANNEL', channel); setConf(f, 'MODE', 'simple'); setConf(f, 'BACKUP', backup);
  await afterCreate(name, oc.defaultWorkspace(name), [channel], accounts);
  return 0;
}