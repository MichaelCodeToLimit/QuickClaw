import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const NODE_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const FAKES = path.resolve(NODE_ROOT, '..', 'fakes');
const ORIG = { ...process.env };

export function setupEnv() {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'claw-'));
  const home = path.join(tmp, 'h h');
  fs.mkdirSync(path.join(home, '.openclaw'), { recursive: true });
  Object.assign(process.env, {
    CLAW_TEST: '1', USERPROFILE: home, HOME: home,
    CLAW_HOME: path.join(tmp, 'c h'), CLAW_BACKUP_ROOT: path.join(tmp, 'backups'),
    STUB_LOG: path.join(tmp, 'stub.log'),
    PATH: FAKES + path.delimiter + ORIG.PATH,
    CLAW_TEST_TIMEOUT: '6', STUB_WORKING: 'claude-sonnet-5-5 claude-haiku-5-5',
    // Never look at (or stop) a real Gateway on this machine: use an unused port unless a test picks its own.
    CLAW_GATEWAY_PORT: String(30000 + Math.floor(Math.random() * 20000)),
  });
  fs.writeFileSync(process.env.STUB_LOG, '');
  for (const k of ['STUB_LOGIN', 'STUB_HANG', 'STUB_FAIL_ADD', 'STUB_SLOW_ADD', 'CLAW_WORKSPACE', 'CLAW_CONF', 'CLAW_LANG', 'CLAW_ROOT', 'ANTHROPIC_API_KEY']) delete process.env[k];
  return { tmp, home };
}

export function restoreEnv(tmp) {
  for (const k of Object.keys(process.env)) if (!(k in ORIG)) delete process.env[k];
  Object.assign(process.env, ORIG);
  if (tmp) fs.rmSync(tmp, { recursive: true, force: true });
}

export const stubLog = () => fs.readFileSync(process.env.STUB_LOG, 'utf8');

// Runs `node bin/quickclaw.mjs ...args` with the given stdin text.
export function runCli(args, answers = '', { noTestMode = false } = {}) {
  return new Promise((resolve) => {
    const env = { ...process.env };
    if (noTestMode) delete env.CLAW_TEST;
    const child = spawn(process.execPath, [path.join(NODE_ROOT, 'bin', 'quickclaw.mjs'), ...args], { env, stdio: ['pipe', 'pipe', 'pipe'] });
    let out = '';
    child.stdout.on('data', (d) => (out += d));
    child.stderr.on('data', (d) => (out += d));
    child.on('close', (code) => resolve({ code, out }));
    child.stdin.end(answers);
  });
}

export function mkAgent(name, model) {
  const dir = path.join(process.env.CLAW_HOME, 'agents');
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, `${name}.conf`), `NAME=${name}\nMODEL=${model}\nCHANNEL=terminal\nMODE=simple\n`);
}
export function confOf(name, key) {
  const f = path.join(process.env.CLAW_HOME, 'agents', `${name}.conf`);
  const hit = fs.readFileSync(f, 'utf8').split('\n').filter((l) => l.startsWith(key + '='));
  return hit.length ? hit[hit.length - 1].slice(key.length + 1) : '';
}