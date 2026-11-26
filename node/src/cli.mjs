// Entry point: quickclaw setup [--mode simple|advanced] [--lang xx] | quickclaw customize [--lang xx]
import { needTty, out, getText, menu, banner } from './ui.mjs';
import { simpleFlow } from './simple.mjs';
import { advancedFlow } from './advanced.mjs';
import { customizeFlow } from './customize.mjs';
import { uninstallFlow } from './uninstall.mjs';

const [cmd = 'setup', ...rest] = process.argv.slice(2);
let mode = '';
for (let i = 0; i < rest.length; i++) {
  if (rest[i] === '--mode') mode = rest[++i];
  else if (rest[i] === '--lang') process.env.CLAW_LANG = rest[++i];
}
if (!['setup', 'customize', 'uninstall'].includes(cmd)) {
  out('Usage: quickclaw setup [--mode simple|advanced] [--lang xx]\n       quickclaw customize [--lang xx]\n       quickclaw uninstall [--lang xx]\n');
  process.exit(2);
}
needTty();
banner(cmd === 'customize' ? 'CUSTOMISE YOUR AGENT' : cmd === 'uninstall' ? 'REMOVE AGENTS' : 'AGENT SETUP WIZARD');
let code;
if (cmd === 'customize') code = await customizeFlow();
else if (cmd === 'uninstall') code = await uninstallFlow();
else {
  if (!mode) mode = (await menu(getText('How do you want to set up?'), [getText('Simple (recommended)'), getText('Advanced')])) === 2 ? 'advanced' : 'simple';
  code = mode === 'advanced' ? await advancedFlow() : await simpleFlow();
}
process.exit(code);