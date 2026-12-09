// expo-router depends on @react-native-masked-view/masked-view, which ships no Package.swift, so
// React Native's Swift Package Manager autolinking (PLAYGROUND_SPM=1, see app.config.js) refuses
// to build it. expo-router renders its children unmasked when the native view is absent, and the
// playground's native-stack header never uses it, so it is left out of iOS builds either way.
module.exports = {
  dependencies: {
    "@react-native-masked-view/masked-view": { platforms: { ios: null } },
  },
};
