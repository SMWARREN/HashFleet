// swift-tools-version: 6.0
import PackageDescription

var package = Package(
    name: "HashFleetWindowsCheckpoint",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "hashfleet-report", targets: ["ReportCLI"])],
    targets: [
        .target(name: "WindowsDiscovery", linkerSettings: [.linkedLibrary("Iphlpapi", .when(platforms: [.windows]))]),
        .testTarget(name: "WindowsDiscoveryTests", dependencies: ["WindowsDiscovery"]),
        .target(name: "HashFleetCore"),
        .target(name: "ReportCore", dependencies: ["HashFleetCore"]),
        .testTarget(name: "ReportTests", dependencies: ["ReportCore"]),
        .executableTarget(name: "ReportCLI", dependencies: ["ReportCore"])
    ],
    swiftLanguageModes: [.v5]
)

#if os(Windows)
package.dependencies.append(.package(url: "https://github.com/moreSwift/swift-winui",
                                     revision: "c4f1cb75c02f4a4fdefcef2e5c5c4388c7cf9389"))
let native: [Target.Dependency] = ["WinUI", "UWP", "WindowsFoundation", "WinAppSDK"].map {
    .product(name: $0, package: "swift-winui")
}
package.targets.append(.target(name: "SwiftUI", dependencies: native))
// Use a GUI subsystem with Swift's normal C entry point. Only the CLI should own a console.
package.targets.append(.executableTarget(
    name: "ReportDesktop", dependencies: native + ["SwiftUI", "ReportCore", "HashFleetCore"],
    resources: [.copy("FleetClusterArt.png")],
    linkerSettings: [.unsafeFlags(["-Xlinker", "/SUBSYSTEM:WINDOWS", "-Xlinker", "/ENTRY:mainCRTStartup"])]
))
package.products.append(.executable(name: "hashfleet-windows", targets: ["ReportDesktop"]))
#endif
