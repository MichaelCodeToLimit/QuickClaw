// Text, prompts and output. Plain mode (CLAW_TEST=1 or piped stdin) reads one answer per line.
import fs from 'node:fs';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath } from 'node:url';

const PKG_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const clawRoot = () => process.env.CLAW_ROOT || PKG_ROOT;
export const userHome = () => process.env.USERPROFILE || process.env.HOME || '.';

export function getText(en) {
  const lang = process.env.CLAW_LANG;
  if (lang && lang !== 'en') {
    const f = path.join(clawRoot(), 'lang', `${lang}.txt`);
    if (fs.existsSync(f)) {
      for (const line of fs.readFileSync(f, 'utf8').split('\n')) {
        const i = line.indexOf('\t');
        if (i > 0 && line.slice(0, i) === en) return line.slice(i + 1).replace(/\r$/, '');
      }
    }
  }
  return en;
}
export const out = (s) => process.stdout.write(s);
export const say = (en) => out(getText(en) + '\n');
export const tip = (en) => out('Tip: ' + getText(en) + '\n');

// ---- style (interactive terminals only; plain mode stays unstyled)
const FONT = {
  C: [' ████', '█    ', '█    ', '█    ', ' ████'],
  L: ['█    ', '█    ', '█    ', '█    ', '█████'],
  A: [' ███ ', '█   █', '█████', '█   █', '█   █'],
  W: ['█   █', '█   █', '█ █ █', '██ ██', '█   █'],
  Q: [' ███ ', '█   █', '█ █ █', '█  █ ', ' ██ █'],
  U: ['█   █', '█   █', '█   █', '█   █', ' ███ '],
  I: ['█████', '  █  ', '  █  ', '  █  ', '█████'],
  K: ['█   █', '█  █ ', '███  ', '█  █ ', '█   █'],
};
// Some older Windows consoles cannot draw the bullet, so fall back to a plain asterisk there.
const MARK = (process.platform !== 'win32' || process.env.WT_SESSION) ? '• ' : '* ';
const GREENS = [22, 28, 34, 40, 46];
const col = (n, t) => `\x1b[38;5;${n}m${t}\x1b[0m`;
const green = (t) => col(46, t);
const dim = (t) => `\x1b[2m${t}\x1b[0m`;
const bold = (t) => `\x1b[1m${t}\x1b[0m`;

export function banner(subtitle = 'AGENT SETUP WIZARD') {
  if (isPlain()) return;
  const word = 'QUICKCLAW';
  out('\n');
  for (let r = 0; r < 5; r++) out(' ' + [...word].map((ch) => col(GREENS[r], FONT[ch][r])).join('  ') + '\n');
  out('\n   ' + dim(subtitle.split('').join(' ')) + '\n\n');
}

// ---- input
let injected = null;
let reader = null;
export function useLines(arr) { injected = arr ? [...arr] : null; }

class LineReader {
  constructor(input) {
    this.q = []; this.waiters = []; this.closed = false;
    this.rl = readline.createInterface({ input });
    this.rl.on('line', (l) => { const w = this.waiters.shift(); if (w) w(l); else this.q.push(l); });
    this.rl.on('close', () => { this.closed = true; for (const w of this.waiters) w(null); this.waiters = []; });
  }
  next() {
    if (this.q.length) return Promise.resolve(this.q.shift());
    if (this.closed) return Promise.resolve(null);
    return new Promise((r) => this.waiters.push(r));
  }
}
export const isPlain = () => injected !== null || process.env.CLAW_TEST === '1' || !process.stdin.isTTY;

export function needTty() {
  if (isPlain() && process.env.CLAW_TEST !== '1' && !process.stdin.isTTY) {
    out(getText('This wizard needs a terminal. Run it from a terminal window.') + '\n');
    process.exit(2);
  }
}

async function plainLine() {
  if (injected) return injected.length ? injected.shift() : '';
  reader = reader || new LineReader(process.stdin);
  const l = await reader.next();
  return l === null ? '' : l.replace(/\r$/, '');
}

async function ttyLine(prompt) {
  const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
  return new Promise((resolve) => rl.question(prompt, (a) => { rl.close(); resolve(a); }));
}

// menu(prompt, options) -> 1-based number
export async function menu(prompt, options) {
  const n = options.length;
  if (isPlain()) {
    out(prompt + '\n');
    options.forEach((o, i) => out(`  ${i + 1}) ${o}\n`));
    const v = parseInt(await plainLine(), 10);
    return Number.isInteger(v) && v >= 1 && v <= n ? v : 1;
  }
  return keyMenu(prompt, options);
}

function keyMenu(prompt, options) {
  return new Promise((resolve) => {
    const n = options.length; let sel = 1;
    readline.emitKeypressEvents(process.stdin);
    process.stdin.setRawMode(true); process.stdin.resume();
    out('\x1b[?25l' + green(MARK) + bold(prompt) + '\n');
    const draw = (first) => {
      if (!first) out(`\x1b[${n + 1}A`);
      options.forEach((o, i) => out('\x1b[2K' + green('│ ') + (i + 1 === sel ? green(MARK) + bold(o) : dim('· ' + o)) + '\n'));
      out('\x1b[2K' + green('└') + '\n');
    };
    draw(true);
    const done = (v) => { process.stdin.setRawMode(false); process.stdin.off('keypress', onKey); process.stdin.pause(); out('\x1b[?25h'); resolve(v); };
    const onKey = (s, k) => {
      if (k && k.ctrl && k.name === 'c') { out('\x1b[?25h'); process.stdin.setRawMode(false); process.kill(process.pid, 'SIGINT'); return; }
      if (k && k.name === 'up' && sel > 1) sel--;
      else if (k && k.name === 'down' && sel < n) sel++;
      else if (k && k.name === 'return') return done(sel);
      else if (s && /^[1-9]$/.test(s) && Number(s) <= n) sel = Number(s);
      draw(false);
    };
    process.stdin.on('keypress', onKey);
  });
}

export async function yesNo(prompt, def = 'y') {
  const hint = def === 'n' ? '[y/N]' : '[Y/n]';
  let a;
  if (isPlain()) { out(`${prompt} ${hint} `); a = await plainLine(); } else a = await ttyLine(green(MARK) + bold(prompt) + ' ' + dim(hint) + ' ');
  if (a === '') a = def;
  return /^[Yy]/.test(a);
}

export async function text(prompt, def = '') {
  const p = def ? `${prompt} [${def}]: ` : `${prompt}: `;
  let a;
  if (isPlain()) { out(p); a = await plainLine(); } else a = await ttyLine(green(MARK) + bold(prompt) + (def ? ' ' + dim('[' + def + ']') : '') + ': ');
  return a === '' ? def : a;
}