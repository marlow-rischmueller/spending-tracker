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
            dependencies: ["AusgabenDomain", "AusgabenTestunterstuetzung"],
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
            dependencies: ["AusgabenPersistenz", "AusgabenDomain", "AusgabenTestunterstuetzung"],
            resources: [
                .copy("Fixtures")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        // Nicht in `products:` gelistet (Opus-Review-Befund I-11, P9): Enthält
        // `ReferenzbestandGenerator`, der ausschließlich für die K14-Testsuiten gebraucht wird. Ein
        // Ordner-Move allein hätte SwiftPM-Targetgrenzen nicht verändert – nur ein eigenes,
        // undeklariertes Target stellt sicher, dass der Generator nicht ins Auslieferungsprodukt
        // `AusgabenDomain` gelinkt wird. Nur die beiden Test-Targets hängen davon ab.
        .target(
            name: "AusgabenTestunterstuetzung",
            dependencies: ["AusgabenDomain"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
    ]
)
