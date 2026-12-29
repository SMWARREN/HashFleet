#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore
import SwiftCrossUI
#if os(Windows)
import UWP
import WinUI
import WinUIBackend
#endif

package enum DesktopWorkspaceLaunch: Equatable {
    case preview, workspace, addMinerFixture, selectedMinerFixture, welcomeFixture, readingsFixture, fileWorkflowsFixture
    case originalMinerLab

    package var windowTitle: String {
        switch self {
        case .preview, .workspace: "Hash Fleet"
        case .addMinerFixture: "Hash Fleet (Add Miner fixture)"
        case .selectedMinerFixture: "Hash Fleet (Selected miner fixture)"
        case .welcomeFixture: "Hash Fleet (Welcome fixture)"
        case .readingsFixture: "Hash Fleet (Readings fixture)"
        case .fileWorkflowsFixture: "Hash Fleet (File workflows fixture)"
        case .originalMinerLab: "Hash Fleet (Original miner lab)"
        }
    }

    package init(arguments: [String]) {
        #if DEBUG
        self = Self.resolve(arguments, supportsFixture: true)
        #else
        self = Self.resolve(arguments, supportsFixture: false)
        #endif
    }

    static func resolve(_ arguments: [String], supportsFixture: Bool) -> Self {
        let fixtureFlags: [String: Self] = [
            "--acceptance-add-miner": .addMinerFixture,
            "--acceptance-selected-miner": .selectedMinerFixture,
            "--acceptance-remaining-screens=welcome": .welcomeFixture,
            "--acceptance-remaining-screens=readings": .readingsFixture,
            "--acceptance-remaining-screens=files": .fileWorkflowsFixture,
            "--acceptance-original-miners": .originalMinerLab
        ]
        let demo = arguments.contains("--demo") || arguments.contains("--pool-icon-demo")
        let workspace = arguments.contains("--workspace")
        if arguments.contains(where: { argument in
            fixtureFlags.keys.contains { argument.hasPrefix($0 + "=") && !fixtureFlags.keys.contains(argument) }
                || argument == "--acceptance-remaining-screens"
                || (argument.hasPrefix("--acceptance-remaining-screens=") && fixtureFlags[argument] == nil)
        }) {
            return .preview
        }
        let fixtures = arguments.compactMap { fixtureFlags[$0] }
        if !fixtures.isEmpty {
            guard fixtures.count == 1, supportsFixture, !demo, !workspace, !arguments.contains("--ui-testing") else {
                return .preview
            }
            return fixtures[0]
        }
        return workspace && !demo ? .workspace : .preview
    }
}

/// An offline launch host, not an alternate workspace. The original split view owns the UI.
public struct DesktopFleetPreview: View {
    @State private var holder = DesktopFleetRuntime.Holder(DesktopFleetRuntime(offline: DesktopDemoResources()))
    private let appearanceOverride: ColorScheme?

    public init(appearanceOverride: ColorScheme? = nil) {
        self.appearanceOverride = appearanceOverride
    }

    public var body: some View {
        DesktopFleetWorkspace(runtime: holder.runtime, appearanceOverride: appearanceOverride)
    }
}

/// The real desktop session uses the same split view as the deterministic offline launch.
public struct DesktopFleetWorkspace: View {
    @State private var holder: DesktopFleetRuntime.Holder
    private var runtime: DesktopFleetRuntime { holder.runtime }
    private let appearanceOverride: ColorScheme?
    private let copyDiagnosticValue: DesktopSensitiveValueWriter?
    @State private var performance: DesktopPerformanceSession.Holder
    @State private var selection: FleetSidebarDestination? = .overview
    #if os(Windows)
    @State private var textScale = 1.0
    @State private var reducedMotion = false
    @State private var settings = PlatformSettings()
    #endif

    public init(appearanceOverride: ColorScheme? = nil) {
        #if os(Windows)
        self.init(runtime: DesktopFleetRuntime(), appearanceOverride: appearanceOverride,
                  copyDiagnosticValue: copyDesktopPrivateText)
        #else
        self.init(runtime: DesktopFleetRuntime(), appearanceOverride: appearanceOverride)
        #endif
    }

    #if DEBUG
    package init?(originalMinerLab environment: [String: String], appearanceOverride: ColorScheme?) {
        guard let lab = DesktopOriginalMinerLab(environment: environment), let runtime = lab.makeRuntime() else {
            return nil
        }
        self.init(runtime: runtime, appearanceOverride: appearanceOverride)
    }

    package init(welcomeAcceptance appearanceOverride: ColorScheme?) {
        self.init(runtime: DesktopFleetRuntime(offline: DesktopDemoResources(welcomeAcceptance: ())),
                  appearanceOverride: appearanceOverride)
    }

    package init(readingsAcceptance appearanceOverride: ColorScheme?) {
        self.init(runtime: DesktopFleetRuntime(offline: DesktopDemoResources(readingsAcceptance: ())),
                  appearanceOverride: appearanceOverride)
    }

    package init(fileWorkflowsAcceptance appearanceOverride: ColorScheme?) {
        let resources: DesktopDemoResources
        if let scope = DesktopFileAcceptanceScope.windowsEnvironment() {
            resources = DesktopDemoResources(fileWorkflows: scope)
        } else {
            resources = DesktopDemoResources()
        }
        self.init(runtime: DesktopFleetRuntime(offline: resources), appearanceOverride: appearanceOverride)
    }

    package init(addMinerAcceptance appearanceOverride: ColorScheme?) {
        self.init(runtime: DesktopFleetRuntime(offline: DesktopDemoResources(addMiner: .acceptance)),
                  appearanceOverride: appearanceOverride)
    }

    package init(selectedMinerAcceptance appearanceOverride: ColorScheme?) {
        let runtime = DesktopFleetRuntime(offline: DesktopDemoResources(selectedMiner: .init()))
        #if os(Windows)
        self.init(runtime: runtime, appearanceOverride: appearanceOverride, copyDiagnosticValue: copyDesktopPrivateText)
        #else
        self.init(runtime: runtime, appearanceOverride: appearanceOverride)
        #endif
    }
    #endif

    init(runtime: DesktopFleetRuntime, appearanceOverride: ColorScheme? = nil,
         performanceMonitor: FleetPerformanceMonitor = .init(),
         copyDiagnosticValue: DesktopSensitiveValueWriter? = nil) {
        _holder = State(wrappedValue: DesktopFleetRuntime.Holder(runtime))
        _performance = State(wrappedValue: .init(session: DesktopPerformanceSession(monitor: performanceMonitor)))
        self.appearanceOverride = appearanceOverride
        #if DEBUG
        if runtime.fixtureReadClient != nil, let copyDiagnosticValue {
            self.copyDiagnosticValue = { value in
                DesktopSelectedMinerFixture.permitsDiagnosticCopy(value) && copyDiagnosticValue(value)
            }
            return
        }
        #endif
        self.copyDiagnosticValue = copyDiagnosticValue
    }

    public var body: some View {
        FleetSplitView(store: runtime.store, insights: runtime.insights, sidebarSelection: $selection,
                       allowsDeviceConnections: runtime.allowsDeviceConnections,
                       allowsLocalChanges: runtime.allowsLocalFixturePreferences ? true : nil,
                       performance: performance.session,
                       copyDiagnosticValue: copyDiagnosticValue, addMinerFixture: runtime.addMinerFixture,
                       fixtureReadClient: runtime.fixtureReadClient,
                       allowsLabRefresh: runtime.isOriginalMinerLab,
                       fileAcceptanceScope: runtime.fileAcceptanceScope)
            .environment(\.desktopExternalActionsEnabled, !runtime.isAcceptanceFixture)
            .preferredColorScheme(appearanceOverride ?? runtime.store.preferences.appearance.colorScheme)
            .onAppear(perform: runtime.start)
            .onDisappear(perform: runtime.stop)
            #if os(Windows)
            .environment(\.desktopTextScale, textScale)
            .environment(\.desktopReduceMotion, reducedMotion)
            .inspect(.onCreate) { (element: WinUI.FrameworkElement) in
                guard let dispatcher = element.dispatcherQueue else { return }
                let scale = $textScale
                let motion = $reducedMotion
                let observer = DesktopTextScaleObserver { value in
                    if scale.wrappedValue != value { scale.wrappedValue = value }
                }
                settings.textObserver = observer
                // Apply the initial environment after the graph has mounted.
                _ = try? dispatcher.tryEnqueue {
                    MainActor.assumeIsolated {
                        scale.wrappedValue = observer.currentScale
                        motion.wrappedValue = !UWP.UISettings().animationsEnabled
                    }
                }
            }
            #endif
    }

    #if os(Windows)
    private struct PlatformSettings {
        var textObserver: DesktopTextScaleObserver?
    }
    #endif
}

@MainActor
struct DesktopDemoResources {
    private enum Mode {
        case preview, addMiner(DesktopAddMinerFixture)
        #if DEBUG
        case selectedMiner(DesktopSelectedMinerFixture)
        case welcome
        case readings
        case files(DesktopFileAcceptanceScope)
        #endif

        var isAcceptanceFixture: Bool {
            switch self {
            case .preview: false
            case .addMiner: true
            #if DEBUG
            case .selectedMiner, .welcome, .readings, .files: true
            #endif
            }
        }

        var allowsLocalPreferences: Bool {
            #if DEBUG
            if case .welcome = self { return true }
            #endif
            return false
        }

        var preferenceNamespace: String {
            switch self {
            case .preview: "preview"
            case .addMiner: "add-miner-fixture"
            #if DEBUG
            case .selectedMiner: "selected-miner-fixture"
            case .welcome: "welcome-fixture"
            case .readings: "readings-fixture"
            case .files: "file-workflows-fixture"
            #endif
            }
        }
    }

    private let lifetime: Lifetime
    private let mode: Mode
    let store: FleetStore
    let insights: MiningInsightsStore

    var addMiner: DesktopAddMinerFixture? {
        guard case .addMiner(let fixture) = mode else { return nil }
        return fixture
    }
    var fixtureReadClient: (@Sendable (MinerDevice) -> MinerAPIClient?)? {
        #if DEBUG
        if case .selectedMiner(let fixture) = mode { return { fixture.client(for: $0) } }
        #endif
        return nil
    }
    var isAcceptanceFixture: Bool { mode.isAcceptanceFixture }
    var allowsLocalFixturePreferences: Bool { mode.allowsLocalPreferences }
    var fileAcceptanceScope: DesktopFileAcceptanceScope? {
        #if DEBUG
        if case .files(let scope) = mode { return scope }
        #endif
        return nil
    }

    init(addMiner: DesktopAddMinerFixture? = nil) {
        self.init(mode: addMiner.map(Mode.addMiner) ?? .preview)
    }

    #if DEBUG
    init(selectedMiner: DesktopSelectedMinerFixture) {
        self.init(mode: .selectedMiner(selectedMiner))
    }

    init(welcomeAcceptance: Void) { self.init(mode: .welcome) }
    init(readingsAcceptance: Void) { self.init(mode: .readings) }
    init(fileWorkflows: DesktopFileAcceptanceScope) { self.init(mode: .files(fileWorkflows)) }
    #endif

    private init(mode: Mode) {
        self.mode = mode
        let suite = "app.hashfleet.windows.\(mode.preferenceNamespace).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        // Keep the first-run offer available only in the isolated native Welcome fixture.
        if mode.allowsLocalPreferences {
            #if DEBUG
            FleetPreferences.seedDashboardTestFixture(defaults: defaults,
                                                      arguments: ["--ui-testing", "--ui-test-dashboard-fresh"])
            #endif
        } else {
            defaults.set(FleetPreferences.DashboardMode.full.rawValue, forKey: FleetPreferences.Keys.dashboardMode)
        }
        // Prevent use of production defaults, DB and URL services.
        defaults.set(false, forKey: FleetPreferences.Keys.externalData)
        if mode.isAcceptanceFixture {
            defaults.set(Data("[]".utf8), forKey: FleetStore.storageKey)
            defaults.set(Data(), forKey: FleetStore.preferenceCheckpointKey)
            defaults.set(Data(), forKey: FleetStore.snapshotCacheKey)
            defaults.set(Data(), forKey: FleetStore.blockObservationStorageKey)
            defaults.set(Data(), forKey: FleetStore.bestShareObservationStorageKey)
            defaults.set(Data(), forKey: FleetStore.stateObservationStorageKey)
            defaults.set(Data(), forKey: FleetStore.notificationInboxStorageKey)
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OfflinePreviewURLProtocol.self]
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        lifetime = Lifetime(suite: suite, defaults: defaults, session: session)

        store = FleetStore(defaults: defaults, session: session, achievementMerger: { _, _ in },
                           achievementDeletion: { _ in })
        store.preferences.telemetryStorageEnabled = false
        store.preferences.realtimeMonitoring = false
        switch mode {
        case .preview: store.loadDemo()
        case .addMiner: break
        #if DEBUG
        case .selectedMiner(let fixture):
            store.devices = fixture.devices
            for device in fixture.devices { store.snapshots[device.id] = fixture.snapshot(for: device) }
        case .welcome: break
        case .readings: store.devices = DesktopSelectedMinerFixture.readingsDevices
        case .files:
            let fixture = DesktopSelectedMinerFixture()
            store.devices = fixture.devices
            for device in fixture.devices { store.snapshots[device.id] = fixture.snapshot(for: device) }
        #endif
        }

        insights = MiningInsightsStore(session: session)
        insights.setDemo(store.isDemo)
    }

    @MainActor
    private final class Lifetime {
        let suite: String
        let defaults: UserDefaults
        let session: URLSession

        init(suite: String, defaults: UserDefaults, session: URLSession) {
            self.suite = suite
            self.defaults = defaults
            self.session = session
        }

        isolated deinit {
            session.invalidateAndCancel()
            defaults.removePersistentDomain(forName: suite)
        }
    }
}

final class OfflinePreviewURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}
#endif
