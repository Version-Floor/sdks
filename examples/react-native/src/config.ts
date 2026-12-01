import { Platform } from 'react-native';

// The one place to set the decision host and app key. The Android emulator reaches the
// computer at 10.0.2.2, the iOS simulator at 127.0.0.1.
export const APP_KEY = 'vf_pub_abcdefghijklmnopqrstuvwx';
export const PORT = 8796;
export const BASE_URL =
  Platform.OS === 'android' ? `http://10.0.2.2:${PORT}` : `http://127.0.0.1:${PORT}`;
