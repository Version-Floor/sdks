// Snippets of the Expo force update guide on the site. They edit src/app/_layout.tsx of a fresh
// create-expo-app project (SDK 58), so this folder is excluded from the example's type check.
// region layout
import { DarkTheme, DefaultTheme, ThemeProvider } from 'expo-router';
import * as SplashScreen from 'expo-splash-screen';
import { useColorScheme } from 'react-native';
import { VersionFloorProvider } from '@versionfloor/react-native';

import { AnimatedSplashOverlay } from '@/components/animated-icon';
import AppTabs from '@/components/app-tabs';

SplashScreen.preventAutoHideAsync();

export default function TabLayout() {
  const colorScheme = useColorScheme();
  return (
    <VersionFloorProvider
      appKey="<YOUR_TESTING_APP_KEY>"
      options={{ appVersion: '1.0.0', buildNumber: '1' }}
    >
      <ThemeProvider value={colorScheme === 'dark' ? DarkTheme : DefaultTheme}>
        <AnimatedSplashOverlay />
        <AppTabs />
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
      <AppTabs />
    </VersionFloorProvider>
  );
}
