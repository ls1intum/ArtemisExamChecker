// swift-tools-version: 6.4.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "ArtemisExamCheckKit",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v26)
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "ArtemisExamCheckKit",
            targets: ["ArtemisExamCheckKit"])
    ],
    dependencies: [
        .package(url: "https://github.com/ls1intum/artemis-ios-core-modules", from: "26.2.1")
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "ArtemisExamCheckKit",
            dependencies: [
                .product(name: "Account", package: "artemis-ios-core-modules"),
                .product(name: "APIClient", package: "artemis-ios-core-modules"),
                .product(name: "Common", package: "artemis-ios-core-modules"),
                .product(name: "DesignLibrary", package: "artemis-ios-core-modules"),
                .product(name: "Login", package: "artemis-ios-core-modules"),
                .product(name: "SharedModels", package: "artemis-ios-core-modules"),
                .product(name: "UserStore", package: "artemis-ios-core-modules")
            ],
            resources: [
                // The String Catalog with all texts of the app. Xcode generates the symbols for its keys.
                .process("Resources")
            ]),
        .testTarget(
            name: "ArtemisExamCheckKitTests",
            dependencies: [
                "ArtemisExamCheckKit",
                .product(name: "APIClient", package: "artemis-ios-core-modules"),
                .product(name: "Common", package: "artemis-ios-core-modules")
            ])
    ],
    swiftLanguageModes: [.v6]
)

// The features that Swift 7 turns on by default. Every target opts in, so new code gets the safer behavior.
let upcomingFeatures: [SwiftSetting] = [
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("ImmutableWeakCaptures")
]

for target in package.targets {
    target.swiftSettings = (target.swiftSettings ?? []) + upcomingFeatures
}
