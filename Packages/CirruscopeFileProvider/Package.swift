// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "CirruscopeFileProvider",
    products: [
        .library(
            name: "CirruscopeFileProvider",
            targets: ["CirruscopeFileProvider"]
        ),
    ],
    targets: [
        .target(
            name: "CirruscopeFileProvider",
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .testTarget(
            name: "CirruscopeFileProviderTests",
            dependencies: ["CirruscopeFileProvider"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
    ]
)
