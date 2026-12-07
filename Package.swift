// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "FilterCheck",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "FilterCheck", targets: ["FilterCheck"])
    ],
    targets: [
        .target(
            name: "FilterCheckCore",
            path: "Sources/FilterCheckCore"
        ),
        .executableTarget(
            name: "FilterCheck",
            dependencies: ["FilterCheckCore"],
            path: "Sources/FilterCheck"
        ),
        .testTarget(
            name: "FilterCheckTests",
            dependencies: ["FilterCheckCore"],
            path: "Tests/FilterCheckTests"
        )
    ]
)
