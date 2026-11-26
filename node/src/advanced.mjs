// Advanced mode: every option, each with a Tip line.
import path from 'node:path';
import { say, out, tip, getText, menu, text, yesNo, userHome } from './ui.mjs';
import { setConf, agentConfPath } from './conf.mjs';
import * as oc from './oc.mjs';
import { testAll, showResults } from './models.mjs';
import { preflight } from './preflight.mjs';
import { guideNoModel, guideChannel } from './guide.mjs';
import { askAgentName, withRollback, afterCreate, ADV_CHANNELS, stopGatewayForChange, restartGatewayIfStopped, askChannelCreds, resolveChannelOwner } from './simple.mjs';

export async function advancedFlow() {
  if (!(await preflight())) return 1;
  // Start the slow parts now so they run while the user answers the questions.
  oc.warmAgents();
  let finished = false;
  const testing = testAll().then((r) => { finished = true; return r; });
  tip('The name is how you pick this agent later. Letters, numbers, - and _ only.');
  const name = await askAgentName();
  if (!name) { say('No free name chosen. Nothing was saved.'); return 1; }

  if (!finished) say('Testing Claude models. This can take a minute...');
  const rows = await testing; showResults(rows);
  const ok = rows.filter((r) => r.status === 'ok').map((r) => r.model);
  if (!ok.length) { say('None of the Claude models answered, so nothing was saved.'); guideNoModel(rows); return 1; }

  tip('The main model answers your messages. Only models that passed the test are listed.');
  const primary = ok[(await menu(getText('Main model'), ok)) - 1];
  let rest = ok.filter((m) => m !== primary);
  const fallbacks = [];
  tip('Fallbacks take over if the main model fails. They apply to every OpenClaw agent. Order matters.');
  while (rest.length) {
    const i = await menu(getText('Add a fallback model'), [getText('Done (no more)'), ...rest]);
    if (i === 1) break;
    const c = rest[i - 2]; fallbacks.push(c); rest = rest.filter((m) => m !== c);
  }

  tip("Chat apps let you talk to the agent outside the terminal. OpenClaw will ask for each app's token itself.");
  const channels = []; let left = [...ADV_CHANNELS];
  while (left.length) {
    const i = await menu(getText('Add a chat app'), [getText('Done (no more)'), ...left]);
    if (i === 1) break;
    const c = left[i - 2]; channels.push(c); left = left.filter((m) => m !== c);
  }
  if (!channels.length) channels.push('terminal');
  const creds = {}; const accounts = {};
  for (const c of [...channels]) {
    if (c === 'terminal') continue;
    const res = await resolveChannelOwner(name, c);
    if (!res) return 1;
    if (res.channel === 'terminal') { channels.splice(channels.indexOf(c), 1); continue; }
    if (res.account) accounts[c] = res.account;
    guideChannel(c);
    const got = await askChannelCreds(c);
    if (got === null) return 1;
    if (got) creds[c] = got;
  }

  tip("The workspace folder holds this agent's files and memory.");
  const ws = await text(getText('Workspace folder'), path.join(userHome(), '.openclaw', `workspace-${name}`));
  if (!oc.isSafeArg(ws)) { say('That folder name has characters that are not allowed. Nothing was saved.'); return 1; }
  tip('Personality: one line telling the agent how to behave. Press Enter to skip.');
  const personality = await text(getText('Personality'), '');
  tip("Autostart installs OpenClaw's background service so the agent is available after a restart.");
  const autostart = await yesNo(getText('Start OpenClaw automatically at login?'), 'n');

  out('\n'); say('Ready to create your agent:');
  out(`  ${getText('Name')}: ${name}\n  ${getText('Main model')}: ${primary}\n  ${getText('Fallbacks')}: ${fallbacks.length ? fallbacks.join(' ') : 'none'}\n`);
  out(`  ${getText('Chat')}: ${channels.join(' ')}\n  ${getText('Workspace')}: ${ws}\n  ${getText('Autostart')}: ${autostart ? 1 : 0}\n`);
  tip('Your current OpenClaw settings are backed up first and restored if anything fails.');
  if (!(await yesNo(getText('Create it?'), 'y'))) { say('Cancelled. Nothing was saved.'); return 1; }

  const gw = await stopGatewayForChange();
  if (!gw.ok) return 1;
  say('Creating your agent. OpenClaw can take a minute or two, please wait...');
  const { ok: saved, backup } = await withRollback(async () => {
    let good = await oc.saveAgent({ name, model: primary, channels: channels.length ? channels : ['terminal'], workspace: ws, creds, accounts });
    for (const m of fallbacks) if (good && !(await oc.setFallback(m))) good = false;
    if (good && personality) good = oc.writePersonality(ws, personality);
    if (good && autostart) good = await oc.installGateway();
    return good;
  });
  await restartGatewayIfStopped(gw.stopped);
  if (!saved) { say('Setup failed. Your previous OpenClaw settings were restored.'); return 1; }
  const f = agentConfPath(name);
  setConf(f, 'NAME', name); setConf(f, 'MODEL', primary); setConf(f, 'FALLBACKS', fallbacks.join(' '));
  setConf(f, 'CHANNELS', channels.join(' ')); setConf(f, 'WORKSPACE', ws); setConf(f, 'PERSONALITY', personality);
  setConf(f, 'AUTOSTART', autostart ? '1' : '0'); setConf(f, 'MODE', 'advanced'); setConf(f, 'BACKUP', backup);
  await afterCreate(name, ws, channels, accounts);
  return 0;
}