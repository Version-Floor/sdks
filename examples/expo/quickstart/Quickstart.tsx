// Quickstart snippets shown in the docs. Regions are checked by apps/site/scripts/check-snippets.ts.
// This file is not used by the example app.
// region configure
import { VersionFloorProvider } from '@versionfloor/react-native';

export default function App() {
  return (
    <VersionFloorProvider
      appKey={__DEV__ ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>'}
    >
      <RootNavigator />
    </VersionFloorProvider>
  );
}
// endregion configure

function RootNavigator() {
  return null;
}

export function LocalDevelopment() {
  // region local
  return (
    <VersionFloorProvider
      appKey={__DEV__ ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>'}
      options={{ baseUrl: 'http://localhost:8788' }}
    >
      <RootNavigator />
    </VersionFloorProvider>
  );
  // endregion local
}

export function ExpoGo() {
  // region expo-go
  return (
    <VersionFloorProvider
      appKey="<YOUR_TESTING_APP_KEY>"
      options={{ appVersion: '1.0.0', buildNumber: '1' }}
    >
      <RootNavigator />
    </VersionFloorProvider>
  );
  // endregion expo-go
}
