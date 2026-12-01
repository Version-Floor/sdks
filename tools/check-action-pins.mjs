// Fails when a workflow or action file has a `uses:` that is not a full commit SHA, a local path or a docker digest.
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const USES = /^\s*(?:-\s+)?uses:\s*(['"]?)([^\s'"#]+)\1/;
const SHA_REF = /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+(?:\/[A-Za-z0-9_./-]+)?@[0-9a-f]{40}$/;
const DOCKER_DIGEST = /^docker:\/\/\S+@sha256:[0-9a-f]{64}$/;

export function isPinned(ref) {
  return ref.startsWith('./') || SHA_REF.test(ref) || DOCKER_DIGEST.test(ref);
}

export function findViolations(text, file = '<input>') {
  const out = [];
  text.split('\n').forEach((line, i) => {
    const m = USES.exec(line);
    if (m && !isPinned(m[2])) out.push(`${file}:${i + 1}: ${m[2]}`);
  });
  return out;
}

function yamlFiles(dir) {
  const files = [];
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) files.push(...yamlFiles(path));
    else if (/\.ya?ml$/.test(name)) files.push(path);
  }
  return files;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const roots = process.argv.length > 2 ? process.argv.slice(2) : ['.github', 'sdks/.github'];
  const files = roots.filter((r) => existsSync(r)).flatMap((r) => (statSync(r).isDirectory() ? yamlFiles(r) : [r]));
  const bad = files.flatMap((f) => findViolations(readFileSync(f, 'utf8'), f));
  for (const v of bad) console.error(`unpinned: ${v}`);
  console.log(`check-action-pins: ${files.length} files, ${bad.length} unpinned`);
  process.exit(bad.length > 0 || files.length === 0 ? 1 : 0);
}
