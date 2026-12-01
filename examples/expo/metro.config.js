const path = require('path');
const { getDefaultConfig } = require('expo/metro-config');

const config = getDefaultConfig(__dirname);
const sdkRoot = path.resolve(__dirname, '../../react-native');
const anchor = path.join(__dirname, 'index.js');

// The SDK has its own devDependencies. Bare imports from its sources resolve from this app so
// react, react-native and the Expo modules exist once in the bundle.
config.resolver.resolveRequest = (context, moduleName, platform) => {
  const bare = !moduleName.startsWith('.') && !path.isAbsolute(moduleName);
  if (bare && context.originModulePath.startsWith(sdkRoot + path.sep)) {
    return context.resolveRequest({ ...context, originModulePath: anchor }, moduleName, platform);
  }
  return context.resolveRequest(context, moduleName, platform);
};

module.exports = config;
