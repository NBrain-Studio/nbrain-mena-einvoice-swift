// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NBrainMenaEInvoice",
    platforms: [
        .iOS(.v15),
        .macOS(.v13),
        .watchOS(.v9),
        .tvOS(.v15)
    ],
    products: [
        .library(name: "NBrainMenaEInvoice", targets: ["NBrainMenaEInvoice"])
    ],
    targets: [
        .target(name: "NBrainMenaEInvoice"),
        .testTarget(name: "NBrainMenaEInvoiceTests", dependencies: ["NBrainMenaEInvoice"])
    ]
)
