import * as fs from 'fs';
import * as path from 'path';
import { parseBody } from '../src/core/record';
import { FIXTURE_DIR, fixtureBody } from './support/fakes';

interface Entry {
  file: string;
  server_valid: boolean;
  client_result: string;
}

const manifest = JSON.parse(fs.readFileSync(path.join(FIXTURE_DIR, 'manifest.json'), 'utf8')) as {
  fixtures: Entry[];
};
const WIRE: Record<string, string> = {
  ok: 'ok',
  soft_update: 'softUpdate',
  force_update: 'forceUpdate',
  maintenance: 'maintenance',
};

describe('response fixtures', () => {
  it('lists every fixture file', () => {
    const listed = manifest.fixtures.map((f) => f.file).sort();
    const onDisk = fs.readdirSync(FIXTURE_DIR).filter((f) => f !== 'manifest.json').sort();
    expect(listed.length).toBeGreaterThan(0);
    expect(listed).toEqual(onDisk);
  });

  it.each(manifest.fixtures.map((f) => [f.file, f] as const))('%s', (_file, entry) => {
    const parsed = parseBody(fixtureBody(entry.file));
    if (entry.client_result === 'failure') expect(parsed).toBeNull();
    else expect(parsed?.status).toBe(WIRE[entry.client_result]);
  });

  it('never accepts a hostile store URL', () => {
    for (const file of ['hostile_url_file.json', 'hostile_url_intent.json', 'hostile_url_javascript.json']) {
      expect(parseBody(fixtureBody(file))).toBeNull();
    }
  });

  it('drops a hostile maintenance link and keeps the block', () => {
    const parsed = parseBody(fixtureBody('maintenance_hostile_link.json'));
    expect(parsed?.status).toBe('maintenance');
    expect(parsed?.maintenance?.link).toBeUndefined();
  });

  it('keeps a valid maintenance link and a custom https store host', () => {
    expect(parseBody(fixtureBody('maintenance_with_link.json'))?.maintenance?.link?.url).toMatch(/^https:/);
    expect(parseBody(fixtureBody('force_update_custom_store_host.json'))?.status).toBe('forceUpdate');
  });
});
