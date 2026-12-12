// Hosts may build model types for previews and tests (06 section 3).
import 'package:flutter_test/flutter_test.dart';
import 'package:versionfloor/versionfloor.dart';

void main() {
  test('a host builds non-ok decisions from the public library only', () {
    const update = VfUpdate(
      storeUrl: 'https://apps.apple.com/app/id1',
      title: 'Update required',
      message: 'Please update.',
      latestVersion: '2.0.0',
    );
    const force = VfDecision(
      status: VfStatus.forceUpdate,
      source: VfSource.network,
      shouldPrompt: true,
      update: update,
    );
    final maintenance = VfDecision(
      status: VfStatus.maintenance,
      source: VfSource.cache,
      shouldPrompt: false,
      maintenance: VfMaintenance(
        title: 'Back soon',
        message: 'Maintenance.',
        endsAt: DateTime.utc(2026, 12, 12, 10),
        link: const VfMaintenanceLink(label: 'Status', url: 'https://status.example.com'),
      ),
    );

    expect(force.status, VfStatus.forceUpdate);
    expect(force.update, update);
    expect(maintenance.maintenance?.link?.url, 'https://status.example.com');
    expect(maintenance == VfDecision.fallback, isFalse);
  });
}
