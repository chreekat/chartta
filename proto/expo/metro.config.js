const { getDefaultConfig } = require('expo/metro-config');

const config = getDefaultConfig(__dirname);

// Import *.svg as React components (react-native-svg-transformer) instead of as image assets.
// The transformer wraps @expo/metro-config/babel-transformer, so @expo/metro-config must be
// hoisted to node_modules/@expo (`npm dedupe` if npm ever nests it under expo/node_modules).
config.transformer.babelTransformerPath = require.resolve('react-native-svg-transformer/expo');
config.resolver.assetExts = config.resolver.assetExts.filter((ext) => ext !== 'svg');
config.resolver.sourceExts.push('svg');

module.exports = config;
