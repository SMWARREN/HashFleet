// swift-tools-version: 6.0
import Foundation
import PackageDescription

// Keep desktop compatibility and its native dependencies out of the ordinary CLI build.
#if os(Windows) || os(macOS)
let desktopEnabled = ProcessInfo.processInfo.environment["HASHFLEET_DESKTOP_CHECKPOINT"] == "1"
#endif
let grdb: Target.Dependency = .product(name: "GRDB", package: "GRDB.swift")

#if os(Windows)
// The CLI uses live snapshots, not the desktop GRDB history or Watch targets.
let dependencies: [Package.Dependency] = desktopEnabled ? [
    .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1")
] : []
let platformProducts: [Product] = []
let platformTargets: [Target] = []
let coreTestDependencies: [Target.Dependency] = ["HashFleetCore"] + (desktopEnabled ? [
    .product(name: "GRDBSQLite", package: "GRDB.swift")
] : [])
let core: Target = .target(
    name: "HashFleetCore",
    dependencies: desktopEnabled ? [grdb] : [],
    // Scheduled background checks use Foundation's Apple-only URLSession.AsyncBytes.
    exclude: ["FleetScheduledCheckReader.swift"] + (desktopEnabled ? [] : ["Database"]),
    linkerSettings: [.linkedLibrary("bcrypt"), .linkedLibrary("iphlpapi")]
)
let coreTestExclusions = [
    "DatabaseMaintenanceCoverageTests.swift",
    "FleetScheduledCheckTests.swift",
    "IdentityMergeBoundaryTests.swift",
    "IdentityMergeTests.swift",
    "Phase2IntegrationValidationTests.swift",
    "StartupCleanupCheckedTests.swift",
    "TelemetryClearOrderingTests.swift",
    "TelemetryEnergyAndStatusServiceTests.swift"
] + (desktopEnabled ? [] : [
    "TelemetryDatabasePersistenceTests.swift",
    "TelemetryInitializationTests.swift",
    "TelemetryPoolTests.swift"
])
#else
let dependencies: [Package.Dependency] = [
    .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0")
]
let platformProducts: [Product] = [.library(name: "HashFleetWatchCore", targets: ["HashFleetWatchCore"])]
let platformTargets: [Target] = [
    // The Watch reads HTTP snapshots without the desktop database or WebSocket stack.
    .target(name: "HashFleetWatchCore"),
    .testTarget(name: "HashFleetWatchCoreTests", dependencies: ["HashFleetWatchCore"])
]
let core: Target = .target(name: "HashFleetCore", dependencies: [grdb])
let coreTestDependencies: [Target.Dependency] = ["HashFleetCore"]
let coreTestExclusions: [String] = []
#endif

#if os(Windows) || os(macOS)
var desktopDependencies: [Package.Dependency] = []
var desktopTargets: [Target] = []
var desktopProducts: [Product] = []
if desktopEnabled {
    desktopDependencies.append(.package(url: "https://github.com/stackotter/swift-cross-ui.git", exact: "0.11.0"))
    var desktopImports: [Target.Dependency] = [
        "HashFleetCore", grdb, .product(name: "SwiftCrossUI", package: "swift-cross-ui")
    ]
    #if os(Windows)
    desktopDependencies.append(.package(url: "https://github.com/moreSwift/swift-winui.git", exact: "0.2.2"))
    desktopImports += [
        "HashFleetWindowsFileDialog",
        .product(name: "WinUIBackend", package: "swift-cross-ui"),
        .product(name: "WinUI", package: "swift-winui"),
        .product(name: "WinAppSDK", package: "swift-winui"),
        .product(name: "UWP", package: "swift-winui"),
        .product(name: "WindowsFoundation", package: "swift-winui")
    ]
    desktopTargets.append(.target(
        name: "HashFleetWindowsFileDialog",
        linkerSettings: [.linkedLibrary("ole32"), .linkedLibrary("uuid"), .linkedLibrary("user32")]
    ))
    let desktopLinkerSettings: [LinkerSetting] = [.linkedLibrary("advapi32")]
    #else
    // Compile the adapter branch on Mac without replacing the production SwiftUI backend.
    desktopImports.append(.product(name: "AppKitBackend", package: "swift-cross-ui"))
    let desktopLinkerSettings: [LinkerSetting] = []
    #endif
    // The adapter uses one original store and desktop source set on both hosts.
    let desktopSources = [
        "App/DesktopShared",
        "App/Design/CadenceAccumulator.swift",
        "App/Design/FleetAdaptiveLayout.swift",
        "App/Design/FleetDeviceCopy.swift",
        "App/Design/FleetHaptics.swift",
        "App/Design/FleetHeaderArtwork.swift",
        "App/Design/FleetPerformanceMonitor.swift",
        "App/Design/FleetPerformanceSettingsView.swift",
        "App/Design/FleetSettingsControls.swift",
        "App/Design/FleetSettingsList.swift",
        "App/Design/FleetSettingsSection.swift",
        "App/Design/FleetSensitiveValue.swift",
        "App/Design/MiningDifficultyFormat.swift",
        "App/Features/About/AboutView.swift",
        "App/Features/About/DeveloperSupportView.swift",
        "App/Features/Achievements/MiningAchievementsView.swift",
        "App/Features/Backup/FleetBackupCodec.swift",
        "App/Features/Backup/FleetBackupModels.swift",
        "App/Features/Backup/FleetBackupReviewSheets.swift",
        "App/Features/Backup/FleetBackupStoreIntegration.swift",
        "App/Features/Backup/FleetBackupView+Page.swift",
        "App/Features/Backup/FleetBackupView.swift",
        "App/Features/Dashboard/AddMinerDesktopControls.swift",
        "App/Features/Dashboard/AddMinerEndpointValidation.swift",
        "App/Features/Dashboard/AddMinerIntro.swift",
        "App/Features/Dashboard/AddMinerMultiSelection.swift",
        "App/Features/Dashboard/AddMinerScanRadar.swift",
        "App/Features/Dashboard/AddMinerView.swift",
        "App/Features/Dashboard/AddMinerView+Discovery.swift",
        "App/Features/Dashboard/AddMinerView+ManualInput.swift",
        "App/Features/Dashboard/DashboardView+MinerSection.swift",
        "App/Features/Dashboard/DashboardView.swift",
        "App/Features/Dashboard/DashboardView+Demo.swift",
        "App/Features/Dashboard/DashboardView+FleetTools.swift",
        "App/Features/Dashboard/DashboardView+MinerCards.swift",
        "App/Features/Dashboard/DashboardView+MinerDisplay.swift",
        "App/Features/Dashboard/DashboardView+Routing.swift",
        "App/Features/Dashboard/DashboardView+Sections.swift",
        "App/Features/Dashboard/DashboardView+WideLayout.swift",
        "App/Features/Dashboard/FleetActivityPopup.swift",
        "App/Features/Dashboard/FleetActivityPresentation.swift",
        "App/Features/Dashboard/FleetBestShareCard.swift",
        "App/Features/Dashboard/FleetChainCard+Rows.swift",
        "App/Features/Dashboard/FleetChainCard.swift",
        "App/Features/Dashboard/FleetChainCard+NetworkData.swift",
        "App/Features/Dashboard/FleetChainModels.swift",
        "App/Features/Dashboard/FleetDashboardWelcome.swift",
        "App/Features/Dashboard/FleetHistoryCard+EmptyWindow.swift",
        "App/Features/Dashboard/FleetHistoryCard.swift",
        "App/Features/Dashboard/FleetHistoryCard+Chart.swift",
        "App/Features/Dashboard/FleetHistoryCard+Display.swift",
        "App/Features/Dashboard/FleetHistoryCard+Header.swift",
        "App/Features/Dashboard/FleetHistoryCard+Legend.swift",
        "App/Features/Dashboard/FleetHistoryCard+MetricControls.swift",
        "App/Features/Dashboard/FleetHistoryDatabaseLoading.swift",
        "App/Features/Dashboard/FleetHistoryDisplayCache.swift",
        "App/Features/Dashboard/FleetHistoryOptionsSheet.swift",
        "App/Features/Dashboard/FleetMilestonesCard.swift",
        "App/Features/Dashboard/FleetOnboardingView.swift",
        "App/Features/Dashboard/FleetOverviewPrimitives.swift",
        "App/Features/Dashboard/FleetPoolsCard.swift",
        "App/Features/Dashboard/FleetPoolsCard+Stats.swift",
        "App/Features/Dashboard/FleetSoloOddsAssumptionsSheet.swift",
        "App/Features/Dashboard/FleetSplitView+DesktopPages.swift",
        "App/Features/Dashboard/FleetSplitView+DesktopWorkspace.swift",
        "App/Features/Dashboard/FleetSplitView+Routes.swift",
        "App/Features/Dashboard/FleetSplitView.swift",
        "App/Features/Dashboard/FleetWelcomeHardwareGuide.swift",
        "App/Features/Dashboard/FleetWelcomeHero.swift",
        "App/Features/Dashboard/MinerNoticeSnoozeStore.swift",
        "App/Features/Dashboard/MinerDiscovery.swift",
        "App/Features/Energy/FleetDailyEnergy.swift",
        "App/Features/Energy/FleetEnergyEstimate.swift",
        "App/Features/Energy/FleetEnergyHistoryChart.swift",
        "App/Features/Energy/FleetEnergyHistorySection.swift",
        "App/Features/Energy/FleetEnergyView.swift",
        "App/Features/Miner/FirmwareTelemetryHistory.swift",
        "App/Features/Miner/FirmwareTelemetrySparkline.swift",
        "App/Features/Miner/FirmwareTelemetryView.swift",
        "App/Features/Miner/MinerActivePool.swift",
        "App/Features/Miner/MinerAvalonControlsPage.swift",
        "App/Features/Miner/MinerCompatibilityView+ProbeStatus.swift",
        "App/Features/Miner/MinerCompatibilityView+Results.swift",
        "App/Features/Miner/MinerCompatibilityView.swift",
        "App/Features/Miner/MinerControlsCard.swift",
        "App/Features/Miner/MinerCoolingOverview.swift",
        "App/Features/Miner/MinerDetailView+DesktopLinks.swift",
        "App/Features/Miner/MinerDetailView+ManagementSheets.swift",
        "App/Features/Miner/MinerDiagnosticsView+Connection.swift",
        "App/Features/Miner/MinerEndpointCatalogView+ReadPage.swift",
        "App/Features/Miner/MinerFirmwareExtrasPage.swift",
        "App/Features/Miner/MinerDetailReadOnlySections.swift",
        "App/Features/Miner/MinerDetailView+Freshness.swift",
        "App/Features/Miner/MinerDetailView+Metrics.swift",
        "App/Features/Miner/MinerDetailView+Sections.swift",
        "App/Features/Miner/MinerDetailView+Supporting.swift",
        "App/Features/Miner/MinerDetailView+Telemetry.swift",
        "App/Features/Miner/MinerDetailView.swift",
        "App/Features/Miner/MinerDiagnosticsModel+Formatting.swift",
        "App/Features/Miner/MinerDiagnosticsModel+Insights.swift",
        "App/Features/Miner/MinerDiagnosticsModel+Parsing.swift",
        "App/Features/Miner/MinerDiagnosticsModel.swift",
        "App/Features/Miner/MinerDiagnosticsView+Sections.swift",
        "App/Features/Miner/MinerDiagnosticsView.swift",
        "App/Features/Miner/MinerEndpointCatalogView.swift",
        "App/Features/Miner/MinerEndpointView+APIPreflight.swift",
        "App/Features/Miner/MinerEndpointView+ASICConfiguration.swift",
        "App/Features/Miner/MinerEndpointView+DashboardStatistics.swift",
        "App/Features/Miner/MinerEndpointView+ReadTheme.swift",
        "App/Features/Miner/MinerEndpointView+Scoreboard.swift",
        "App/Features/Miner/MinerEndpointView+SystemInfo.swift",
        "App/Features/Miner/MinerEssentialsPoolsDraft.swift",
        "App/Features/Miner/MinerEssentialsPoolsView.swift",
        "App/Features/Miner/MinerFirmwareTelemetryPage.swift",
        "App/Features/Miner/MinerHarloToolsPage.swift",
        "App/Features/Miner/MinerPoolsOverview.swift",
        "App/Features/Miner/MinerSettingsView+CompactHub.swift",
        "App/Features/Miner/MinerSettingsView+FirmwareUpdates.swift",
        "App/Features/Miner/MinerSettingsView+Pages.swift",
        "App/Features/Miner/MinerTuningApplyService.swift",
        "App/Features/Miner/MinerTuningApplySheet.swift",
        "App/Features/Miner/MinerTuningControlMode.swift",
        "App/Features/Miner/MinerTuningDraft.swift",
        "App/Features/Miner/MinerTuningEasyControls.swift",
        "App/Features/Miner/MinerTuningEasyField.swift",
        "App/Features/Miner/MinerTuningEasyInputState.swift",
        "App/Features/Miner/MinerTuningPreviewDraft.swift",
        "App/Features/Miner/MinerTuningReview.swift",
        "App/Features/Miner/MinerTuningSessionView+AdvancedReadings.swift",
        "App/Features/Miner/MinerTuningSessionView+Formatting.swift",
        "App/Features/Miner/MinerTuningSessionView+Session.swift",
        "App/Features/Miner/MinerTuningSessionView.swift",
        "App/Features/Miner/MiningSetupCatalog.swift",
        "App/Features/Miner/SoloPoolPreset.swift",
        "App/Features/Miner/XMRigControlView+Commands.swift",
        "App/Features/Miner/XMRigControlView.swift",
        "App/Features/Network/CKPoolLookupView+Result.swift",
        "App/Features/Network/CKPoolLookupView.swift",
        "App/Features/Network/InsightsComponents.swift",
        "App/Features/Network/NetworkInsightsView+BitcoinCards.swift",
        "App/Features/Network/NetworkInsightsView+Cards.swift",
        "App/Features/Network/NetworkInsightsView+Desktop.swift",
        "App/Features/Network/NetworkInsightsView+Introduction.swift",
        "App/Features/Network/NetworkInsightsView+Sections.swift",
        "App/Features/Network/NetworkInsightsView+SoloOutcomes.swift",
        "App/Features/Network/NetworkInsightsView.swift",
        "App/Features/Network/PoolShareHistory.swift",
        "App/Features/Network/PoolStatsHubView+Content.swift",
        "App/Features/Network/PoolStatsHubView+Stats.swift",
        "App/Features/Network/PoolStatsHubView.swift",
        "App/Features/Reports/FleetReportCSV.swift",
        "App/Features/Reports/FleetReportCapture.swift",
        "App/Features/Reports/FleetReportDesktopControls.swift",
        "App/Features/Reports/FleetReportFileExport.swift",
        "App/Features/Reports/FleetReportMinerPreview.swift",
        "App/Features/Reports/FleetReportPDF.swift",
        "App/Features/Reports/FleetReportPortablePDF.swift",
        "App/Features/Reports/FleetReportSnapshot.swift",
        "App/Features/Reports/FleetReportTemporaryFile.swift",
        "App/Features/Reports/FleetReportView+Export.swift",
        "App/Features/Reports/FleetReportView+Sections.swift",
        "App/Features/Reports/FleetReportView.swift",
        "App/Features/Settings/FleetMinerAlertComponents.swift",
        "App/Features/Settings/FleetPowerAlertsView.swift",
        "App/Features/Settings/FleetPreferencesView.swift",
        "App/Features/Settings/FleetTemperatureAlertsView.swift",
        "App/Features/Settings/MinerPowerAlertSettingsModel.swift",
        "App/Features/Settings/MinerPowerAlertSettingsView.swift",
        "App/Features/Settings/MinerTemperatureAlertSettingsModel.swift",
        "App/Features/Settings/MinerTemperatureAlertSettingsView.swift",
        "App/Features/Settings/MonitoringSettingsView+Sections.swift",
        "App/Features/Settings/MonitoringSettingsView.swift",
        "App/Features/Settings/FleetNotificationSettingsView.swift",
        "App/Features/Tour/FleetGuidedDemoSandbox.swift",
        "App/Features/Tour/FleetGuidedDemoSteps.swift",
        "App/Features/Tour/FleetGuidedSpotlight.swift",
        "App/Features/Tour/FleetTourView.swift",
        "App/Store/ConnectedPoolsStore+Fetching.swift",
        "App/Store/ConnectedPoolsStore+Models.swift",
        "App/Store/ConnectedPoolsStore.swift",
        "App/Store/DemoFleet+PoolIcons.swift",
        "App/Store/FleetHardwareControlGate.swift",
        "App/Store/FleetNotificationDelivery.swift",
        "App/Store/FleetNotificationEvent.swift",
        "App/Store/FleetPowerAlertPreferences.swift",
        "App/Store/FleetStore.swift",
        "App/Store/FleetTelemetryBatchFetcher.swift",
        "App/Store/FleetStore+Devices.swift",
        "App/Store/FleetStore+Evaluation.swift",
        "App/Store/FleetStore+Firmware.swift",
        "App/Store/FleetStore+Monitoring.swift",
        "App/Store/FleetStore+Persistence.swift",
        "App/Store/FleetTemperatureAlertPreferences.swift",
        "App/Store/MinerCapabilitiesStore.swift",
        "App/Store/MinerCapabilityPresentation.swift",
        "App/Store/MinerCoolingComparison.swift",
        "App/Store/MinerCredentialStore.swift",
        "App/Store/MinerDisplayName.swift",
        "App/Store/MinerFirmwareFamily.swift",
        "App/Store/MinerSnapshotCacheEntry.swift",
        "App/Store/MinerTelemetryEvents.swift",
        "App/Store/MinerWriteAvailability.swift",
        "App/Store/MiningInsightsStore.swift",
        "Shared/FleetGlance.swift"
    ]
    // Bundle the original artwork from its checked-in paths. `.copy` keeps the exact bytes.
    let desktopResourcePaths = [
        "App/Resources/Assets.xcassets/BitsySleepy.imageset/BitsySleepy.png",
        "App/Resources/Assets.xcassets/BitsyThinking.imageset/BitsyThinking.png",
        "App/Resources/Assets.xcassets/BitsyWave.imageset/BitsyWave.png",
        "App/Resources/Assets.xcassets/MinerCoolingArt.imageset/MinerCoolingArt.png",
        "App/Resources/Assets.xcassets/CoinBitcoin.imageset/coin-bitcoin.png",
        "App/Resources/Assets.xcassets/CoinBitcoinCash.imageset/coin-bitcoin-cash.png",
        "App/Resources/Assets.xcassets/CoinBitcoinCashII.imageset/coin-bitcoin-cash-ii.png",
        "App/Resources/Assets.xcassets/CoinBitcoinII.imageset/coin-bitcoin-ii.png",
        "App/Resources/Assets.xcassets/CoinDigiByte.imageset/coin-digibyte.png",
        "App/Resources/Assets.xcassets/CoinECash.imageset/coin-ecash.png",
        "App/Resources/Assets.xcassets/FleetClusterArt.imageset/FleetClusterArt.png",
        "App/Resources/Assets.xcassets/FleetClusterArtLoopGIF.dataset/FleetClusterArtLoopGIF.gif",
        "App/Resources/Assets.xcassets/FleetEnergyArt.imageset/FleetEnergyArt.png",
        "App/Resources/Assets.xcassets/HashFleetBrand.imageset/HashFleetBrand.png",
        "App/Resources/Assets.xcassets/HashFleetBrand.imageset/HashFleetBrandOnDark.png",
        "App/Resources/Assets.xcassets/HashFleetHeader.imageset/HeaderDark.png",
        "App/Resources/Assets.xcassets/HashFleetHeader.imageset/HeaderLight.png",
        "App/Resources/Assets.xcassets/HashFleetLaunch.imageset/LaunchMinerTransparentDark.png",
        "App/Resources/Assets.xcassets/HashFleetLaunch.imageset/LaunchMinerTransparentLight.png"
    ]
    // Paths the target handles as either compiled sources or bundled resources. The exclusion
    // walker must know about both so a declared resource is never also excluded.
    let desktopHandled = desktopSources + desktopResourcePaths
    // Keep the source allowlist explicit. Only walk its ancestor directories to exclude
    // unhandled inputs, so a full checkout and a source-only stage use the same sources.
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    func unhandledInputs(in directory: String = "") -> [String] {
        let url = directory.isEmpty ? root : root.appendingPathComponent(directory, isDirectory: true)
        let children = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        return children.sorted().flatMap { name -> [String] in
            guard !name.hasPrefix(".") else { return [] }
            let path = directory.isEmpty ? name : "\(directory)/\(name)"
            if desktopHandled.contains(path) { return [] }
            if desktopHandled.contains(where: { $0.hasPrefix(path + "/") }) {
                return unhandledInputs(in: path)
            }
            return [path]
        }
    }
    let desktopExclusions = unhandledInputs()
    desktopProducts.append(.library(name: "HashFleetDesktopCompatibility", targets: ["HashFleetDesktopCompatibility"]))
    desktopTargets.append(.target(
        name: "HashFleetDesktopCompatibility", dependencies: desktopImports, path: ".",
        exclude: desktopExclusions, sources: desktopSources,
        resources: desktopResourcePaths.map { .copy($0) },
        swiftSettings: [.define("HASHFLEET_DESKTOP_ADAPTER")], linkerSettings: desktopLinkerSettings
    ))
    desktopTargets.append(.testTarget(
        name: "HashFleetDesktopCheckpointTests", dependencies: desktopImports + ["HashFleetDesktopCompatibility"]
    ))
    #if os(Windows)
    desktopProducts.append(.executable(name: "hashfleet-windows", targets: ["HashFleetWindows"]))
    desktopTargets.append(.executableTarget(
        name: "HashFleetWindows", dependencies: [
            "HashFleetDesktopCompatibility",
            .product(name: "SwiftCrossUI", package: "swift-cross-ui"),
            .product(name: "WinUIBackend", package: "swift-cross-ui")
        ],
        // Reserve virtual stack space for WinUI's synchronous layout of the shared view graph.
        // Leave the initial PE commit at its default and keep this out of the CLI target.
        linkerSettings: [.unsafeFlags(["-Xlinker", "/STACK:8388608"], .when(platforms: [.windows]))]
    ))
    #endif
}
#else
let desktopDependencies: [Package.Dependency] = []
let desktopTargets: [Target] = []
let desktopProducts: [Product] = []
#endif

let package = Package(
    name: "HashFleetCore",
    platforms: [.iOS(.v17), .macOS(.v14), .watchOS("26.5")],
    products: [
        .library(name: "HashFleetCore", targets: ["HashFleetCore"]),
        .executable(name: "hashfleet", targets: ["hashfleet"])
    ] + platformProducts + desktopProducts,
    dependencies: dependencies + desktopDependencies,
    targets: [
        core,
        .executableTarget(name: "hashfleet", dependencies: ["HashFleetCore"]),
        .testTarget(name: "HashFleetCoreTests", dependencies: coreTestDependencies, exclude: coreTestExclusions),
        .testTarget(name: "HashFleetCLITests", dependencies: ["hashfleet", "HashFleetCore"])
    ] + platformTargets + desktopTargets
)
