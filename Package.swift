// swift-tools-version: 6.1
import PackageDescription

let package = Package(
  name: "DesignSpec",
  platforms: [.macOS(.v14)],
  products: [
    .executable(name: "DesignSpec", targets: ["DesignSpec"]),
    .executable(name: "designspec-mcp", targets: ["DesignSpecMCP"]),
  ],
  dependencies: [
    .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", exact: "0.12.1")
  ],
  targets: [
    .target(name: "DesignLibrary", resources: [.copy("Seed")]),
    .executableTarget(name: "DesignSpec", dependencies: ["DesignLibrary"]),
    .executableTarget(
      name: "DesignSpecMCP",
      dependencies: ["DesignLibrary", .product(name: "MCP", package: "swift-sdk")]),
    .testTarget(name: "DesignLibraryTests", dependencies: ["DesignLibrary"]),
  ]
)
