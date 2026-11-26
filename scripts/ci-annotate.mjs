// Prints each failed test as a GitHub Actions error annotation, so a failure is readable on the run page.
import fs from 'node:fs';
const lines = fs.readFileSync(process.argv[2], 'utf8').split(/\r?\n/);
let shown = 0;
for (let i = 0; i < lines.length && shown < 15; i++) {
  const m = lines[i].match(/^\s*not ok \d+ - (.*)$/);
  if (!m) continue;
  const detail = lines.slice(i + 1, i + 30).filter((l) => /error:|message:|expected:|actual:|code:|operator:/i.test(l)).map((l) => l.trim()).join(' | ').slice(0, 700);
  console.log(`::error title=test failed::${m[1]} :: ${detail}`);
  shown++;
}
if (!shown && lines.some((l) => /fail|error/i.test(l))) console.log(`::error title=no failing test line found::${lines.slice(-25).join(' | ').slice(0, 900)}`);
