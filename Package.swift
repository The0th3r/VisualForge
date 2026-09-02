// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "VisualForge",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "VisualForge", targets: ["VisualForge"])
    ],
    targets: [
        .executableTarget(
            name: "VisualForge",
            resources: [
                .process("Resources")
            ]
        )
    ]
)
