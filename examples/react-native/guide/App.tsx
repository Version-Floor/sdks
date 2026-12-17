// Snippet of the React Native force update guide on the site: App.tsx of a fresh community CLI project.
// region app
import { StyleSheet, Text, View } from 'react-native';
import { VersionFloorProvider } from '@versionfloor/react-native';

export default function App() {
  return (
    <VersionFloorProvider
      appKey={__DEV__ ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>'}
    >
      <View style={styles.screen}>
        <Text style={styles.title}>My app</Text>
      </View>
    </VersionFloorProvider>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  title: { fontSize: 24, fontWeight: '600' },
});
// endregion app
