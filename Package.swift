// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Slappy",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Slappy", targets: ["Slappy"])
    ],
    targets: [
        .executableTarget(
            name: "Slappy",
            path: "Sources/Slappy"
        )
    ]
)
