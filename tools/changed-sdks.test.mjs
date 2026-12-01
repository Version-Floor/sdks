import { test } from 'node:test';
import assert from 'node:assert/strict';
import { changedFiles, classify } from './changed-sdks.mjs';

const only = (r) => Object.keys(r).filter((k) => r[k]);

test('a change under one SDK directory runs only that SDK', () => {
  assert.deepEqual(only(classify(['flutter/lib/a.dart'])), ['flutter']);
  assert.deepEqual(only(classify(['examples/expo/App.tsx'])), ['react-native']);
  assert.deepEqual(only(classify(['android/versionfloor/x.kt'])), ['android']);
  assert.deepEqual(only(classify(['examples/ios/a.swift'])), ['ios']);
});

test('contract, workflow and tools changes run all four', () => {
  for (const f of ['contract/scenarios/a.json', '.github/workflows/ci.yml', '.github/actions/test-ios/action.yml', 'tools/stub-server.mjs']) {
    assert.equal(only(classify([f])).length, 4, f);
  }
});

test('Package.swift runs iOS only; the workspace files run React Native', () => {
  assert.deepEqual(only(classify(['Package.swift'])), ['ios']);
  assert.deepEqual(only(classify(['pnpm-lock.yaml'])), ['react-native']);
});

test('monorepo prefix ignores files outside sdks/ and honors the extra pattern', () => {
  const opts = { prefix: 'sdks/', extraAll: /^\.github\/workflows\/sdk-ci\.yml$/ };
  assert.deepEqual(only(classify(['apps/api/a.ts', 'docs/x.md'], opts)), []);
  assert.deepEqual(only(classify(['sdks/flutter/a.dart', 'apps/api/a.ts'], opts)), ['flutter']);
  assert.equal(only(classify(['.github/workflows/sdk-ci.yml'], opts)).length, 4);
  assert.equal(only(classify(['sdks/contract/openapi.json'], opts)).length, 4);
  assert.deepEqual(only(classify(['.github/workflows/ci.yml'], opts)), []);
});

test('a push is diffed from the previous tip, so a push without SDK changes runs nothing', () => {
  const ranges = [];
  const diff = (range) => (ranges.push(range), 'apps/api/a.ts\ndocs/x.md\n');
  const files = changedFiles({ eventName: 'push', before: 'a'.repeat(40), sha: 'b'.repeat(40) }, diff);
  assert.deepEqual(ranges, [`${'a'.repeat(40)}...${'b'.repeat(40)}`]);
  assert.deepEqual(only(classify(files, { prefix: 'sdks/' })), []);
});

test('everything runs for a new branch, a failed diff, a manual run and a schedule', () => {
  const diff = () => 'sdks/flutter/a.dart';
  const bad = () => { throw new Error('bad revision'); };
  assert.equal(changedFiles({ eventName: 'push', before: '0'.repeat(40), sha: 'b'.repeat(40) }, diff), null);
  assert.equal(changedFiles({ eventName: 'push', before: 'a'.repeat(40), sha: 'b'.repeat(40) }, bad), null);
  assert.equal(changedFiles({ eventName: 'workflow_dispatch' }, diff), null);
  assert.equal(changedFiles({ eventName: 'schedule' }, diff), null);
  assert.deepEqual(changedFiles({ eventName: 'pull_request', baseSha: 'a', headSha: 'b' }, diff), ['sdks/flutter/a.dart']);
});
