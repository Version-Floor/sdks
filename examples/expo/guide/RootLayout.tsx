// Snippets of the Expo force update guide on the site. They edit app/_layout.tsx of a fresh
// create-expo-app project (SDK 54), so this folder is excluded from the example's type check.
// region layout
import { DarkTheme, DefaultTheme, ThemeProvider } from '@react-navigation/native';
import { Stack } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import 'react-native-reanimated';
import { VersionFloorProvider } from '@versionfloor/react-native';

import { useColorScheme } from '@/hooks/use-color-scheme';

export const unstable_settings = {
  anchor: '(tabs)',
};

export default function RootLayout() {
  const colorScheme = useColorScheme();

  return (
    <VersionFloorProvider
      appKey="<YOUR_TESTING_APP_KEY>"
      options={{ appVersion: '1.0.0', buildNumber: '1' }}
    >
      <ThemeProvider value={colorScheme === 'dark' ? DarkTheme : DefaultTheme}>
        <Stack>
          <Stack.Screen name="(tabs)" options={{ headerShown: false }} />
          <Stack.Screen name="modal" options={{ presentation: 'modal', title: 'Modal' }} />
        </Stack>
        <StatusBar style="auto" />
      </ThemeProvider>
    </VersionFloorProvider>
  );
}
// endregion layout

export function DevelopmentBuild() {
  return (
    <VersionFloorProvider
      // region dev-build
      appKey={__DEV__ ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>'}
      // endregion dev-build
    >
      <Stack />
    </VersionFloorProvider>
  );
}
