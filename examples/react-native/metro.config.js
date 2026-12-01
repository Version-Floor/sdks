const path = require('path');
const { getDefaultConfig, mergeConfig } = require('@react-native/metro-config');

const sdkRoot = path.resolve(__dirname, '../../react-native');
const anchor = path.join(__dirname, 'index.js');

// The SDK workspace has its own react and react-native. Bare imports from its files resolve
// from this app so each exists once in the bundle.
const config = {
  watchFolders: [sdkRoot, path.resolve(__dirname, '../../node_modules')],
  resolver: {
    resolveRequest: (context, moduleName, platform) => {
      const bare = !moduleName.startsWith('.') && !path.isAbsolute(moduleName);
      if (bare && context.originModulePath.startsWith(sdkRoot + path.sep)) {
        return context.resolveRequest({ ...context, originModulePath: anchor }, moduleName, platform);
      }
      return context.resolveRequest(context, moduleName, platform);
    },
  },
};

module.exports = mergeConfig(getDefaultConfig(__dirname), config);
