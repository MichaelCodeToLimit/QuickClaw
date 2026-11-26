// Candidate Claude models, best first. Each is tested before it can be used.
import { testModel, quickCheck } from './oc.mjs';
import { out } from './ui.mjs';

export const MODEL_ORDER = [
  'claude-cli/claude-fable-5-2',
  'claude-cli/claude-opus-5-5',
  'claude-cli/claude-sonnet-5-5',
  'claude-cli/claude-haiku-5-5',
];
const timeout = () => Number(process.env.CLAW_TEST_TIMEOUT || 120);

const screenTimeout = () => Math.min(60, timeout());
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const lowMemory = (r) => !r.ok && /memory is too low/i.test(r.reason || '');
// Running every model at once needs several Claude sessions open together, which a PC with little free memory refuses.
// Models that failed only for that reason are retried one at a time, after a short pause.
async function retryLowMemory(results, run) {
  const wait = Number(process.env.CLAW_MEM_RETRY_WAIT ?? 4) * 1000;
  for (let round = 0; round < 2; round++) {
    const idx = results.map((r, i) => (lowMemory(r) ? i : -1)).filter((i) => i >= 0);
    if (!idx.length) break;
    await sleep(wait);
    for (const i of idx) results[i] = await run(MODEL_ORDER[i]);
  }
  return results;
}
const screenAll = async () => retryLowMemory(await Promise.all(MODEL_ORDER.map((model) => quickCheck(model, screenTimeout()))), (m) => quickCheck(m, screenTimeout()));
const row = (model, r) => ({ model, status: r.ok ? 'ok' : 'fail', reason: r.reason });

// Stage 1 asks Claude Code directly for every model at once (seconds), so models that cannot work are dropped fast.
// Stage 2 sends the real test message through OpenClaw, the exact route the agent will use.
// -> [{ model, status: 'ok'|'fail', reason }] in MODEL_ORDER (all models; stage 2 runs in parallel)
export async function testAll() {
  const screen = await screenAll();
  const real = await retryLowMemory(await Promise.all(MODEL_ORDER.map((model, i) => (screen[i].ok ? testModel(model, timeout()) : Promise.resolve(screen[i])))),
    (m) => (screen[MODEL_ORDER.indexOf(m)].ok ? testModel(m, timeout()) : Promise.resolve(screen[MODEL_ORDER.indexOf(m)])));
  return MODEL_ORDER.map((model, i) => row(model, real[i]));
}
// -> { model: best working model or null, results }. Real tests run best-first, only for models that passed the screen.
export async function firstOk() {
  const screen = await screenAll();
  const results = [];
  for (let i = 0; i < MODEL_ORDER.length; i++) {
    const model = MODEL_ORDER[i];
    if (!screen[i].ok) { results.push(row(model, screen[i])); continue; }
    const r = await testModel(model, timeout());
    results.push(row(model, r));
    if (r.ok) return { model, results };
  }
  return { model: null, results };
}
export function showResults(rows) {
  for (const r of rows) out(r.status === 'ok' ? `  OK    ${r.model}
` : `  FAIL  ${r.model} - ${r.reason}
`);
}
