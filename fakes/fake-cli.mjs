#!/usr/bin/env node
// Fake `openclaw` and `claude` programs for tests. Usage: fake-cli.mjs <openclaw|claude> <args...>
// Env: STUB_LOG, STUB_LOGIN=subscription|api|none, STUB_WORKING="m1 m2", STUB_HANG="m3",
//      STUB_CONFIG, STUB_SLOW_ADD=<seconds>, STUB_FAIL_ADD=1, STUB_FAIL_DELETE=1, CLAW_BACKUP_ROOT
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';

const [prog, ...args] = process.argv.slice(2);
const env = process.env;
const home = env.USERPROFILE || env.HOME || '.';
const cfg = env.STUB_CONFIG || path.join(home, '.openclaw', 'openclaw.json');
const agentsFile = path.join(path.dirname(cfg), 'agents.txt');
const log = (line) => { if (env.STUB_LOG) fs.appendFileSync(env.STUB_LOG, line + '\n'); };
const has = (list, w) => (list || '').split(/\s+/).filter(Boolean).includes(w);
const after = (k) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : undefined; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const fail = (msg, code = 1) => { process.stderr.write(msg + '\n'); process.exit(code); };
const agentNames = () => (fs.existsSync(agentsFile) ? fs.readFileSync(agentsFile, 'utf8').split(/\r?\n/).filter(Boolean) : []);

log(`${prog} ${args.join(' ')}`);

if (prog === 'claude') {
  if (args[0] === '-p') {
    const m = (after('--model') || '').replace('claude-cli/', '');
    if (env.STUB_LOWMEM_FIRST && env.STUB_LOG) {
      // Like a PC with little free memory: the first N Claude sessions are refused (the ones started together).
      const f = env.STUB_LOG + '.mem'; const n = fs.existsSync(f) ? Number(fs.readFileSync(f, 'utf8')) : 0;
      fs.writeFileSync(f, String(n + 1));
      if (n < Number(env.STUB_LOWMEM_FIRST)) fail('Host memory is too low for another CLI live session.');
    }
    if (has(env.STUB_HANG, m)) await sleep(30000);
    if (has(env.STUB_WORKING, m)) { console.log('OK'); process.exit(0); }
    fail(env.STUB_CLAUDE_ERROR || m + ' requires usage credits on this plan');
  }
  if (args[0] === '--version') console.log('2.1.282 (Claude Code)');
  else if (args[0] === 'auth' && args[1] === 'status') {
    const kind = env.STUB_LOGIN || 'subscription';
    if (kind === 'none') { console.log('Login: Expired — log in again'); console.log('Not logged in. Run claude auth login to authenticate.'); }
    else if (kind === 'api') { console.log('Login: API key (ANTHROPIC_API_KEY)'); console.log('Anthropic base URL: https://api.anthropic.com'); }
    else { console.log('Login: Claude subscription (Max)'); console.log('Email: test@example.com'); }
  }
  process.exit(0);
}

const two = `${args[0]} ${args[1]}`;
if (two === 'agent exec') {
  const model = (after('--model') || '').replace(/^(anthropic|claude-cli)\//, '');
  if (has(env.STUB_HANG, model)) await sleep(30000);
  if (has(env.STUB_CLEANUP_FAIL, model)) {
    // Like OpenClaw 2026.11 on Windows: the model answered, but deleting its temp folder failed.
    console.log(JSON.stringify({ ok: false, status: 'error', final: 'OK', payloads: [{ text: 'OK' }], error: { message: 'Agent exec cleanup failed: EBUSY: resource busy or locked', kind: 'cleanup' } }, null, 2));
    process.exit(1);
  }
  if (has(env.STUB_WORKING, model)) { console.log('{"reply":"OK"}'); process.exit(0); }
  console.log(JSON.stringify({ ok: false, status: 'error', final: '', error: { message: `model ${model} is not available on this plan` } }, null, 2));
  process.stderr.write('[diagnostic] lane task error\n');
  process.exit(1);
} else if (two === 'gateway start' || two === 'gateway run') {
  // Pretend to start the Gateway: listen on CLAW_GATEWAY_PORT for a few seconds.
  // STUB_GATEWAY_FAIL: nothing ever starts. STUB_GATEWAY_START_FAIL: only the service start does nothing (stale service).
  if (env.CLAW_GATEWAY_PORT && !env.STUB_GATEWAY_FAIL && !(two === 'gateway start' && env.STUB_GATEWAY_START_FAIL)) {
    const code = "require('net').createServer().listen(" + Number(env.CLAW_GATEWAY_PORT) + ",'127.0.0.1');setTimeout(()=>process.exit(),20000)";
    spawn(process.execPath, ['-e', code], { detached: true, stdio: 'ignore' }).unref();
  }
} else if (two === 'automations list') {
  // STUB_PROACTIVE=<agent>: OpenClaw has added a "Proactive check (<agent>)" automation, plus an unrelated one.
  const jobs = [{ id: 'ff280562-16f2-4117-a2c1-d900894cf8fb', name: 'Memory Dreaming Promotion' }];
  if (env.STUB_PROACTIVE) jobs.push({ id: '5a92fd46-bdf7-4d3b-9746-63fe77692c23', name: `Proactive check (${env.STUB_PROACTIVE})` });
  console.log('OpenClaw 2026.11.10 banner line\n' + JSON.stringify({ jobs }, null, 2));
} else if (two === 'config file') {
  console.log(cfg);
} else if (two === 'agents list') {
  // Like OpenClaw: a header, then one "- name" line per agent.
  if (agentNames().length) { console.log('Agents:'); for (const n of agentNames()) console.log('- ' + n); }
} else if (two === 'agents delete') {
  if (env.STUB_FAIL_DELETE) fail('delete failed');
  const keep = agentNames().filter((n) => n !== args[2]);
  fs.writeFileSync(agentsFile, keep.length ? keep.join('\n') + '\n' : '');
} else if (two === 'agents bindings') {
  // STUB_BINDINGS="agent:channel agent2:channel2": routing bindings that already exist (default accounts).
  const list = String(env.STUB_BINDINGS || '').split(/\s+/).filter(Boolean).map((s) => { const [agentId, channel] = s.split(':'); return { agentId, match: { channel }, description: channel }; });
  console.log(JSON.stringify(list, null, 2));
} else if (two === 'channels list') {
  // Like OpenClaw: Telegram is bundled, the other apps are separate plugins that must be installed first.
  const pf = path.join(path.dirname(cfg), 'plugins.txt');
  const inst = fs.existsSync(pf) ? fs.readFileSync(pf, 'utf8').split(/\r?\n/).filter(Boolean) : [];
  for (const [id, label] of [['discord', 'Discord'], ['signal', 'Signal'], ['slack', 'Slack'], ['telegram', 'Telegram'], ['whatsapp', 'WhatsApp']]) {
    console.log('- ' + label + ': ' + (id === 'telegram' || inst.includes(id) ? 'installed' : 'not installed') + ', not configured, disabled');
  }
} else if (two === 'plugins install') {
  if (env.STUB_FAIL_PLUGIN) fail('plugin install failed');
  if (env.STUB_FAIL_NPM && String(args[2] || '').startsWith('npm:')) fail('npm unreachable');
  const id = String(args[2] || '').split('/').pop();
  if (id) fs.appendFileSync(path.join(path.dirname(cfg), 'plugins.txt'), id + '\n');
} else if (args[0] === 'reset') {
  // Like openclaw reset: clears settings and agents (the CLI stays installed).
  if (env.STUB_FAIL_RESET) fail('reset failed');
  fs.writeFileSync(agentsFile, '');
  fs.rmSync(cfg, { force: true });
} else if (two === 'channels login') {
  console.log('[QR code would be shown here]');
} else if (two === 'agents add') {
  if (env.STUB_SLOW_ADD) await sleep(Number(env.STUB_SLOW_ADD) * 1000);
  fs.mkdirSync(path.dirname(cfg), { recursive: true });
  if (env.STUB_FAIL_ADD) { fs.appendFileSync(cfg, 'partial\n'); fail('add failed'); }
  fs.appendFileSync(agentsFile, args[2] + '\n');
  fs.appendFileSync(cfg, `agent:${args[2]}\n`);
} else if (args[0] === 'onboard') {
  fs.mkdirSync(path.dirname(cfg), { recursive: true });
  if (!fs.existsSync(cfg)) fs.writeFileSync(cfg, '{"onboarded":true}\n');
  // Like OpenClaw 2026.11: first-time onboarding already creates the agent named by --agent-name.
  if (env.STUB_ONBOARD_CREATES && after('--agent-name')) fs.appendFileSync(agentsFile, after('--agent-name') + '\n');
} else if (args[0] === 'models' || two === 'config set') {
  let n = 0;
  try { n = fs.readdirSync(env.CLAW_BACKUP_ROOT || '').length; } catch { n = 0; }
  log(`BACKUPS_AT_CALL=${n}`);
}
process.exit(0);
