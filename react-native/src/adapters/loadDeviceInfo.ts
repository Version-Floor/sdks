// One optional require per file, run at module load: Metro reports a failed require outside
// the initial load as a fatal error, and an unresolved optional shifts later dependency indexes.
declare const require: (id: string) => unknown;

let loaded: unknown;
try {
  loaded = require('react-native-device-info');
} catch {
  loaded = undefined;
}

export function loadDeviceInfo(): unknown {
  return loaded;
}
