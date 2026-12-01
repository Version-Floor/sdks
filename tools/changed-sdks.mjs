// Decides which SDK jobs a change needs. Rules are relative to the SDK root (`sdks/` in the monorepo, `.` in the mirror).
import { execFileSync } from 'node:child_process';
import { appendFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ALL = /^(contract|\.github|tools)\//;
const RULES = {
  flutter: /^(flutter|examples\/flutter)\//,
  'react-native': /^(react-native|examples\/expo|examples\/react-native)\/|^(package\.json|pnpm-lock\.yaml|pnpm-workspace\.yaml)$/,
  ios: /^(ios|examples\/ios)\/|^Package\.swift$/,
  android: /^(android|examples\/android)\//,
};

export function classify(files, { prefix = '', extraAll = null } = {}) {
  const result = Object.fromEntries(Object.keys(RULES).map((k) => [k, false]));
  const all = () => Object.keys(result).forEach((k) => (result[k] = true));
  for (const file of files) {
    if (extraAll && extraAll.test(file)) all();
    if (!file.startsWith(prefix)) continue;
    const rel = file.slice(prefix.length);
    if (ALL.test(rel)) all();
    for (const [sdk, re] of Object.entries(RULES)) if (re.test(rel)) result[sdk] = true;
  }
  return result;
}

const ZERO_SHA = /^0+$/;

// Returns the changed paths, or null when the change cannot be narrowed and every SDK must run.
export function changedFiles({ eventName, baseSha, headSha, before, sha }, diff) {
  let range;
  if (eventName === 'pull_request') range = `${baseSha}...${headSha}`;
  else if (eventName === 'push' && before && !ZERO_SHA.test(before)) range = `${before}...${sha}`;
  else return null;
  try {
    return diff(range).split('\n').filter(Boolean);
  } catch {
    return null;
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { SDKS_ROOT = '.', EVENT_NAME = '', BASE_SHA = '', HEAD_SHA = '', BEFORE_SHA = '', SHA = '', EXTRA_ALL = '', GITHUB_OUTPUT } = process.env;
  const git = (range) => execFileSync('git', ['diff', '--name-only', range], { encoding: 'utf8' });
  const files = changedFiles({ eventName: EVENT_NAME, baseSha: BASE_SHA, headSha: HEAD_SHA, before: BEFORE_SHA, sha: SHA }, git);
  const prefix = SDKS_ROOT === '.' ? '' : `${SDKS_ROOT.replace(/\/$/, '')}/`;
  const result = files === null
    ? classify(['contract/x'], { prefix: '' })
    : classify(files, { prefix, extraAll: EXTRA_ALL ? new RegExp(EXTRA_ALL) : null });
  for (const [sdk, run] of Object.entries(result)) {
    console.log(`${sdk}=${run}`);
    if (GITHUB_OUTPUT) appendFileSync(GITHUB_OUTPUT, `${sdk}=${run}\n`);
  }
}
