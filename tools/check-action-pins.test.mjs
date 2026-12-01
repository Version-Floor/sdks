import { test } from 'node:test';
import assert from 'node:assert/strict';
import { findViolations, isPinned } from './check-action-pins.mjs';

const sha = '3d3c42e5aac5ba805825da76410c181273ba90b1';

test('accepts a full SHA pin with or without a sub path', () => {
  assert.equal(isPinned(`actions/checkout@${sha}`), true);
  assert.equal(isPinned(`gradle/actions/setup-gradle@${sha}`), true);
});

test('accepts a local path and a docker digest', () => {
  assert.equal(isPinned('./sdks/.github/actions/test-flutter'), true);
  assert.equal(isPinned(`docker://alpine@sha256:${'a'.repeat(64)}`), true);
});

test('rejects tags, branches, short SHAs and docker tags', () => {
  for (const ref of ['actions/checkout@v4', 'actions/checkout@main', 'actions/checkout@3d3c42e', 'docker://alpine:3.20', 'actions/checkout']) {
    assert.equal(isPinned(ref), false, ref);
  }
});

test('reports file and line, ignores comments and run text', () => {
  const text = [
    'steps:',
    `  - uses: actions/checkout@${sha} # v7`,
    '  - uses: actions/cache@v4',
    '    # uses: actions/setup-node@v4',
    '  - run: echo "uses: foo/bar@v1"',
    '  - uses: "actions/setup-java@v6"',
  ].join('\n');
  assert.deepEqual(findViolations(text, 'w.yml'), ['w.yml:3: actions/cache@v4', 'w.yml:6: actions/setup-java@v6']);
});
