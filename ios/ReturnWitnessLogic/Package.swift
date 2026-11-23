// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "ReturnWitnessLogic",
  platforms: [.iOS("26.0"), .macOS("26.0")],
  products: [.library(name: "ReturnWitnessLogic", targets: ["ReturnWitnessLogic"])],
  targets: [
    .target(name: "ReturnWitnessLogic"),
    .testTarget(name: "ReturnWitnessLogicTests", dependencies: ["ReturnWitnessLogic"]),
  ]
)
