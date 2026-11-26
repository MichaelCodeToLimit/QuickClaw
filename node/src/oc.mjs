// Everything that touches `openclaw` or `claude` lives here (see docs/openclaw-commands.md).
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { getText, userHome, isPlain, out } from './ui.mjs';

const WIN = process.platform === 'win32';
let current = null;

// On Windows, openclaw is a .cmd shim and needs a shell, so refuse characters that could escape the command line.
export function isSafeArg(a) { return !/["%&|<>^`\r\n]/.test(a); }
const quoteWin = (a) => (/^[\w@+=:,./\\-]+$/.test(a) ? a : `"${a}"`);

function start(cmd, args, stdio) {
  if (WIN) {
    for (const a of args) if (!isSafeArg(a)) throw new Error(`Unsafe argument: ${a}`);
    return spawn([cmd, ...args.map(quoteWin)].join(' '), { shell: true, stdio, windowsHide: true });
  }
  return spawn(cmd, args, { stdio, detached: true });
}
function killTree(child) {
  try {
    if (WIN) spawnSync('taskkill', ['/T', '/F', '/PID', String(child.pid)], { stdio: 'ignore' });
    else process.kill(-child.pid, 'SIGKILL');
  } catch { /* already gone */ }
}
export function abortCurrent() { if (current) killTree(current); }

export function findExe(name) {
  const exts = WIN ? (process.env.PATHEXT || '.EXE;.CMD').split(';') : [''];
  for (const dir of (process.env.PATH || '').split(path.delimiter)) {
    for (const e of exts) { const f = path.join(dir, name + e); if (fs.existsSync(f)) return f; }
  }
  return null;
}
export const claudeInstalled = () => !!findExe('claude');
export const ocInstalled = () => !!findExe('openclaw');

// -> { code, out, timedOut }; code 124 on timeout
export function runCapture(cmd, args, timeoutSec = 60) {
  return new Promise((resolve) => {
    let done = false; let buf = ''; let timedOut = false;
    const finish = (r) => { if (!done) { done = true; clearTimeout(timer); resolve(r); } };
    let child;
    try { child = start(cmd, args, ['ignore', 'pipe', 'pipe']); } catch (e) { return resolve({ code: 127, out: String(e.message), timedOut: false }); }
    child.stdout.on('data', (d) => (buf += d)); child.stderr.on('data', (d) => (buf += d));
    const timer = setTimeout(() => { timedOut = true; killTree(child); finish({ code: 124, out: buf, timedOut: true }); }, timeoutSec * 1000);
    child.on('error', (e) => finish({ code: 127, out: String(e), timedOut: false }));
    child.on('close', (code) => finish({ code: timedOut ? 124 : code ?? 1, out: buf, timedOut }));
  });
}

// Runs attached to the console so the tool's own prompts work. -> true on exit code 0
export function runInherit(cmd, args) {
  return new Promise((resolve) => {
    let child;
    try { child = start(cmd, args, [isPlain() ? 'ignore' : 'inherit', 'inherit', 'inherit']); } catch { return resolve(false); }
    current = child;
    child.on('error', () => { current = null; resolve(false); });
    child.on('close', (code) => { current = null; resolve(code === 0); });
  });
}

export async function claudeLoginKind() {
  const r = await runCapture('claude', ['auth', 'status', '--text'], 30);
  if (/not logged in/i.test(r.out)) return 'none';
  if (process.env.ANTHROPIC_API_KEY || /api key/i.test(r.out)) return 'api';
  return 'subscription';
}

// Short, human reason for a failed `openclaw agent exec` run (it prints JSON with error.message).
export function failReason(out) {
  // Known causes get a plain-words hint instead of OpenClaw's raw message.
  if (/memory is too low/i.test(out)) return getText('Host memory is too low for another CLI live session. Close some programs to free memory, then try again.');
  if (/EBUSY|resource busy or locked/i.test(out)) return getText('OpenClaw hit a locked temporary file (EBUSY) while cleaning up. Try again; antivirus scanning of the temp folder can cause this.');
  const m = out.match(/"message":\s*"((?:[^"\\]|\\.)*)"/);
  if (m) return m[1].replace(/\\"/g, '"').replace(/\\\\/g, '\\').slice(0, 200);
  const line = out.split(/\r?\n/).find((l) => l.trim() && !/^\s*[{[]/.test(l));
  return (line || '').trim().slice(0, 200) || getText('failed');
}

// OpenClaw 2026.11 on Windows can fail to delete its temp folder (EBUSY) AFTER the model has answered. It reports
// ok:false with error.kind "cleanup" but a non-empty "final" reply. The test message itself worked, so count it.
export function answeredButCleanupFailed(out) {
  const fin = out.match(/"final":\s*"((?:[^"\\]|\\.)+)"/);
  return !!(fin && fin[1].trim()) && /"kind":\s*"cleanup"/.test(out);
}

// Sends a real test message through OpenClaw's Claude CLI route (your Claude Code login).
// Isolated, so no existing agent or workspace is touched. -> { ok, timedOut, reason }
export async function testModel(model, timeoutSec = 60) {
  const r = await runCapture('openclaw', ['agent', 'exec', 'Reply with the single word OK.', '--model', model, '--json',
    '--isolated', '--no-auth-env-only', '--cwd', os.tmpdir(), '--timeout', String(Math.max(timeoutSec - 5, 5))], timeoutSec);
  if (r.timedOut) return { ok: false, timedOut: true, reason: `${getText('timed out after')} ${timeoutSec}s` };
  if (r.code !== 0 && !answeredButCleanupFailed(r.out)) return { ok: false, timedOut: false, reason: failReason(r.out) };
  if (!r.out.trim()) return { ok: false, timedOut: false, reason: getText('no reply') };
  return { ok: true, timedOut: false, reason: '' };
}
// Fast screen (a few seconds): asks Claude Code directly. Only a screen: the real test still goes through OpenClaw.
// -> { ok, timedOut, reason }
export async function quickCheck(model, timeoutSec = 45) {
  const bare = model.replace('claude-cli/', '');
  const r = await runCapture('claude', ['-p', 'Reply with the single word OK.', '--model', bare, '--output-format', 'text', '--max-turns', '1'], timeoutSec);
  if (r.timedOut) return { ok: false, timedOut: true, reason: `${getText('timed out after')} ${timeoutSec}s` };
  if (r.code !== 0) return { ok: false, timedOut: false, reason: failReason(r.out) };
  if (!r.out.trim()) return { ok: false, timedOut: false, reason: getText('no reply') };
  return { ok: true, timedOut: false, reason: '' };
}
export async function configPath() {
  const r = await runCapture('openclaw', ['config', 'file'], 60);
  const lines = r.out.split(/\r?\n/).filter((l) => l.trim());
  return lines.length ? lines[lines.length - 1].trim() : '';
}
// `openclaw agents list` takes about 10 s, so start it early (while the user answers questions) and use it once.
let warmed = null;
export function warmAgents() { warmed = runCapture('openclaw', ['agents', 'list'], 60); }
export async function agentExists(name) {
  const pending = warmed; warmed = null;
  const r = await (pending || runCapture('openclaw', ['agents', 'list'], 60));
  const esc = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  return r.out.split(/\r?\n/).some((l) => new RegExp(`(^|\\W)${esc}(\\W|$)`).test(l));
}

export const defaultWorkspace = (name) => process.env.CLAW_WORKSPACE || path.join(userHome(), '.openclaw', `workspace-${name}`);

// ---- Gateway and chat window
const gwPort = () => Number(process.env.CLAW_GATEWAY_PORT || 18789);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
// Is something listening on the local Gateway port? (a quick TCP check, no OpenClaw start-up cost)
export function gatewayUp(timeoutMs = 1500) {
  return new Promise((resolve) => {
    const s = net.connect({ host: '127.0.0.1', port: gwPort() });
    const done = (v) => { s.destroy(); resolve(v); };
    s.setTimeout(timeoutMs, () => done(false));
    s.on('connect', () => done(true));
    s.on('error', () => done(false));
  });
}
// Starts the installed Gateway service, then waits until it accepts connections. -> boolean
async function waitForGateway(sec) {
  for (let i = 0; i < sec; i++) { if (await gatewayUp()) return true; await sleep(1000); }
  return false;
}
// Starting takes about 45 s on a normal PC. First try the installed service (`gateway start`). A stale or missing
// service (common after a reinstall) never comes up, so after a short wait run the Gateway itself, hidden and detached.
export async function startGateway(waitSec = Number(process.env.CLAW_GATEWAY_WAIT || 90)) {
  await runCapture('openclaw', ['gateway', 'start'], 60);
  if (await waitForGateway(Math.min(25, Math.ceil(waitSec / 3)))) return true;
  try {
    const child = WIN ? spawn('openclaw gateway run', { shell: true, detached: true, stdio: 'ignore', windowsHide: true })
      : spawn('openclaw', ['gateway', 'run'], { detached: true, stdio: 'ignore' });
    child.on('error', () => {}); child.unref();
  } catch { return false; }
  return waitForGateway(waitSec);
}

// ---- Stopping the Gateway. OpenClaw can only add or delete an agent while the Gateway is stopped.
// The process listening on the Gateway port (-> pid or 0). Windows: netstat; elsewhere: lsof.
async function listenerPid(port) {
  if (WIN) {
    const r = await runCapture('netstat', ['-ano', '-p', 'tcp'], 20);
    for (const l of r.out.split(/\r?\n/)) {
      const m = l.match(/^\s*TCP\s+\S+:(\d+)\s+\S+\s+LISTENING\s+(\d+)/i);
      if (m && Number(m[1]) === port) return Number(m[2]);
    }
    return 0;
  }
  const r = await runCapture('lsof', ['-ti', `tcp:${port}`, '-sTCP:LISTEN'], 20);
  return Number(r.out.split(/\s+/).find((x) => /^\d+$/.test(x)) || 0);
}
async function commandLineOf(pid) {
  const r = WIN ? await runCapture('powershell', ['-NoProfile', '-Command', `(Get-CimInstance Win32_Process -Filter 'ProcessId=${pid}').CommandLine`], 30)
    : await runCapture('ps', ['-p', String(pid), '-o', 'command='], 20);
  return r.out;
}
async function waitForGatewayDown(sec) {
  for (let i = 0; i < sec; i++) { if (!(await gatewayUp())) return true; await sleep(1000); }
  return false;
}
// Stops the Gateway: first the installed service, then (if something still listens) the `openclaw gateway run`
// process, but only after checking its command line, so no unrelated program is ever stopped. -> boolean (it is down)
export async function stopGateway() {
  await runCapture('openclaw', ['gateway', 'stop', '--force'], 60);
  if (await waitForGatewayDown(6)) return true;
  const pid = await listenerPid(gwPort());
  if (pid && pid !== process.pid) {
    const cmd = await commandLineOf(pid);
    if (/openclaw/i.test(cmd) && /gateway/i.test(cmd)) {
      if (WIN) spawnSync('taskkill', ['/T', '/F', '/PID', String(pid)], { stdio: 'ignore' });
      else { try { process.kill(pid, 'SIGTERM'); } catch { /* gone */ } }
    }
  }
  return waitForGatewayDown(10);
}

// ---- Chat apps and agents
// Links a chat app that needs a code scan or sign-in (WhatsApp shows a QR code in this window). Needs the Gateway.
export const linkChannel = (agent, channel, account = '') => runInherit('openclaw', ['channels', 'login', '--channel', channel, '--agent', agent, ...(account ? ['--account', account] : [])]);
// Names of all OpenClaw agents (from `openclaw agents list`).
export async function listAgentNames() {
  const r = await runCapture('openclaw', ['agents', 'list'], 60);
  return r.out.split(/\r?\n/).map((l) => l.match(/^-\s+([A-Za-z0-9_-]+)/)).filter(Boolean).map((m) => m[1]);
}
export const deleteAgent = (name) => runInherit('openclaw', ['agents', 'delete', name, '--force']);
// Clears OpenClaw's settings, saved sign-ins and sessions (keeps OpenClaw installed). The only way to remove its last agent.
export const resetOpenClaw = () => runInherit('openclaw', ['reset', '--non-interactive', '--scope', 'config+creds+sessions', '--yes']);

// OpenClaw adds a "Proactive check (NAME)" automation that wakes the agent every 30 minutes. On a PC with little free
// memory every run fails, floods the chat with errors and uses plan usage. QuickClaw removes it (needs the Gateway).
// -> number of automations removed
export async function removeProactiveChecks(name) {
  const r = await runCapture('openclaw', ['automations', 'list', '--all', '--json'], 60);
  const i = r.out.indexOf('{');
  let jobs = [];
  try { jobs = JSON.parse(r.out.slice(i)).jobs || []; } catch { return 0; }
  let n = 0;
  for (const j of jobs) {
    if (j && j.name === `Proactive check (${name})` && /^[0-9a-f-]{8,}$/i.test(String(j.id))) {
      if ((await runCapture('openclaw', ['automations', 'rm', String(j.id)], 60)).code === 0) n++;
    }
  }
  return n;
}

const UNSAFE_WIN = /["%&|<>^`\r\n]/;
const UNSAFE_UNIX = /["'\\$`\r\n]/;
// How to open `openclaw tui` for an agent in a new terminal window or tab. Pure, so it can be tested.
// OpenClaw's TUI picks the agent automatically when started inside that agent's workspace folder.
// -> { cmd, args, shell } or null when it cannot be done safely or no terminal was found
export function chatLaunch({ platform, name, ws, has }) {
  if ((platform === 'win32' ? UNSAFE_WIN : UNSAFE_UNIX).test(ws) || !/^[A-Za-z0-9_-]+$/.test(name)) return null;
  if (platform === 'win32') {
    if (has('wt')) return { cmd: 'wt', args: ['-w', '0', 'new-tab', '--title', name, '-d', ws, 'cmd', '/k', 'openclaw', 'tui'], shell: false };
    return { cmd: `start "QuickClaw ${name}" /D "${ws}" cmd /k openclaw tui`, args: [], shell: true };
  }
  const line = `cd "${ws}" && openclaw tui`;
  if (platform === 'darwin') {
    return { cmd: 'osascript', args: ['-e', 'tell application "Terminal"', '-e', 'activate', '-e', `do script "${line}"`, '-e', 'end tell'], shell: false };
  }
  const script = `${line}; exec "$SHELL"`;
  if (has('gnome-terminal')) return { cmd: 'gnome-terminal', args: ['--', 'bash', '-lc', script], shell: false };
  if (has('konsole')) return { cmd: 'konsole', args: ['-e', 'bash', '-lc', script], shell: false };
  if (has('x-terminal-emulator')) return { cmd: 'x-terminal-emulator', args: ['-e', 'bash', '-lc', script], shell: false };
  if (has('xterm')) return { cmd: 'xterm', args: ['-e', 'bash', '-lc', script], shell: false };
  return null;
}
// Opens the chat window. CLAW_OPEN_LOG (tests) records the command instead of opening anything. -> boolean
export async function openChat(name, ws) {
  const l = chatLaunch({ platform: process.platform, name, ws, has: (n) => !!findExe(n) });
  if (!l) return false;
  if (process.env.CLAW_OPEN_LOG) { fs.appendFileSync(process.env.CLAW_OPEN_LOG, JSON.stringify(l) + '\n'); return true; }
  try {
    const child = l.shell ? spawn(l.cmd, { shell: true, detached: true, stdio: 'ignore', windowsHide: false })
      : spawn(l.cmd, l.args, { detached: true, stdio: 'ignore' });
    child.on('error', () => {}); child.unref();
    return true;
  } catch { return false; }
}

// ---- Chat apps, set up with QuickClaw's own questions instead of OpenClaw's guided screens.
// creds = { args: [...] } for apps QuickClaw asks about itself (Telegram, Discord, Slack, Signal, WhatsApp);
// undefined for any other app, which is left to OpenClaw's own guided setup.
// Most chat apps are separate OpenClaw plugins. Installs the one for `channel` if it is not installed yet. -> boolean
export async function ensureChannelPlugin(channel) {
  const r = await runCapture('openclaw', ['channels', 'list', '--all'], 90);
  const line = r.out.split(/\r?\n/).find((l) => new RegExp(`^-\\s+${channel}:`, 'i').test(l.trim()));
  if (!line || !/not installed/i.test(line)) return true;
  // OpenClaw offers two places to download from. Try npm first, then ClawHub, without asking.
  for (const [where, spec] of [['npm', `npm:@openclaw/${channel}`], ['ClawHub', `clawhub:@openclaw/${channel}`]]) {
    out(getText(`Installing the ${channel} add-on for OpenClaw from ${where}...`) + '\n');
    if (await runInherit('openclaw', ['plugins', 'install', spec, ...PLUGIN_FLAGS])) return true;
    out(getText(`Could not get it from ${where}.`) + '\n');
  }
  out(getText(`The ${channel} add-on could not be installed from npm or ClawHub. Check your internet connection and try again.`) + '\n');
  return false;
}
const PLUGIN_FLAGS = ['--accept-capabilities'];
// One account of a chat app can talk to only one agent. Which agent already owns the default account? -> agent id or ''
export async function channelOwner(channel) {
  const r = await runCapture('openclaw', ['agents', 'bindings', '--json'], 60);
  let list = [];
  try { list = JSON.parse(r.out.slice(r.out.indexOf('['))); } catch { return ''; }
  const hit = (Array.isArray(list) ? list : []).find((b) => b && b.match && b.match.channel === channel && !b.match.accountId);
  return hit ? String(hit.agentId) : '';
}
export async function setupChannel(agent, channel, creds, account = '') {
  const acct = account ? ['--account', account] : [];
  if (!creds) return runInherit('openclaw', ['channels', 'add', '--channel', channel, ...acct]);
  if (!(await ensureChannelPlugin(channel))) return false;
  return runInherit('openclaw', ['channels', 'add', '--channel', channel, '--agent', agent, ...acct, ...creds.args]);
}

// saveAgent({ name, model, channels, workspace, creds }) -> boolean   (creds: { [channel]: { args } })
export async function saveAgent({ name, model, channels = ['terminal'], workspace = '', creds = {}, accounts = {} }) {
  const ws = workspace || defaultWorkspace(name);
  const cfg = await configPath();
  let onboarded = false;
  if (!cfg || !fs.existsSync(cfg)) {
    if (!(await runInherit('openclaw', ['onboard', '--non-interactive', '--accept-risk', '--auth-choice', 'anthropic-cli', '--agent-name', name, '--workspace', ws, '--skip-channels', '--skip-daemon', '--skip-skills', '--skip-health']))) return false;
    onboarded = true;
  }
  // First-time onboarding (OpenClaw 2026.11) already creates the agent we named, so only set its model and chat apps.
  if (onboarded && (await agentExists(name))) {
    if (!(await setAgentModel(name, model))) return false;
    for (const c of channels) if (c !== 'terminal' && !(await addChannel(name, c, creds[c], accounts[c]))) return false;
    return true;
  }
  const args = ['agents', 'add', name, '--non-interactive', '--workspace', ws, '--model', model];
  for (const c of channels) if (c !== 'terminal') args.push('--bind', accounts[c] ? `${c}:${accounts[c]}` : c);
  if (!(await runInherit('openclaw', args))) return false;
  for (const c of channels) if (c !== 'terminal' && !(await setupChannel(name, c, creds[c], accounts[c]))) return false;
  return true;
}
export const setFallback = (model) => runInherit('openclaw', ['models', 'fallbacks', 'add', model]);
export const installGateway = () => runInherit('openclaw', ['gateway', 'install']);
export const setAgentModel = (agent, model) => runInherit('openclaw', ['config', 'set', `agents.entries.${agent}.model`, model]);
export async function addChannel(agent, channel, creds, account = '') {
  if (!(await runInherit('openclaw', ['agents', 'bind', '--agent', agent, '--bind', account ? `${channel}:${account}` : channel]))) return false;
  return setupChannel(agent, channel, creds, account);
}
export function writePersonality(workspace, text) {
  fs.mkdirSync(workspace, { recursive: true });
  fs.appendFileSync(path.join(workspace, 'SOUL.md'), `\n${text}\n`);
  return true;
}

const stamp = () => new Date().toISOString().replace(/[-:T]/g, '').slice(0, 14);
export async function backupConfig() {
  const cfg = await configPath();
  const root = process.env.CLAW_BACKUP_ROOT || path.join(userHome(), '.quickclaw', 'backups');
  const dir = path.join(root, `${stamp()}-${process.pid}-${Date.now() % 100000}`);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'path.txt'), cfg + '\n');
  if (cfg && fs.existsSync(cfg)) fs.copyFileSync(cfg, path.join(dir, 'openclaw.json'));
  else fs.writeFileSync(path.join(dir, 'none'), '');
  return dir;
}
export async function restoreConfig(dir) {
  const cfg = fs.readFileSync(path.join(dir, 'path.txt'), 'utf8').split('\n')[0].trim();
  if (!cfg) return;
  if (fs.existsSync(path.join(dir, 'none'))) fs.rmSync(cfg, { force: true });
  else { fs.mkdirSync(path.dirname(cfg), { recursive: true }); fs.copyFileSync(path.join(dir, 'openclaw.json'), cfg); }
}