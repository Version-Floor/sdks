import { Button, ScrollView, StyleSheet, Text, View } from 'react-native';
import * as Application from 'expo-application';
import { VersionFloorProvider, useVersionFloor } from '@versionfloor/react-native';

const baseUrl = process.env.EXPO_PUBLIC_VF_BASE_URL;
const appKey = process.env.EXPO_PUBLIC_VF_APP_KEY;
const appVersion = process.env.EXPO_PUBLIC_VF_APP_VERSION;
const buildNumber = process.env.EXPO_PUBLIC_VF_BUILD_NUMBER;

function Home() {
  const { decision, check, reset } = useVersionFloor();
  return (
    <ScrollView contentContainerStyle={styles.home}>
      <Text style={styles.title}>VersionFloor Expo example</Text>
      <Text>status: {decision.status}</Text>
      <Text>source: {decision.source}</Text>
      <Text>
        expo-application: {Application.nativeApplicationVersion ?? 'none'} (
        {Application.nativeBuildVersion ?? 'none'})
      </Text>
      <Text>appVersion override: {appVersion ?? 'none'}</Text>
      <View style={styles.row}>
        <Button title="Check now" onPress={() => void check({ force: true })} />
        <Button title="Reset" onPress={() => void reset()} />
      </View>
    </ScrollView>
  );
}

export default function App() {
  if (!appKey) {
    return (
      <View style={styles.home}>
        <Text>Set EXPO_PUBLIC_VF_APP_KEY (and EXPO_PUBLIC_VF_BASE_URL), then restart Metro.</Text>
      </View>
    );
  }
  return (
    <VersionFloorProvider
      appKey={appKey}
      options={{
        ...(baseUrl ? { baseUrl } : {}),
        ...(appVersion ? { appVersion } : {}),
        ...(buildNumber ? { buildNumber } : {}),
        logLevel: 'debug',
      }}
    >
      <Home />
    </VersionFloorProvider>
  );
}

const styles = StyleSheet.create({
  home: { flexGrow: 1, justifyContent: 'center', padding: 24, gap: 8 },
  title: { fontSize: 20, fontWeight: '600', marginBottom: 8 },
  row: { flexDirection: 'row', gap: 16, marginTop: 16 },
});
