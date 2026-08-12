// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Sentalong",
    platforms: [
        .iOS(.v13),
        .macOS(.v10_15),
    ],
    products: [
        .library(name: "Sentalong", targets: ["Sentalong"])
    ],
    targets: [
        .target(name: "Sentalong"),
        .testTarget(name: "SentalongTests", dependencies: ["Sentalong"]),
    ]
)
