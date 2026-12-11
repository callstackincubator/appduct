// The iOS app builds with Swift Package Manager. PLAYGROUND_COCOAPODS=1 builds it with CocoaPods
// instead; set it for both `expo prebuild` and the build, because Xcode re-runs autolinking during
// the build. CI builds both ways.
module.exports = ({ config }) => ({
  ...config,
  experiments: {
    ...config.experiments,
    swiftPackageManager: process.env.PLAYGROUND_COCOAPODS !== "1",
  },
});
