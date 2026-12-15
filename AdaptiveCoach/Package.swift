// swift-tools-version:5.9
// Paquet utilisé UNIQUEMENT pour tester le moteur (Shared/Core) hors Xcode : `swift test`.
// L'application, elle, compile ces mêmes fichiers directement dans ses cibles (AdaptiveCoach.xcodeproj).
import PackageDescription

let package = Package(
    name: "AdaptiveCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "AdaptiveCore", targets: ["AdaptiveCore"])],
    targets: [
        .target(name: "AdaptiveCore", path: "Shared/Core"),
        .testTarget(name: "AdaptiveCoreTests", dependencies: ["AdaptiveCore"], path: "Tests/CoreTests"),
    ]
)
