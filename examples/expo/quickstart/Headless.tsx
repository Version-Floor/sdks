// Quickstart snippets shown in the docs. Regions are checked by apps/site/scripts/check-snippets.ts.
// This file is not used by the example app.
// region headless
import { Button, Text } from 'react-native';
import { useVersionFloor } from '@versionfloor/react-native';

export function StatusLine() {
  const { decision, check } = useVersionFloor();
  return (
    <>
      <Text>{decision.status}</Text>
      <Button title="Check now" onPress={() => void check({ force: true })} />
    </>
  );
}
// endregion headless

import { VersionFloor } from '@versionfloor/react-native';

// region check-force
// Call this when your own backend reports an outage.
export async function onOwnBackendOutage() {
  await VersionFloor.check({ force: true });
}
// endregion check-force
