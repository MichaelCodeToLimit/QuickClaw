// Remove one agent, all agents made by QuickClaw, or every OpenClaw agent. Always asks first and backs up the config.
import fs from 'node:fs';
import path from 'node:path';
import { say, out, getText, menu, text, yesNo, userHome } from './ui.mjs';
import { agentConfPath } from './conf.mjs';
import * as oc from './oc.mjs';
import { guideInstallOpenClaw } from './guide.mjs';
import { stopGatewayForChange, restartGatewayIfStopped } from './simple.mjs';

const madeByQuickClaw = (name) => fs.existsSync(agentConfPath(name));

export async function uninstallFlow() {
  if (!oc.ocInstalled()) { guideInstallOpenClaw(); return 1; }
  const all = await oc.listAgentNames();
  if (!all.length) { say('OpenClaw has no agents, so there is nothing to remove.'); return 0; }
  const mine = all.filter(madeByQuickClaw);
  say('Agents found in OpenClaw:');
  for (const n of all) out(`  - ${n}${madeByQuickClaw(n) ? '  (made by QuickClaw)' : ''}\n`);

  const what = await menu(getText('What do you want to remove?'), [
    getText('One agent'), `${getText('All agents made by QuickClaw')} (${mine.length})`, `${getText('Every OpenClaw agent')} (${all.length})`, getText('Cancel'),
  ]);
  let targets = [];
  if (what === 1) targets = [all[(await menu(getText('Which agent?'), all)) - 1]];
  else if (what === 2) targets = mine;
  else if (what === 3) targets = all;
  else { say('Cancelled. Nothing was removed.'); return 0; }
  if (!targets.length) { say('There are no agents made by QuickClaw. Nothing was removed.'); return 0; }

  // OpenClaw never deletes its last remaining agent. Removing every agent therefore means resetting OpenClaw itself.
  const wipesAll = targets.length >= all.length;
  out('\n'); say(wipesAll ? 'These agents will be removed (by resetting OpenClaw):' : 'These agents will be removed:');
  for (const n of targets) out(`  - ${n}\n`);
  if (wipesAll) {
    say('OpenClaw never deletes its last remaining agent, so removing every agent means resetting OpenClaw itself.');
    say('A reset clears your OpenClaw settings, saved sign-ins and the chat history of ALL agents. OpenClaw and Claude Code stay installed. This cannot be undone. Your OpenClaw settings are backed up first.');
  } else say('Removing deletes each agent, its files and its chat history. This cannot be undone. Your OpenClaw settings are backed up first.');
  if (what === 3) {
    const typed = await text(getText('Type DELETE ALL to confirm'), '');
    if (typed !== 'DELETE ALL') { say('Not confirmed. Nothing was removed.'); return 1; }
  } else if (!(await yesNo(getText(wipesAll ? 'Reset OpenClaw now?' : 'Remove them now?'), 'n'))) { say('Cancelled. Nothing was removed.'); return 1; }

  const gw = await stopGatewayForChange();
  if (!gw.ok) return 1;
  const backup = await oc.backupConfig();
  say(`Settings backed up to: ${backup}`);

  if (wipesAll) {
    if (!(await oc.resetOpenClaw())) {
      await restartGatewayIfStopped(gw.stopped);
      say('OpenClaw could not be reset, so nothing was removed. Try: openclaw reset');
      return 1;
    }
    for (const n of targets) {
      fs.rmSync(agentConfPath(n), { force: true });
      // The reset keeps the agents' own folders; they belong to agents that no longer exist.
      for (const d of [path.join(userHome(), '.openclaw', 'agents', n), path.join(userHome(), '.openclaw', `workspace-${n}`)]) {
        try { fs.rmSync(d, { recursive: true, force: true }); } catch { /* left for the user */ }
      }
    }
    out('\n');
    say(`Removed: ${targets.join(', ')}. OpenClaw was reset.`);
    say('The Gateway is left stopped. Your next QuickClaw setup starts it again.');
    return 0;
  }

  const removed = []; const failed = [];
  for (const n of targets) {
    if (await oc.deleteAgent(n)) {
      removed.push(n); fs.rmSync(agentConfPath(n), { force: true });
      // Windows sometimes refuses to move part of the agent's folder to the Recycle Bin and leaves it behind.
      const left = path.join(userHome(), '.openclaw', 'agents', n);
      if (fs.existsSync(left)) {
        try { fs.rmSync(left, { recursive: true, force: true }); } catch { /* reported below */ }
        if (fs.existsSync(left)) say(`OpenClaw left a folder behind that could not be deleted. It is safe to delete by hand: ${left}`);
      }
    } else failed.push(n);
  }
  await restartGatewayIfStopped(gw.stopped);
  out('\n');
  if (removed.length) say(`Removed: ${removed.join(', ')}`);
  if (failed.length) {
    say(`Could not remove: ${failed.join(', ')}. Try: openclaw agents delete NAME`);
    say('OpenClaw never deletes its last remaining agent. To start completely fresh, run: openclaw reset  (it asks what to clear and offers a backup first).');
    return 1;
  }
  return 0;
}
