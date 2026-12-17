// swift-tools-version: 6.0
import PackageDescription

// React Native links this package into the app at
// build/generated/autolinking/libs/CaretOverlay, and the paths below start there.
let reactPackages: [Package.Dependency] = [
    .package(name: "ReactNative", path: "../../../../xcframeworks"),
    .package(name: "React-GeneratedCode", path: "../../../ios"),
]

let reactHeaders: [Target.Dependency] = [
    .product(name: "ReactHeaders", package: "ReactNative"),
    .product(name: "ReactNativeHeaders", package: "ReactNative"),
    .product(name: "ReactNativeDependenciesHeaders", package: "ReactNative"),
    .product(name: "ReactAppHeaders", package: "React-GeneratedCode"),
]

let reactCxxSettings: [CXXSetting] = [
    .define("FOLLY_CFG_NO_COROUTINES", to: "1"),
    .define("FOLLY_HAVE_CLOCK_GETTIME", to: "1"),
    .define("RCT_NEW_ARCH_ENABLED", to: "1"),
    .define("DEBUG", .when(configuration: .debug)),
    .define("NDEBUG", .when(configuration: .release)),
]

let package = Package(
    name: "CaretOverlay",
    platforms: [.iOS("15.1")],
    products: [
        .library(name: "CaretOverlay", targets: ["CaretOverlay"]),
    ],
    dependencies: reactPackages,
    targets: [
        .target(
            name: "CaretOverlay",
            dependencies: reactHeaders,
            path: ".",
            sources: ["ios"],
            publicHeadersPath: "ios",
            cxxSettings: reactCxxSettings
        ),
    ],
    cxxLanguageStandard: .cxx20
)
