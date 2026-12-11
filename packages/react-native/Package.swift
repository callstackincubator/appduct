// swift-tools-version: 6.0
// Swift Package Manager manifest for React Native's SwiftPM autolinking (react-native >= 0.88, Expo
// `experiments.swiftPackageManager`). CocoaPods builds read Appduct.podspec instead and never see
// this file.
import Foundation
import PackageDescription

// CocoaPods links Appduct into the `Debug` configuration only, unless APPDUCT_ENABLED=1 (see
// react-native.config.js). React Native's SwiftPM autolinking has no per-configuration linking, so
// the same default is enforced at compile time instead: every source is wrapped in
// `#if APPDUCT_ENABLED`, which is defined for `Debug` only, so a Release build compiles Appduct to
// nothing. APPDUCT_ENABLED=0 never reaches this file: autolinking drops the package before Xcode
// resolves it. Any value other than 1/true keeps the dev-only default, so a typo fails closed.
//
// A stale build folder fails open, on purpose. Xcode caches the evaluated manifest in the build
// folder, so a folder first built with APPDUCT_ENABLED=1 keeps every configuration enabled after
// the variable is unset, until the folder is deleted (the build variants guide says
// so). The root Package.swift avoids this with the `AlwaysEnabled` trait, but React Native's
// autolinking references this package as `.package(name:path:)` from a generated manifest and
// `swiftpmConfig` has no way to pass traits, so the environment is the only input we get. A file
// check in this manifest would be cached the same way.
let enabledInEveryConfiguration = ["1", "true"].contains(
  Context.environment["APPDUCT_ENABLED"]?.trimmingCharacters(in: .whitespaces).lowercased()
)
let enabledCondition: BuildSettingCondition? =
  enabledInEveryConfiguration ? nil : .when(configuration: .debug)

let package = Package(
  name: "Appduct",
  platforms: [
    .iOS("15.1"),
    .tvOS("15.1"),
  ],
  products: [
    .library(name: "Appduct", targets: ["Appduct", "AppductSwift"])
  ],
  dependencies: [
    // Both paths are resolved by the autolinker relative to
    // build/generated/autolinking/libs/Appduct in the app, where it links this package.
    .package(name: "ReactNative", path: "../../../../xcframeworks"),
    .package(name: "React-GeneratedCode", path: "../../../ios"),
  ],
  targets: [
    // The TurboModule itself (Objective-C++). SwiftPM cannot compile Swift and Objective-C in one
    // target, so the Swift half lives in AppductSwift below. This target reaches it only through
    // the AppductTurboBridging protocol in include/, which the Swift class conforms to.
    .target(
      name: "Appduct",
      dependencies: [
        .product(name: "ReactHeaders", package: "ReactNative"),
        .product(name: "ReactNativeHeaders", package: "ReactNative"),
        .product(name: "ReactNativeDependenciesHeaders", package: "ReactNative"),
        .product(name: "ReactAppHeaders", package: "React-GeneratedCode"),
      ],
      path: "ios/TurboModule",
      publicHeadersPath: "include",
      cxxSettings: [
        .define("APPDUCT_ENABLED", enabledCondition),
        // React's prebuilt frameworks are built with these; Objective-C++ that includes React
        // headers has to match or the link fails in Release.
        .define("DEBUG", .when(configuration: .debug)),
        .define("NDEBUG", .when(configuration: .release)),
      ]
    ),
    // The vendored native core (ios/Core, copied from packages/native by
    // scripts/sync-native-core.mjs) and the Swift side of the bridge.
    .target(
      name: "AppductSwift",
      dependencies: ["Appduct"],
      path: "ios",
      // Everything else under ios/ is Swift, the same set the podspec's `ios/*.swift` and
      // `ios/Core/**/*.swift` globs pick up, so a new file there builds under both.
      exclude: ["TurboModule"],
      swiftSettings: [
        .define("APPDUCT_ENABLED", enabledCondition),
        // Same strictness as the podspec's `-strict-concurrency=complete`.
        .enableExperimentalFeature("StrictConcurrency"),
      ]
    ),
  ],
  swiftLanguageModes: [.v5],
  cxxLanguageStandard: .cxx20
)
