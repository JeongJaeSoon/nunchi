// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Nunchi",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Nunchi", path: "Sources/Nunchi")]
)
