// Customise tool: change an agent made by QuickClaw. Backs up first; touches only what you change.
import fs from 'node:fs';
import path from 'node:path';
import { say, getText, menu, text, userHome } from './ui.mjs';
import { setConf, getConf, agentsDir, agentConfPath } from './conf.mjs';
import * as oc from './oc.mjs';
import { testAll, showResults } from './models.mjs';
import { preflight } from './preflight.mjs';
import { guideNoModel, guideChannel, guideWhatsAppQr } from './guide.mjs';
import { ADV_CHANNELS, askChannelCreds, stopGatewayForChange, restartGatewayIfStopped, resolveChannelOwner } from './simple.mjs';

const savedAgents = () => (fs.existsSync(agentsDir()) ? fs.readdirSync(agentsDir()).filter((f) => f.endsWith('.conf')).map((f) => f.slice(0, -5)).sort() : []);

async function pickAgent() {
  const names = savedAgents();
  if (!names.length) { say('No agents made by QuickClaw were found.'); return null; }
  if (names.length === 1) return names[0];
  return names[(await menu(getText('Which agent?'), names)) - 1];
}

async function chooseModel(name, rows) {
  const ok = rows.filter((r) => r.status === 'ok').map((r) => r.model);
  if (!ok.length) { say('None of the Claude models answered. Nothing was changed.'); guideNoModel(rows); return; }
  const model = ok[(await menu(getText('Main model'), ok)) - 1];
  const backup = await oc.backupConfig();
  if (!(await oc.setAgentModel(name, model))) { await oc.restoreConfig(backup); say('Change failed. Your previous OpenClaw settings were restored.'); return; }
  setConf(agentConfPath(name), 'MODEL', model);
}

async function changeModel(name) {
  say('Testing Claude models. This can take a few minutes...');
  const rows = await testAll(); showResults(rows);
  await chooseModel(name, rows);
}

async function retest(name) {
  const cur = getConf(agentConfPath(name), 'MODEL');
  say('Testing Claude models. This can take a few minutes...');
  const rows = await testAll(); showResults(rows);
  if (rows.some((r) => r.model === cur && r.status === 'ok')) { say('Your main model still works.'); return; }
  say('Your main model no longer works. Pick another one.');
  await chooseModel(name, rows);
}

async function editPersonality(name) {
  const f = agentConfPath(name);
  const ws = getConf(f, 'WORKSPACE') || path.join(userHome(), '.openclaw', `workspace-${name}`);
  const t = await text(getText('Personality (one line)'), '');
  if (!t) return;
  await oc.backupConfig();
  oc.writePersonality(ws, t);
  setConf(f, 'PERSONALITY', t);
}

async function addChatApp(name) {
  const i = await menu(getText('Add a chat app'), [getText('Cancel'), ...ADV_CHANNELS]);
  if (i === 1) return;
  const ch = ADV_CHANNELS[i - 2];
  const res = await resolveChannelOwner(name, ch);
  if (!res || res.channel === 'terminal') return;
  const account = res.account;
  guideChannel(ch);
  const creds = await askChannelCreds(ch);
  if (creds === null) return;
  const gw = await stopGatewayForChange();
  if (!gw.ok) return;
  const backup = await oc.backupConfig();
  const ok = await oc.addChannel(name, ch, creds, account);
  if (!ok) { await oc.restoreConfig(backup); say('Change failed. Your previous OpenClaw settings were restored.'); }
  await restartGatewayIfStopped(gw.stopped);
  if (!ok) return;
  const f = agentConfPath(name);
  setConf(f, 'CHANNELS', `${getConf(f, 'CHANNELS')} ${ch}`.trim());
  if (ch === 'whatsapp') { guideWhatsAppQr(); if (!(await oc.linkChannel(name, 'whatsapp', account))) say('WhatsApp was not linked. Link it later with: openclaw channels login --channel whatsapp'); }
}

async function autostart(name) {
  const backup = await oc.backupConfig();
  if (!(await oc.installGateway())) { await oc.restoreConfig(backup); say('Change failed.'); return; }
  setConf(agentConfPath(name), 'AUTOSTART', '1');
}

export async function customizeFlow() {
  if (!(await preflight())) return 1;
  const name = await pickAgent();
  if (!name) return 1;
  for (;;) {
    const i = await menu(`${getText('What do you want to change for')} ${name}?`, [
      getText('Re-test models'), getText('Change main model'), getText('Edit personality'),
      getText('Add a chat app'), getText('Turn on autostart'), getText('Quit')]);
    if (i === 1) await retest(name);
    else if (i === 2) await changeModel(name);
    else if (i === 3) await editPersonality(name);
    else if (i === 4) await addChatApp(name);
    else if (i === 5) await autostart(name);
    else return 0;
  }
}