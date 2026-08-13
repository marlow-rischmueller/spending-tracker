// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Ausgaben",
    platforms: [
        .iOS(.v18),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "AusgabenDomain",
            targets: ["AusgabenDomain"]
        ),
        .library(
            name: "AusgabenPersistenz",
            targets: ["AusgabenPersistenz"]
        ),
    ],
    targets: [
        .target(
            name: "AusgabenDomain",
            dependencies: [],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "AusgabenDomainTests",
            dependencies: ["AusgabenDomain"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .target(
            name: "AusgabenPersistenz",
            dependencies: ["AusgabenDomain"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "AusgabenPersistenzTests",
            dependencies: ["AusgabenPersistenz", "AusgabenDomain"],
            resources: [
                .copy("Fixtures")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
    ]
)
