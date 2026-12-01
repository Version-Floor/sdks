#!/usr/bin/env node
// Bundles src/index.ts minified and fails above the 30 KB budget (06 section 8).
import { build } from 'esbuild';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const LIMIT = 30720;
const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const external = [
  'react',
  'react/jsx-runtime',
  'react-native',
  '@react-native-async-storage/async-storage',
  'expo-application',
  'expo-localization',
  'react-native-device-info',
];

const result = await build({
  entryPoints: [join(root, 'src', 'index.ts')],
  bundle: true,
  minify: true,
  format: 'esm',
  platform: 'neutral',
  jsx: 'automatic',
  external,
  write: false,
  logLevel: 'error',
});
const bytes = result.outputFiles[0].contents.length;
console.log(`react-native bundle: ${bytes} bytes (limit ${LIMIT})`);
if (bytes > LIMIT) {
  console.error('size budget exceeded');
  process.exit(1);
}
