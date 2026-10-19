// swift-tools-version:5.9
import PackageDescription

// The core library and tests build on Linux and macOS.
// The menu bar app target is added only when the package is evaluated on macOS,
// because it imports AppKit, SwiftUI, Carbon, and ApplicationServices.

var products: [Product] = [
    .library(name: "ActiveClipboardCore", targets: ["ActiveClipboardCore"]),
    .library(name: "ActiveClipboardSnippetsKit", targets: ["ActiveClipboardSnippetsKit"]),
]

var targets: [Target] = [
    .target(name: "ActiveClipboardCore"),
    .target(
        name: "ActiveClipboardSnippetsKit",
        dependencies: ["ActiveClipboardCore"],
        path: "mobile/ios/SnippetsKit"
    ),
    .testTarget(
        name: "ActiveClipboardCoreTests",
        dependencies: ["ActiveClipboardCore"]
    ),
    .testTarget(
        name: "ActiveClipboardSnippetsKitTests",
        dependencies: ["ActiveClipboardSnippetsKit"],
        path: "mobile/ios/SnippetsKitTests"
    ),
]

#if os(macOS)
products.append(.executable(name: "ActiveClipboard", targets: ["ActiveClipboardApp"]))
targets.append(
    .executableTarget(
        name: "ActiveClipboardApp",
        dependencies: ["ActiveClipboardCore"]
    )
)
#endif

let package = Package(
    name: "ActiveClipboard",
    platforms: [
        .macOS(.v14),
        .iOS(.v16),
    ],
    products: products,
    targets: targets
)
