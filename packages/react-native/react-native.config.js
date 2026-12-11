// This file's stdout is consumed as JSON by the autolinking resolver gradle and CocoaPods invoke
// (`expo-modules-autolinking react-native-config --json`). Never `console.log` here -- it corrupts
// that payload and fails the build with an opaque JSON parse error.

const { parseAppductEnabled } = require("./autolink-env");

const ANDROID_BASE = {
  packageImportPath:
    "import com.callstack.appduct.AppductPackage;",
  packageInstance: "new AppductPackage()",
};

/**
 * iOS: `configurations` restricts *linking* to real per-variant Xcode configurations -- CocoaPods
 * never links the pod into an unlisted configuration. Android has no equivalent lever here:
 * `buildTypes` only restricts which Gradle configuration this project is linked through
 * (`debugImplementation` vs `implementation`), and RNGP's generated `PackageList.java` is shared,
 * unfiltered, by every variant -- restricting linking by variant would leave that shared file
 * referencing a class absent from the unlisted variant's classpath, a compile error. So Android
 * always links this project (`buildTypes` omitted below) and the dev/release split happens inside
 * `android/build.gradle` instead, via a `APPDUCT_ENABLED`-gated source set swap -- see that
 * file's own comment. Zero-config default is dev-only; release needs `APPDUCT_ENABLED=1` to
 * opt in, on both platforms, just through different mechanisms.
 *
 * React Native's SwiftPM autolinking ignores `configurations` and links the package into every
 * configuration; `Package.swift` applies the same dev-only default at compile time instead. Only
 * `excluded` below takes effect there.
 */
const devOnly = {
  android: ANDROID_BASE,
  ios: { configurations: ["Debug"] },
};

/**
 * `configurations: []` is CocoaPods' "no restriction": the pod links into every Xcode
 * configuration the project actually has. Listing `["Debug", "Release"]` instead would widen this
 * by spelling and miss a configuration called `Staging` or `Internal`, and `pod install` hard-fails
 * with "Unknown configuration whitelisted: Release" in a project that has no `Release` at all.
 * Only the opt-in widens this way; the dev-only default above still names `Debug`, so a build is
 * never carried by a name guess.
 */
const everyBuild = {
  android: ANDROID_BASE,
  ios: { configurations: [] },
};

/** `null` marks a platform as not linkable, which is how a package opts itself out. */
const excluded = { android: null, ios: null };

/**
 * Parse errors fall back to dev-only rather than propagating: the resolver swallows whatever this
 * file throws (exits 0 and autodetects the package anyway), so raising here would read as a gate
 * that does not exist. An unrecognized value must behave exactly like an unset one -- fail open
 * into "every build" would ship Appduct into a release build over a typo. `app.plugin.js`
 * validates the value where a throw does fail the build, and `appduct doctor` is what
 * establishes whether a built artifact actually carries Appduct.
 */
function resolvePlatforms() {
  let enabled;
  try {
    enabled = parseAppductEnabled();
  } catch {
    return devOnly;
  }

  if (enabled === false) {
    return excluded;
  }

  return enabled === true ? everyBuild : devOnly;
}

module.exports = {
  dependency: { platforms: resolvePlatforms() },
  // Exposed for unit testing only -- not part of the documented public API.
  __testables: { resolvePlatforms, devOnly, everyBuild, excluded },
};
