// KEY=value store. Writes are atomic (temp file, then rename).
import fs from 'node:fs';
import path from 'node:path';
import { userHome } from './ui.mjs';

const read = (file) => (fs.existsSync(file) ? fs.readFileSync(file, 'utf8').split('\n').map((l) => l.replace(/\r$/, '')).filter((l) => l !== '') : []);

export function setConf(file, key, value) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const lines = read(file).filter((l) => !l.startsWith(key + '='));
  lines.push(`${key}=${value}`);
  const tmp = `${file}.tmp.${process.pid}`;
  fs.writeFileSync(tmp, lines.join('\n') + '\n');
  fs.renameSync(tmp, file);
}
export function getConf(file, key) {
  const hit = read(file).filter((l) => l.startsWith(key + '='));
  return hit.length ? hit[hit.length - 1].slice(key.length + 1) : '';
}
export const agentsDir = () => path.join(process.env.CLAW_HOME || path.join(userHome(), '.quickclaw'), 'agents');
export const agentConfPath = (name) => path.join(agentsDir(), `${name}.conf`);