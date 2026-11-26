import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { NODE_ROOT } from './helpers.mjs';

const read = (f) => fs.readFileSync(path.join(NODE_ROOT, f), 'utf8');

describe('launchers', () => {
  it('all launchers exist', () => {
    for (const f of ['claw-setup.bat', 'claw-setup.command', 'claw-customize.bat', 'claw-customize.command', 'bin/quickclaw.mjs']) assert.ok(fs.existsSync(path.join(NODE_ROOT, f)), f);
  });
  it('the .bat launchers quote the script path and check for Node.js', () => {
    assert.match(read('claw-setup.bat'), /node "%~dp0bin\\quickclaw\.mjs" setup/);
    assert.match(read('claw-customize.bat'), /node "%~dp0bin\\quickclaw\.mjs" customize/);
    assert.match(read('claw-setup.bat'), /where node/);
  });
  it('the .command launchers are executable in git', { skip: !fs.existsSync(path.join(NODE_ROOT, '..', '.git')) }, () => {
    for (const f of ['claw-setup.command', 'claw-customize.command', 'bin/quickclaw.mjs']) {
      const mode = execFileSync('git', ['ls-files', '-s', f], { cwd: NODE_ROOT, encoding: 'utf8' }).split(' ')[0];
      assert.equal(mode, '100755', f);
    }
  });
  it('the CLI prints usage and exits 2 for an unknown command', () => {
    let code = 0;
    try { execFileSync(process.execPath, [path.join(NODE_ROOT, 'bin', 'quickclaw.mjs'), 'nope'], { stdio: 'pipe' }); } catch (e) { code = e.status; }
    assert.equal(code, 2);
  });
});