import { Button, ScrollView, StyleSheet, Text, View } from 'react-native';
import DeviceInfo from 'react-native-device-info';
import { VersionFloorProvider, useVersionFloor } from '@versionfloor/react-native';
import { APP_KEY, BASE_URL } from './src/config';

function Home() {
  const { decision, check, reset } = useVersionFloor();
  return (
    <ScrollView contentContainerStyle={styles.home}>
      <Text style={styles.title}>VersionFloor bare example</Text>
      <Text>status: {decision.status}</Text>
      <Text>source: {decision.source}</Text>
      <Text>
        react-native-device-info: {DeviceInfo.getVersion()} ({DeviceInfo.getBuildNumber()})
      </Text>
      <View style={styles.row}>
        <Button title="Check now" onPress={() => void check({ force: true })} />
        <Button title="Reset" onPress={() => void reset()} />
      </View>
    </ScrollView>
  );
}

export default function App() {
  return (
    <VersionFloorProvider appKey={APP_KEY} options={{ baseUrl: BASE_URL, logLevel: 'debug' }}>
      <Home />
    </VersionFloorProvider>
  );
}

const styles = StyleSheet.create({
  home: { flexGrow: 1, justifyContent: 'center', padding: 24, gap: 8 },
  title: { fontSize: 20, fontWeight: '600', marginBottom: 8 },
  row: { flexDirection: 'row', gap: 16, marginTop: 16 },
});
