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

import { Text } from 'react-native';

function RootNavigator() {
  return null;
}

export function LocalDevelopment() {
  // region local
  return (
    // From an Android emulator, use http://10.0.2.2:8788 instead of localhost.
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

export function ThemedApp() {
  // region theme
  return (
    <VersionFloorProvider
      appKey={__DEV__ ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>'}
      theme={{
        logo: { uri: 'https://example.com/logo.png' },
        colors: { background: '#101828', text: '#ffffff', accent: '#7c5cff', onAccent: '#ffffff' },
        fonts: { title: 'Inter-Bold' },
      }}
    >
      <RootNavigator />
    </VersionFloorProvider>
  );
  // endregion theme
}

export function ReplacedScreenApp() {
  // region render
  return (
    <VersionFloorProvider
      appKey={__DEV__ ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>'}
      renderMaintenance={(decision) => <Text>{decision.maintenance?.title ?? 'Back soon'}</Text>}
    >
      <RootNavigator />
    </VersionFloorProvider>
  );
  // endregion render
}
