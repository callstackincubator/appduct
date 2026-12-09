// PLAYGROUND_SPM=1 builds the iOS app with Swift Package Manager instead of CocoaPods. Set it for
// both `expo prebuild` and the build: Xcode re-runs autolinking during the build. CocoaPods stays
// the default because Expo SDK 58's generated ExpoRouter package is missing its RNScreens
// dependency, so an SPM build fails until that is fixed upstream (see README.md).
module.exports = ({ config }) => ({
  ...config,
  experiments: {
    ...config.experiments,
    swiftPackageManager: process.env.PLAYGROUND_SPM === "1",
  },
});
