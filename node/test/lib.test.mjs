import { describe, it, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { setupEnv, restoreEnv, stubLog, NODE_ROOT } from './helpers.mjs';
import { getText, useLines } from '../src/ui.mjs';
import { setConf, getConf } from '../src/conf.mjs';
import * as oc from '../src/oc.mjs';
import { testAll, firstOk } from '../src/models.mjs';
import { preflight } from '../src/preflight.mjs';

let ctx;
beforeEach(() => { ctx = setupEnv(); });
afterEach(() => { useLines(null); restoreEnv(ctx.tmp); });

describe('text and conf', () => {
  it('getText returns the English text when there is no lang file', () => {
    process.env.CLAW_LANG = 'xx';
    assert.equal(getText('Hello there'), 'Hello there');
  });
  it('getText returns the translation from lang/xx.txt', () => {
    const root = path.join(ctx.tmp, 'root');
    fs.mkdirSync(path.join(root, 'lang'), { recursive: true });
    fs.writeFileSync(path.join(root, 'lang', 'xx.txt'), 'Hello there\tHola ahi\n');
    process.env.CLAW_LANG = 'xx'; process.env.CLAW_ROOT = root;
    assert.equal(getText('Hello there'), 'Hola ahi');
  });
  it('setConf and getConf round-trip in a path with a space, leaving one file', () => {
    const f = path.join(ctx.tmp, 'a b', 'claw-setup.conf');
    setConf(f, 'NAME', 'my agent'); setConf(f, 'MODEL', 'm1'); setConf(f, 'NAME', 'second');
    assert.equal(getConf(f, 'NAME'), 'second');
    assert.equal(getConf(f, 'MODEL'), 'm1');
    assert.equal(fs.readdirSync(path.dirname(f)).length, 1);
  });
});

describe('openclaw library', () => {
  it('claudeLoginKind reports subscription, api and none', async () => {
    process.env.STUB_LOGIN = 'subscription'; assert.equal(await oc.claudeLoginKind(), 'subscription');
    process.env.STUB_LOGIN = 'api'; assert.equal(await oc.claudeLoginKind(), 'api');
    process.env.STUB_LOGIN = 'none'; assert.equal(await oc.claudeLoginKind(), 'none');
  });
  it('an ANTHROPIC_API_KEY in the environment is reported as an api login', async () => {
    process.env.STUB_LOGIN = 'subscription'; process.env.ANTHROPIC_API_KEY = 'sk-test';
    assert.equal(await oc.claudeLoginKind(), 'api');
  });
  it('testModel succeeds for a working model', async () => {
    assert.equal((await oc.testModel('claude-cli/claude-sonnet-5-5', 5)).ok, true);
  });
  it('testModel fails with a reason for an unavailable model', async () => {
    const r = await oc.testModel('claude-cli/claude-opus-5-5', 5);
    assert.equal(r.ok, false);
    assert.match(r.reason, /not available/);
    assert.doesNotMatch(r.reason, /^\s*[{[]/);
  });
  it('testModel uses the isolated Claude CLI route and never touches an existing agent', async () => {
    await oc.testModel('claude-cli/claude-sonnet-5-5', 5);
    assert.match(stubLog(), /agent exec .* --model claude-cli\/claude-sonnet-5-5 --json --isolated --no-auth-env-only --cwd /);
  });
  it('testModel times out a hung model', async () => {
    process.env.STUB_HANG = 'claude-haiku-5-5';
    const t0 = Date.now();
    const r = await oc.testModel('claude-cli/claude-haiku-5-5', 2);
    assert.equal(r.timedOut, true);
    assert.match(r.reason, /timed out/);
    assert.ok(Date.now() - t0 < 8000);
  });
  it('saveAgent onboards with the Claude CLI route, adds the agent and never pastes a token', async () => {
    assert.equal(await oc.saveAgent({ name: 'helper', model: 'claude-cli/claude-sonnet-5-5', channels: ['terminal'] }), true);
    const log = stubLog();
    assert.match(log, /onboard --non-interactive --accept-risk --auth-choice anthropic-cli/);
    assert.match(log, /agents add helper/);
    assert.match(log, /--model claude-cli\/claude-sonnet-5-5/);
    assert.doesNotMatch(log, /paste-token|paste-api-key/);
  });
  it('backupConfig then restoreConfig restores the file byte for byte', async () => {
    const cfg = path.join(ctx.home, '.openclaw', 'openclaw.json');
    fs.writeFileSync(cfg, Buffer.from([1, 2, 0, 3, 10]));
    const dir = await oc.backupConfig();
    fs.writeFileSync(cfg, 'changed');
    await oc.restoreConfig(dir);
    assert.deepEqual([...fs.readFileSync(cfg)], [1, 2, 0, 3, 10]);
  });
  it('restoring a backup taken when no config existed removes the new config', async () => {
    const dir = await oc.backupConfig();
    const cfg = path.join(ctx.home, '.openclaw', 'openclaw.json');
    fs.writeFileSync(cfg, 'new');
    await oc.restoreConfig(dir);
    assert.equal(fs.existsSync(cfg), false);
  });
  it('agentExists finds a saved agent', async () => {
    await oc.saveAgent({ name: 'helper', model: 'claude-cli/claude-sonnet-5-5', channels: ['terminal'] });
    assert.equal(await oc.agentExists('helper'), true);
    assert.equal(await oc.agentExists('other'), false);
  });
  it('isSafeArg rejects characters that could break out of a Windows command line', () => {
    assert.equal(oc.isSafeArg('C:\\Users\\Jo Smith\\ws'), true);
    for (const bad of ['a&b', 'a|b', 'a"b', '%PATH%', 'a^b', 'a>b']) assert.equal(oc.isSafeArg(bad), false, bad);
  });
});

describe('preflight and models', () => {
  it('preflight passes for a subscription login', async () => {
    process.env.STUB_LOGIN = 'subscription';
    assert.equal(await preflight(), true);
  });
  it('preflight warns about an API-key login and stops on No', async () => {
    process.env.STUB_LOGIN = 'api'; useLines(['n']);
    assert.equal(await preflight(), false);
  });
  it('preflight fails when not logged in and the user declines to log in', async () => {
    process.env.STUB_LOGIN = 'none'; useLines(['n']);
    assert.equal(await preflight(), false);
  });
  it('firstOk returns the first working model', async () => {
    assert.equal((await firstOk()).model, 'claude-cli/claude-sonnet-5-5');
  });
  it('firstOk returns null when no model works', async () => {
    process.env.STUB_WORKING = '';
    assert.equal((await firstOk()).model, null);
  });
  it('testAll marks a hung model as failed with a timed out reason', async () => {
    process.env.STUB_HANG = 'claude-opus-5-5'; process.env.CLAW_TEST_TIMEOUT = '2';
    const rows = await testAll();
    assert.match(rows.find((r) => r.model === 'claude-cli/claude-opus-5-5').reason, /timed out/);
    assert.equal(rows.find((r) => r.model === 'claude-cli/claude-sonnet-5-5').status, 'ok');
  });
});
describe('Gateway and chat launch', () => {
  it('gatewayUp is false when nothing listens and true when something does', async () => {
    const s = net.createServer(); await new Promise((r) => s.listen(0, '127.0.0.1', r));
    const port = s.address().port;
    process.env.CLAW_GATEWAY_PORT = String(port);
    assert.equal(await oc.gatewayUp(), true);
    await new Promise((r) => s.close(r));
    assert.equal(await oc.gatewayUp(), false);
  });
  const win = (has) => oc.chatLaunch({ platform: 'win32', name: 'bot', ws: 'C:\Users\Jo Smith\.openclaw\workspace-bot', has: (n) => has.includes(n) });
  it('Windows uses a new Windows Terminal tab when wt exists', () => {
    const l = win(['wt']);
    assert.equal(l.cmd, 'wt');
    assert.deepEqual(l.args.slice(0, 3), ['-w', '0', 'new-tab']);
    assert.ok(l.args.includes('C:\Users\Jo Smith\.openclaw\workspace-bot'));
    assert.deepEqual(l.args.slice(-3), ['/k', 'openclaw', 'tui']);
  });
  it('Windows falls back to a new cmd window without wt', () => {
    const l = win([]);
    assert.equal(l.shell, true);
    assert.match(l.cmd, /^start "QuickClaw bot" \/D "C:.*workspace-bot" cmd \/k openclaw tui$/);
  });
  it('Mac opens Terminal with a script that changes into the agent folder', () => {
    const l = oc.chatLaunch({ platform: 'darwin', name: 'bot', ws: '/Users/jo/.openclaw/workspace-bot', has: () => false });
    assert.equal(l.cmd, 'osascript');
    assert.ok(l.args.some((a) => a === 'do script "cd \\"/Users/jo/.openclaw/workspace-bot\\" && openclaw tui"' || a.includes('cd "/Users/jo/.openclaw/workspace-bot" && openclaw tui')));
  });
  it('Linux picks the first terminal it finds, or none', () => {
    const l = oc.chatLaunch({ platform: 'linux', name: 'bot', ws: '/home/jo/ws', has: (n) => n === 'konsole' });
    assert.equal(l.cmd, 'konsole');
    assert.equal(oc.chatLaunch({ platform: 'linux', name: 'bot', ws: '/home/jo/ws', has: () => false }), null);
  });
  it('refuses folders and names that could break out of a command line', () => {
    assert.equal(oc.chatLaunch({ platform: 'win32', name: 'bot', ws: 'C:\a&b', has: () => true }), null);
    assert.equal(oc.chatLaunch({ platform: 'darwin', name: 'bot', ws: '/tmp/a"b', has: () => true }), null);
    assert.equal(oc.chatLaunch({ platform: 'darwin', name: 'bot', ws: "/tmp/it's", has: () => true }), null);
    assert.equal(oc.chatLaunch({ platform: 'linux', name: 'b;ot', ws: '/tmp/ok', has: () => true }), null);
  });
});

describe('failure hints', () => {
  it('low host memory gets a plain-words hint', () => {
    assert.match(oc.failReason('{"error":{"message":"Host memory is too low for another CLI live session."}}'), /Close some programs/);
  });
  it('a Windows locked-file cleanup error gets a plain-words hint', () => {
    assert.match(oc.failReason('"message": "Agent exec cleanup failed: EBUSY: resource busy or locked, unlink x"'), /antivirus/);
  });
});

describe('answered but temp cleanup failed (OpenClaw 2026.11 on Windows)', () => {
  it('counts a model that answered even though OpenClaw could not delete its temp folder', async () => {
    process.env.STUB_CLEANUP_FAIL = 'claude-sonnet-5-5';
    const r = await oc.testModel('claude-cli/claude-sonnet-5-5', 5);
    assert.equal(r.ok, true);
  });
  it('still fails a model that did not answer', async () => {
    process.env.STUB_CLEANUP_FAIL = 'claude-sonnet-5-5';
    const r = await oc.testModel('claude-cli/claude-opus-5-5', 5);
    assert.equal(r.ok, false);
  });
  it('answeredButCleanupFailed needs both a reply and a cleanup error', () => {
    assert.equal(oc.answeredButCleanupFailed('"final": "OK", "error": {"kind": "cleanup"}'), true);
    assert.equal(oc.answeredButCleanupFailed('"final": "", "error": {"kind": "cleanup"}'), false);
    assert.equal(oc.answeredButCleanupFailed('"final": "OK", "error": {"kind": "exception"}'), false);
  });
});
