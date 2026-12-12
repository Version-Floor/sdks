// Hosts may build model types for previews and tests (06 section 3).
import type { Decision, Maintenance, MaintenanceLink, Update } from '../src';

describe('public model types', () => {
  it('lets a host build non-ok decisions from the package entry only', () => {
    const update: Update = {
      storeUrl: 'https://play.google.com/store/apps/details?id=com.example',
      title: 'Update required',
      message: 'Please update.',
      latestVersion: '2.0.0',
    };
    const link: MaintenanceLink = { label: 'Status', url: 'https://status.example.com' };
    const maintenance: Maintenance = { title: 'Back soon', message: 'Maintenance.', link };
    const force: Decision = { status: 'forceUpdate', source: 'network', shouldPrompt: true, update };
    const down: Decision = { status: 'maintenance', source: 'cache', shouldPrompt: false, maintenance };

    expect(force.update?.latestVersion).toBe('2.0.0');
    expect(down.maintenance?.link?.url).toBe('https://status.example.com');
  });
});
