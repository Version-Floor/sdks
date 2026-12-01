// Each require is a literal string inside try/catch so Metro treats it as optional.
declare const require: (id: string) => unknown;

export function loadExpoApplication(): unknown {
  try {
    return require('expo-application');
  } catch {
    return undefined;
  }
}

export function loadExpoLocalization(): unknown {
  try {
    return require('expo-localization');
  } catch {
    return undefined;
  }
}

export function loadDeviceInfo(): unknown {
  try {
    return require('react-native-device-info');
  } catch {
    return undefined;
  }
}

export function loadAsyncStorage(): unknown {
  try {
    return require('@react-native-async-storage/async-storage');
  } catch {
    return undefined;
  }
}
