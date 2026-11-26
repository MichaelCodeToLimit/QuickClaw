import { describe, it, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import net from 'node:net';
import { spawn } from 'node:child_process';
import path from 'node:path';
import { setupEnv, restoreEnv, stubLog, runCli, mkAgent, confOf, NODE_ROOT } from './helpers.mjs';

let ctx;
const TG_TOKEN = '123456789:ABCdefGHIjklMNOpqrSTUvwxYZ_0123456';
// A separate process that listens on the Gateway port and has "openclaw gateway run" in its command line,
// so QuickClaw's stop step can recognise and stop it exactly like the real Gateway.
const fakeGateway = async (port) => {
  const code = "require('net').createServer().listen(" + port + ",'127.0.0.1');setTimeout(()=>process.exit(),90000)";
  const child = spawn(process.execPath, ['-e', code, 'openclaw', 'gateway', 'run'], { stdio: 'ignore' });
  for (let i = 0; i < 50; i++) {
    const ok = await new Promise((r) => { const c = net.connect(port, '127.0.0.1', () => { c.destroy(); r(true); }); c.on('error', () => r(false)); });
    if (ok) return child;
    await new Promise((r) => setTimeout(r, 100));
  }
  return child;
};
beforeEach(() => { ctx = setupEnv(); });
afterEach(() => restoreEnv(ctx.tmp));
const setup = (answers, mode = 'simple') => runCli(['setup', '--mode', mode], answers);
const cust = (answers) => runCli(['customize'], answers);
const cfgFile = () => path.join(ctx.home, '.openclaw', 'openclaw.json');

describe('Simple', () => {
  it('happy path saves the agent with the first working model', async () => {
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 0, r.out);
    const log = stubLog();
    assert.match(log, /agents add helper/);
    assert.match(log, /--model claude-cli\/claude-sonnet-5-5/);
    assert.equal((log.match(/agents add/g) || []).length, 1);
    assert.equal(confOf('helper', 'MODEL'), 'claude-cli/claude-sonnet-5-5');
  });
  it('when no model works nothing is saved and the reason is shown', async () => {
    process.env.STUB_WORKING = '';
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 1);
    assert.doesNotMatch(stubLog(), /agents add/);
    assert.match(r.out, /requires usage credits/);
    assert.doesNotMatch(stubLog(), /agent exec/);
  });
  it('models that fail the fast screen are never sent through OpenClaw', async () => {
    process.env.STUB_WORKING = 'claude-sonnet-5-5';
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 0);
    const log = stubLog();
    assert.equal((log.match(/^claude -p /gm) || []).length, 4);
    assert.equal((log.match(/^openclaw agent exec /gm) || []).length, 1);
    assert.match(log, /agent exec .*--model claude-cli\/claude-sonnet-5-5/);
  });
  it('declining the summary saves nothing', async () => {
    const r = await setup('helper\n1\nn\n');
    assert.equal(r.code, 1);
    assert.doesNotMatch(stubLog(), /agents add/);
  });
  it('an existing agent name asks for another name', async () => {
    fs.writeFileSync(path.join(ctx.home, '.openclaw', 'agents.txt'), 'helper\n');
    const r = await setup('helper\nhelper2\n1\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.match(stubLog(), /agents add helper2/);
    assert.doesNotMatch(stubLog(), /agents add helper /);
  });
  it('three taken names in a row save nothing', async () => {
    fs.writeFileSync(path.join(ctx.home, '.openclaw', 'agents.txt'), 'helper\n');
    const r = await setup('helper\nhelper\nhelper\n');
    assert.equal(r.code, 1);
    assert.doesNotMatch(stubLog(), /agents add/);
  });
  it('a failed save restores the original config byte for byte', async () => {
    fs.writeFileSync(cfgFile(), 'original\n');
    process.env.STUB_FAIL_ADD = '1';
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 1);
    assert.equal(fs.readFileSync(cfgFile(), 'utf8'), 'original\n');
  });
  it('SIGTERM during the save restores the original config byte for byte', { skip: process.platform === 'win32' }, async () => {
    fs.writeFileSync(cfgFile(), 'original\n');
    process.env.STUB_SLOW_ADD = '3';
    const { spawn } = await import('node:child_process');
    const child = spawn(process.execPath, [path.join(NODE_ROOT, 'bin', 'quickclaw.mjs'), 'setup', '--mode', 'simple'], { env: process.env, stdio: ['pipe', 'ignore', 'ignore'] });
    child.stdin.end('helper\n1\ny\n');
    for (let i = 0; i < 100 && !/agents add/.test(stubLog()); i++) await new Promise((r) => setTimeout(r, 100));
    child.kill('SIGTERM');
    await new Promise((r) => child.on('close', r));
    await new Promise((r) => setTimeout(r, 3500));
    assert.equal(fs.readFileSync(cfgFile(), 'utf8'), 'original\n');
  });
  it('running without a terminal exits 2', async () => {
    const r = await runCli(['setup', '--mode', 'simple'], '', { noTestMode: true });
    assert.equal(r.code, 2);
  });
});

describe('Advanced', () => {
  it('all defaults give the same agent as Simple mode', async () => {
    const r = await setup('helper\n1\n1\n1\n\n\n\ny\n', 'advanced');
    assert.equal(r.code, 0, r.out);
    const log = stubLog();
    assert.match(log, /agents add helper/);
    assert.match(log, /--model claude-cli\/claude-sonnet-5-5/);
    assert.doesNotMatch(log, /fallbacks add/);
    assert.doesNotMatch(log, /gateway install/);
  });
  it('a failing model is never offered as a fallback', async () => {
    const r = await setup('helper\n1\n2\n1\n\n\n\ny\n', 'advanced');
    assert.equal(r.code, 0, r.out);
    const log = stubLog();
    assert.equal((log.match(/fallbacks add/g) || []).length, 1);
    assert.match(log, /fallbacks add claude-cli\/claude-haiku-5-5/);
  });
  it('fallbacks are saved in the order chosen', async () => {
    process.env.STUB_WORKING = 'claude-opus-5-5 claude-sonnet-5-5 claude-haiku-5-5';
    const r = await setup('helper\n2\n3\n2\n1\n\n\n\ny\n', 'advanced');
    assert.equal(r.code, 0, r.out);
    const fb = stubLog().split('\n').filter((l) => /fallbacks add/.test(l));
    assert.match(fb[0], /claude-haiku-5-5/);
    assert.match(fb[1], /claude-opus-5-5/);
  });
  it('choosing autostart installs the gateway service', async () => {
    const r = await setup('helper\n1\n1\n1\n\n\ny\ny\n', 'advanced');
    assert.equal(r.code, 0, r.out);
    assert.match(stubLog(), /gateway install/);
  });
  it('personality text is written to SOUL.md in a workspace folder with a space', async () => {
    const ws = path.join(ctx.tmp, 'my ws');
    const r = await setup(`helper\n1\n1\n1\n${ws}\nBe brief and kind\nn\ny\n`, 'advanced');
    assert.equal(r.code, 0, r.out);
    assert.match(fs.readFileSync(path.join(ws, 'SOUL.md'), 'utf8'), /Be brief and kind/);
  });
  it('choosing a chat app binds it and adds the channel', async () => {
    const r = await setup(`helper\n1\n1\n2\n1\n${TG_TOKEN}\n\n\n\ny\n`, 'advanced');
    assert.equal(r.code, 0, r.out);
    assert.match(stubLog(), /--bind telegram/);
    assert.match(stubLog(), /channels add --channel telegram --agent helper --token /);
  });
  it('every question has a Tip line', async () => {
    const r = await setup('helper\n1\n1\n1\n\n\n\ny\n', 'advanced');
    assert.ok((r.out.match(/Tip: /g) || []).length >= 7);
  });
  it('a workspace path with characters that break Windows command lines is refused before saving', { skip: process.platform !== 'win32' }, async () => {
    const r = await setup('helper\n1\n1\n1\nC:\\a&b\n\nn\ny\n', 'advanced');
    assert.equal(r.code, 1);
    assert.doesNotMatch(stubLog(), /agents add/);
  });
  it('a failed save restores the original config', async () => {
    fs.writeFileSync(cfgFile(), 'original\n');
    process.env.STUB_FAIL_ADD = '1';
    const r = await setup('helper\n1\n1\n1\n\n\n\ny\n', 'advanced');
    assert.equal(r.code, 1);
    assert.equal(fs.readFileSync(cfgFile(), 'utf8'), 'original\n');
  });
});

describe('Customise', () => {
  it('both agents are listed', async () => {
    mkAgent('a', 'claude-cli/claude-haiku-5-5'); mkAgent('b', 'claude-cli/claude-haiku-5-5');
    const r = await cust('1\n6\n');
    assert.equal(r.code, 0, r.out);
    assert.match(r.out, /1\) a/); assert.match(r.out, /2\) b/);
  });
  it('changing the main model backs up first and leaves other keys untouched', async () => {
    mkAgent('a', 'claude-cli/claude-haiku-5-5'); mkAgent('b', 'claude-cli/claude-haiku-5-5');
    const r = await cust('1\n2\n1\n6\n');
    assert.equal(r.code, 0, r.out);
    assert.equal(confOf('a', 'MODEL'), 'claude-cli/claude-sonnet-5-5');
    assert.equal(confOf('a', 'NAME'), 'a');
    assert.equal(confOf('a', 'CHANNEL'), 'terminal');
    assert.equal(confOf('b', 'MODEL'), 'claude-cli/claude-haiku-5-5');
    assert.match(stubLog(), /config set agents.entries.a.model claude-cli\/claude-sonnet-5-5/);
    assert.match(stubLog(), /BACKUPS_AT_CALL=1/);
  });
  it('re-testing reports a main model that now fails and will not keep it', async () => {
    mkAgent('a', 'claude-cli/claude-opus-5-5');
    const r = await cust('1\n1\n6\n');
    assert.match(r.out, /no longer works/);
    assert.equal(confOf('a', 'MODEL'), 'claude-cli/claude-sonnet-5-5');
  });
  it('re-testing with no working model changes nothing', async () => {
    mkAgent('a', 'claude-cli/claude-opus-5-5');
    process.env.STUB_WORKING = '';
    await cust('1\n6\n');
    assert.equal(confOf('a', 'MODEL'), 'claude-cli/claude-opus-5-5');
    assert.doesNotMatch(stubLog(), /config set agents/);
  });
  it('editing the personality appends to SOUL.md in the saved workspace', async () => {
    mkAgent('a', 'claude-cli/claude-sonnet-5-5');
    const ws = path.join(ctx.tmp, 'w s');
    fs.appendFileSync(path.join(process.env.CLAW_HOME, 'agents', 'a.conf'), `WORKSPACE=${ws}\n`);
    const r = await cust('3\nSpeak like a pirate\n6\n');
    assert.equal(r.code, 0, r.out);
    assert.match(fs.readFileSync(path.join(ws, 'SOUL.md'), 'utf8'), /Speak like a pirate/);
    assert.equal(confOf('a', 'PERSONALITY'), 'Speak like a pirate');
  });
  it('with no saved agents it says so and exits 1', async () => {
    const r = await cust('1\n');
    assert.equal(r.code, 1);
    assert.match(r.out, /No agents made by QuickClaw/);
  });
});
describe('Gateway and chat window', () => {
  const freePort = () => new Promise((res) => { const s = net.createServer(); s.listen(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => res(p)); }); });
  const chat = async (answers, { up = false } = {}) => {
    const port = await freePort();
    process.env.CLAW_GATEWAY_PORT = String(port);
    process.env.CLAW_AUTO_CHAT = '1'; process.env.CLAW_GATEWAY_WAIT = '4';
    process.env.CLAW_OPEN_LOG = path.join(ctx.tmp, 'open.log');
    let gw = null;
    if (up) gw = await fakeGateway(port);
    try { return await setup(answers); } finally { if (gw) gw.kill(); }
  };
  const opened = () => (fs.existsSync(path.join(ctx.tmp, 'open.log')) ? fs.readFileSync(path.join(ctx.tmp, 'open.log'), 'utf8') : '');

  it('starts the Gateway when it is down, then opens the chat window in the agent folder', async () => {
    const r = await chat('helper\n1\ny\ny\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.match(r.out, /Gateway is not running/);
    assert.match(stubLog(), /gateway start/);
    assert.match(r.out, /Gateway is running/);
    const o = opened();
    assert.match(o, /openclaw/);
    assert.match(o, /workspace-helper/);
    assert.match(r.out, /Opened\. Type your message/);
  });
  it('a running Gateway is stopped before the agent is created and started again afterwards', async () => {
    const r = await chat('helper\n1\ny\ny\ny\n', { up: true });
    assert.equal(r.code, 0, r.out);
    assert.match(r.out, /Gateway is running\. OpenClaw can only change agents while it is stopped/);
    const log = stubLog();
    assert.match(log, /gateway stop/);
    assert.ok(log.indexOf('gateway stop') < log.indexOf('agents add'), 'stopped before creating');
    assert.ok(log.indexOf('agents add') < log.indexOf('gateway start'), 'started again after creating');
    assert.match(r.out, /Gateway is running again/);
    assert.match(opened(), /workspace-helper/);
  });
  it('refusing to stop the running Gateway changes nothing', async () => {
    const r = await chat('helper\n1\ny\nn\n', { up: true });
    assert.equal(r.code, 1, r.out);
    assert.doesNotMatch(stubLog(), /agents add|onboard/);
    assert.match(r.out, /Nothing was changed/);
  });
  it('declining to start the Gateway starts nothing and shows the manual steps', async () => {
    const r = await chat('helper\n1\ny\nn\n');
    assert.equal(r.code, 0);
    assert.doesNotMatch(stubLog(), /gateway start/);
    assert.equal(opened(), '');
    assert.match(r.out, /openclaw gateway run/);
  });
  it('a Gateway that does not come up is reported and no window is opened', async () => {
    process.env.STUB_GATEWAY_FAIL = '1';
    const r = await chat('helper\n1\ny\ny\n');
    assert.equal(r.code, 0);
    assert.match(r.out, /did not start/);
    assert.equal(opened(), '');
  });
  it('in plain mode it never starts the Gateway or opens a window', async () => {
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 0);
    assert.doesNotMatch(stubLog(), /gateway start/);
    assert.match(r.out, /openclaw gateway run/);
  });
});

describe('low free memory', () => {
  it('models refused only for low memory are retried one at a time and then saved', async () => {
    process.env.STUB_LOWMEM_FIRST = '4'; process.env.CLAW_MEM_RETRY_WAIT = '0';
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.match(stubLog(), /agents add helper/);
    assert.equal(confOf('helper', 'MODEL'), 'claude-cli/claude-sonnet-5-5');
  });
  it('still fails clearly when memory stays too low', async () => {
    process.env.STUB_LOWMEM_FIRST = '99'; process.env.CLAW_MEM_RETRY_WAIT = '0';
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 1);
    assert.match(r.out, /Host memory is too low/);
    assert.doesNotMatch(stubLog(), /agents add/);
  });
});

describe('fresh OpenClaw install (onboarding creates the agent)', () => {
  it('sets the model on the agent onboarding made instead of adding it again', async () => {
    process.env.STUB_ONBOARD_CREATES = '1';
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 0, r.out);
    const log = stubLog();
    assert.match(log, /onboard .*--agent-name helper/);
    assert.doesNotMatch(log, /agents add/);
    assert.match(log, /config set agents.entries.helper.model claude-cli\/claude-sonnet-5-5/);
    assert.equal(confOf('helper', 'MODEL'), 'claude-cli/claude-sonnet-5-5');
  });
});

describe('Gateway fallback when the service will not start', () => {
  it('runs the Gateway itself when `gateway start` does nothing (stale service)', async () => {
    const s = net.createServer(); await new Promise((r) => s.listen(0, '127.0.0.1', r));
    const port = s.address().port; await new Promise((r) => s.close(r));
    process.env.CLAW_GATEWAY_PORT = String(port); process.env.CLAW_GATEWAY_WAIT = '6'; process.env.STUB_GATEWAY_START_FAIL = '1';
    process.env.CLAW_AUTO_CHAT = '1'; process.env.CLAW_OPEN_LOG = path.join(ctx.tmp, 'open.log');
    const r = await setup('helper\n1\ny\ny\ny\n');
    assert.equal(r.code, 0, r.out);
    const log = stubLog();
    assert.match(log, /gateway start/);
    assert.match(log, /gateway run/);
    assert.match(r.out, /Gateway is running/);
    assert.match(fs.readFileSync(path.join(ctx.tmp, 'open.log'), 'utf8'), /workspace-helper/);
  });

  // Gateway already running, so only the automation clean-up differs between these tests.
  const withGatewayUp = async (answers) => {
    const s0 = net.createServer(); await new Promise((r) => s0.listen(0, '127.0.0.1', r));
    const port = s0.address().port; await new Promise((r) => s0.close(r));
    process.env.CLAW_GATEWAY_PORT = String(port); process.env.CLAW_AUTO_CHAT = '1'; process.env.CLAW_GATEWAY_WAIT = '6';
    process.env.CLAW_OPEN_LOG = path.join(ctx.tmp, 'open.log');
    const gw = await fakeGateway(port);
    try { return await setup(answers); } finally { gw.kill(); }
  };
  it('removes the 30-minute Proactive check of the new agent, and only that one', async () => {
    process.env.STUB_PROACTIVE = 'helper';
    const r = await withGatewayUp('helper\n1\ny\ny\ny\n');
    assert.equal(r.code, 0, r.out);
    const log = stubLog();
    assert.match(log, /automations rm 5a92fd46-bdf7-4d3b-9746-63fe77692c23/);
    assert.doesNotMatch(log, /automations rm ff280562/);
    assert.match(r.out, /Turned off the automatic 30-minute check/);
  });
  it('leaves automations alone when the agent has no Proactive check', async () => {
    const r = await withGatewayUp('helper\n1\ny\ny\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.doesNotMatch(stubLog(), /automations rm/);
  });
});

describe('plain-words help when something blocks the setup', () => {
  it('not signed in and declining: shows the exact manual steps', async () => {
    process.env.STUB_LOGIN = 'none';
    const r = await setup('n\n');
    assert.equal(r.code, 1);
    assert.match(r.out, /not signed in to a Claude account/);
    assert.match(r.out, /1\. Say Yes below/);
    assert.match(r.out, /Claude account with subscription/);
    assert.match(r.out, /1\. In this terminal run: claude auth login/);
    assert.match(r.out, /paid Claude plan \(Pro or Max\)/);
    assert.doesNotMatch(stubLog(), /agents add/);
  });
  it('sign-in that does not finish explains the common reasons', async () => {
    process.env.STUB_LOGIN = 'none';
    const r = await setup('y\n');
    assert.equal(r.code, 1);
    assert.match(r.out, /sign-in did not finish/);
    assert.match(r.out, /closed before you clicked Authorize/);
  });
  it('an API key login explains the bill and how to switch', async () => {
    process.env.STUB_LOGIN = 'api';
    const r = await setup('n\n');
    assert.equal(r.code, 1);
    assert.match(r.out, /signed in with an API key/);
    assert.match(r.out, /Remove-Item Env:ANTHROPIC_API_KEY/);
    assert.match(r.out, /claude auth logout/);
  });
  it('when no model answers it lists the likely causes, including no subscription', async () => {
    process.env.STUB_WORKING = '';
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 1);
    assert.match(r.out, /What this usually means/);
    assert.match(r.out, /plan does not include Claude Code/);
    assert.match(r.out, /claude\.ai\/settings\/billing/);
  });
});

describe('chat app steps and the WhatsApp QR code', () => {
  const capture = (fn) => { const w = process.stdout.write.bind(process.stdout); let s = ''; process.stdout.write = (c) => { s += c; return true; }; try { fn(); } finally { process.stdout.write = w; } return s; };
  it('every supported app has step-by-step help with the key facts', async () => {
    const { guideChannel } = await import('../src/guide.mjs');
    const want = { telegram: ['@BotFather', '/newbot', 'token'], discord: ['discord.com/developers', 'Message Content Intent', 'Authorize'],
      slack: ['api.slack.com/apps', 'xapp-', 'xoxb-', 'Socket Mode'], whatsapp: ['QR code', 'Linked devices', 'Link a device'], signal: ['signal-cli', 'Linked devices'] };
    for (const [app, words] of Object.entries(want)) {
      const t = capture(() => guideChannel(app));
      for (const w of words) assert.ok(t.includes(w), `${app} help should mention ${w}`);
      assert.match(t, /1\. /);
    }
  });
  it('picking Telegram in Simple shows the BotFather steps before anything is created', async () => {
    const r = await setup(`helper\n2\n1\n${TG_TOKEN}\ny\n`);
    assert.equal(r.code, 0, r.out);
    assert.match(r.out, /@BotFather/);
    assert.ok(r.out.indexOf('@BotFather') < r.out.indexOf('Ready to create your agent'));
    assert.match(r.out, /Paste your Telegram bot token/);
    assert.match(stubLog(), new RegExp(`channels add --channel telegram --agent helper --token ${TG_TOKEN}`));
    assert.doesNotMatch(stubLog(), /plugins install/, 'Telegram is bundled');
  });
  it('a token that does not look right is asked for again, and three bad tries save nothing', async () => {
    const r = await setup('helper\n2\n1\nnope\nnope\nnope\n');
    assert.equal(r.code, 1, r.out);
    assert.match(r.out, /That does not look right/);
    assert.match(r.out, /nothing was saved/);
    assert.doesNotMatch(stubLog(), /agents add|onboard/);
  });
  it('Discord and Slack: tokens go to OpenClaw as options, after installing the add-on', async () => {
    const d = await setup(`helper\n2\n2\n${'D'.repeat(60)}\ny\n`);
    assert.equal(d.code, 0, d.out);
    let log = stubLog();
    assert.match(log, /plugins install npm:@openclaw\/discord/);
    assert.match(log, new RegExp(`channels add --channel discord --agent helper --token ${'D'.repeat(60)}`));
    fs.writeFileSync(process.env.STUB_LOG, '');
    fs.writeFileSync(path.join(ctx.home, '.openclaw', 'agents.txt'), '');
    const s = await setup('helper\n2\n3\nxoxb-111-abc\nxapp-222-def\ny\n');
    assert.equal(s.code, 0, s.out);
    log = stubLog();
    assert.match(log, /plugins install npm:@openclaw\/slack/);
    assert.match(log, /channels add --channel slack --agent helper --bot-token xoxb-111-abc --app-token xapp-222-def/);
  });
  it('Signal asks for the phone number', async () => {
    const r = await setup('helper\n2\n5\n+15551234567\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.match(stubLog(), /channels add --channel signal --agent helper --signal-number \+15551234567/);
  });
  it('a failed add-on install saves nothing and restores settings', async () => {
    process.env.STUB_FAIL_PLUGIN = '1';
    const r = await setup('helper\n2\n4\ny\n');
    assert.equal(r.code, 1, r.out);
    assert.match(r.out, /Setup failed/);
  });
  it('WhatsApp: starts the Gateway, then shows the QR code step and links the agent', async () => {
    process.env.CLAW_AUTO_CHAT = '1'; process.env.CLAW_GATEWAY_WAIT = '6';
    process.env.CLAW_OPEN_LOG = path.join(ctx.tmp, 'open.log');
    const r = await setup('helper\n2\n4\ny\ny\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.match(r.out, /Linked devices/);
    assert.match(r.out, /QR code appears below/);
    assert.match(r.out, /QR code would be shown here/);
    assert.match(stubLog(), /channels login --channel whatsapp --agent helper/);
    assert.match(stubLog(), /plugins install npm:@openclaw\/whatsapp/);
    assert.doesNotMatch(stubLog(), /channels add --channel whatsapp\n/, 'never the guided OpenClaw screen');
  });
});

describe('uninstall', () => {
  const agentsTxt = () => path.join(ctx.home, '.openclaw', 'agents.txt');
  const have = () => fs.readFileSync(agentsTxt(), 'utf8').split('\n').filter(Boolean);
  const confExists = (n) => fs.existsSync(path.join(process.env.CLAW_HOME, 'agents', `${n}.conf`));
  beforeEach(() => {
    fs.writeFileSync(agentsTxt(), 'alpha\nbeta\nother\n');
    mkAgent('alpha', 'claude-cli/claude-sonnet-5-5'); mkAgent('beta', 'claude-cli/claude-sonnet-5-5');
  });
  it('lists the agents and marks the ones QuickClaw made', async () => {
    const r = await runCli(['uninstall'], '4\n');
    assert.equal(r.code, 0, r.out);
    assert.match(r.out, /- alpha {2}\(made by QuickClaw\)/);
    assert.match(r.out, /- other\n/);
    assert.deepEqual(have(), ['alpha', 'beta', 'other']);
  });
  it('removes one chosen agent and its QuickClaw settings, after a backup', async () => {
    const r = await runCli(['uninstall'], '1\n2\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.deepEqual(have(), ['alpha', 'other']);
    assert.match(stubLog(), /agents delete beta --force/);
    assert.equal(confExists('beta'), false);
    assert.equal(confExists('alpha'), true);
    assert.match(r.out, /Settings backed up to/);
    assert.match(r.out, /Removed: beta/);
  });
  it('removes all agents made by QuickClaw and leaves other agents alone', async () => {
    const r = await runCli(['uninstall'], '2\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.deepEqual(have(), ['other']);
    assert.equal(confExists('alpha'), false);
    assert.equal(confExists('beta'), false);
  });
  it('answering No removes nothing', async () => {
    const r = await runCli(['uninstall'], '2\nn\n');
    assert.equal(r.code, 1);
    assert.deepEqual(have(), ['alpha', 'beta', 'other']);
    assert.doesNotMatch(stubLog(), /agents delete/);
  });
  it('removing every OpenClaw agent needs the exact words DELETE ALL', async () => {
    let r = await runCli(['uninstall'], '3\nyes\n');
    assert.equal(r.code, 1);
    assert.match(r.out, /Not confirmed/);
    assert.deepEqual(have(), ['alpha', 'beta', 'other']);
    r = await runCli(['uninstall'], '3\nDELETE ALL\n');
    assert.equal(r.code, 0, r.out);
    assert.deepEqual(have(), []);
  });
  it('reports an agent that could not be removed and keeps its settings', async () => {
    process.env.STUB_FAIL_DELETE = '1';
    const r = await runCli(['uninstall'], '1\n1\ny\n');
    assert.equal(r.code, 1);
    assert.match(r.out, /Could not remove: alpha/);
    assert.equal(confExists('alpha'), true);
  });
  it('stops a running Gateway first and starts it again afterwards', async () => {
    const s0 = net.createServer(); await new Promise((r) => s0.listen(0, '127.0.0.1', r));
    const port = s0.address().port; await new Promise((r) => s0.close(r));
    process.env.CLAW_GATEWAY_PORT = String(port); process.env.CLAW_GATEWAY_WAIT = '6';
    const gw = await fakeGateway(port);
    try {
      const r = await runCli(['uninstall'], '1\n1\ny\ny\n');
      assert.equal(r.code, 0, r.out);
      const log = stubLog();
      assert.ok(log.indexOf('gateway stop') < log.indexOf('agents delete'));
      assert.ok(log.indexOf('agents delete') < log.indexOf('gateway start'));
    } finally { gw.kill(); }
  });
});

describe('uninstall leftovers', () => {
  it('clears the empty folder OpenClaw leaves behind under agents/NAME', async () => {
    fs.writeFileSync(path.join(ctx.home, '.openclaw', 'agents.txt'), 'solo\n');
    const left = path.join(ctx.home, '.openclaw', 'agents', 'solo');
    fs.mkdirSync(left, { recursive: true });
    const r = await runCli(['uninstall'], '1\n1\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.equal(fs.existsSync(left), false);
  });
});

describe('add-on download sources', () => {
  it('uses npm first and does not touch ClawHub when npm works', async () => {
    const r = await setup('helper\n2\n4\ny\n');
    assert.equal(r.code, 0, r.out);
    const log = stubLog();
    assert.match(log, /plugins install npm:@openclaw\/whatsapp/);
    assert.doesNotMatch(log, /clawhub:/);
    assert.match(r.out, /from npm/);
  });
  it('falls back to ClawHub by itself when npm does not work', async () => {
    process.env.STUB_FAIL_NPM = '1';
    const r = await setup('helper\n2\n4\ny\n');
    assert.equal(r.code, 0, r.out);
    const log = stubLog();
    assert.match(log, /plugins install npm:@openclaw\/whatsapp/);
    assert.match(log, /plugins install clawhub:@openclaw\/whatsapp/);
    assert.match(r.out, /Could not get it from npm/);
    assert.match(r.out, /from ClawHub/);
  });
  it('when neither source works it says so plainly and saves nothing', async () => {
    process.env.STUB_FAIL_PLUGIN = '1';
    const r = await setup('helper\n2\n4\ny\n');
    assert.equal(r.code, 1, r.out);
    assert.match(r.out, /could not be installed from npm or ClawHub/);
  });
});

describe('uninstall: removing the last or every agent resets OpenClaw', () => {
  const agentsTxt = () => path.join(ctx.home, '.openclaw', 'agents.txt');
  it('a single remaining agent is explained up front and removed by a reset, not a failing delete', async () => {
    fs.writeFileSync(agentsTxt(), 'only\n'); mkAgent('only', 'claude-cli/claude-sonnet-5-5');
    const r = await runCli(['uninstall'], '1\n1\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.match(r.out, /never deletes its last remaining agent/);
    assert.match(r.out, /Reset OpenClaw now\?/);
    const log = stubLog();
    assert.match(log, /reset --non-interactive --scope config\+creds\+sessions --yes/);
    assert.doesNotMatch(log, /agents delete/);
    assert.equal(fs.readFileSync(agentsTxt(), 'utf8').trim(), '');
    assert.equal(fs.existsSync(path.join(process.env.CLAW_HOME, 'agents', 'only.conf')), false);
    assert.match(r.out, /OpenClaw was reset/);
  });
  it('answering No to the reset changes nothing', async () => {
    fs.writeFileSync(agentsTxt(), 'only\n');
    const r = await runCli(['uninstall'], '1\n1\nn\n');
    assert.equal(r.code, 1);
    assert.doesNotMatch(stubLog(), /reset|agents delete/);
    assert.equal(fs.readFileSync(agentsTxt(), 'utf8').trim(), 'only');
  });
  it('a failed reset says so and keeps the agent', async () => {
    fs.writeFileSync(agentsTxt(), 'only\n');
    process.env.STUB_FAIL_RESET = '1';
    const r = await runCli(['uninstall'], '1\n1\ny\n');
    assert.equal(r.code, 1);
    assert.match(r.out, /could not be reset, so nothing was removed/);
    assert.equal(fs.readFileSync(agentsTxt(), 'utf8').trim(), 'only');
  });
  it('with a running Gateway: stops it first and leaves it stopped after the reset', async () => {
    fs.writeFileSync(agentsTxt(), 'only\n');
    const s0 = net.createServer(); await new Promise((r) => s0.listen(0, '127.0.0.1', r));
    const port = s0.address().port; await new Promise((r) => s0.close(r));
    process.env.CLAW_GATEWAY_PORT = String(port); process.env.CLAW_GATEWAY_WAIT = '6';
    const gw = await fakeGateway(port);
    try {
      const r = await runCli(['uninstall'], '1\n1\ny\ny\n');
      assert.equal(r.code, 0, r.out);
      const log = stubLog();
      assert.ok(log.indexOf('gateway stop') < log.indexOf('reset --non-interactive'));
      assert.doesNotMatch(log, /gateway start/);
      assert.match(r.out, /Gateway is left stopped/);
    } finally { gw.kill(); }
  });
});

describe('a chat account that another agent already uses', () => {
  beforeEach(() => { process.env.STUB_BINDINGS = 'other:whatsapp'; });
  it('says which agent has it and offers its own separate account', async () => {
    process.env.CLAW_AUTO_CHAT = '1'; process.env.CLAW_GATEWAY_WAIT = '6'; process.env.CLAW_OPEN_LOG = path.join(ctx.tmp, 'open.log');
    const r = await setup('helper\n2\n4\n1\ny\ny\ny\n');
    assert.equal(r.code, 0, r.out);
    assert.match(r.out, /Your Whatsapp is already connected to the agent "other"/);
    assert.match(r.out, /second phone number/);
    const log = stubLog();
    assert.match(log, /--bind whatsapp:helper/);
    assert.match(log, /channels login --channel whatsapp --agent helper --account helper/);
  });
  it('terminal only: creates the agent without the chat app', async () => {
    const r = await setup('helper\n2\n4\n2\ny\n');
    assert.equal(r.code, 0, r.out);
    const log = stubLog();
    assert.match(log, /agents add helper/);
    assert.doesNotMatch(log, /--bind|plugins install|channels (add|login)/);
  });
  it('cancel saves nothing', async () => {
    const r = await setup('helper\n2\n4\n3\n');
    assert.equal(r.code, 1, r.out);
    assert.doesNotMatch(stubLog(), /agents add|onboard/);
  });
});

describe('the "none of the models answered" message names the real cause', () => {
  it('a plan limit: says nothing is wrong, shows the reset time, hides the misleading plan advice', async () => {
    process.env.STUB_WORKING = '';
    process.env.STUB_CLAUDE_ERROR = "You've hit your 5-hour limit · resets 4pm (Asia/Jerusalem)";
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 1, r.out);
    assert.match(r.out, /Nothing is wrong with your setup/);
    assert.match(r.out, /resets 4pm \(Asia\/Jerusalem\)/);
    assert.doesNotMatch(r.out, /plan does not include Claude Code/);
  });
  it('low memory is named on its own', async () => {
    process.env.STUB_WORKING = ''; process.env.STUB_LOWMEM_FIRST = '99'; process.env.CLAW_MEM_RETRY_WAIT = '0';
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 1, r.out);
    assert.match(r.out, /The computer is low on memory/);
    assert.doesNotMatch(r.out, /plan does not include Claude Code/);
  });
  it('signed-out is named on its own', async () => {
    process.env.STUB_WORKING = ''; process.env.STUB_CLAUDE_ERROR = 'Invalid API key · Please run /login';
    const r = await setup('helper\n1\ny\n');
    assert.equal(r.code, 1, r.out);
    assert.match(r.out, /not signed in, or the sign-in expired/);
  });
  it('when only the normal "requires usage credits" shows, the general list is kept', async () => {
    process.env.STUB_WORKING = '';
    const r = await setup('helper\n1\ny\n');
    assert.match(r.out, /plan does not include Claude Code/);
  });
});
