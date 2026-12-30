#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import Observation
@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import WinUI
import WinUIBackend
#endif
import HashFleetCore
/// A single presentation owns its private sample graph. Changing lessons replaces that
/// lesson's mounted viewport so a detached native action cannot operate on a later lesson.
@MainActor @Observable
final class FleetTourLessonSession {
    let id = UUID()
    let showsEssentialsWalkthrough: Bool
    let steps: [FleetGuidedDemoStep]
    let sandbox: FleetGuidedDemoSandbox
    private(set) var index = 0
    private(set) var revision = UUID()
    private(set) var document: FleetReportPortablePDF?
    private(set) var isClosed = false

    init(showsEssentialsWalkthrough: Bool) {
        self.showsEssentialsWalkthrough = showsEssentialsWalkthrough
        steps = showsEssentialsWalkthrough ? FleetGuidedDemoStep.essentials : FleetGuidedDemoStep.all
        sandbox = FleetGuidedDemoSandbox(showsEssentialsWalkthrough: showsEssentialsWalkthrough)
    }

    var title: String { showsEssentialsWalkthrough ? "Essentials walkthrough" : "Guided demo" }
    var step: FleetGuidedDemoStep { steps[index] }
    var isLast: Bool { index == steps.count - 1 }
    var sampleSummary: String {
        let coins = sandbox.store.preferences.dashboardCoins?.map(\.ticker).sorted().joined(separator: ", ") ?? "Automatic"
        return "\(sandbox.store.devices.count) sample miners. Display coins: \(coins)."
    }

    func goTo(_ target: Int, from expectedRevision: UUID) {
        guard !isClosed, revision == expectedRevision, steps.indices.contains(target), target != index else { return }
        document = sandbox.enter(steps[target]).map { FleetReportPortablePDF(report: $0) }
        index = target
        revision = UUID()
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        sandbox.cleanup()
    }
}

/// Desktop uses the original lessons and pages, with a native viewport in place of
/// SwiftUI's anchor overlay. No production store or OS action is passed into a lesson.
@MainActor
struct FleetTourView: View {
    @Environment(\.desktopTextScale) private var textScale
    let session: FleetTourLessonSession
    let dontShowAgain: SwiftCrossUI.Binding<Bool>?
    let onClose: @MainActor @Sendable () -> Void

    var body: some View {
        DesktopTourLayout(header: header, workspace: workspace, coach: lessonCoach)
        .fleetOverviewInk(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .fleetOverviewID("tour.view")
        .task {
            guard !session.isClosed else { return }
            await session.sandbox.prepare()
        }
        .onDisappear { session.close() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            // WinUI exposes the TextBlock, not its styling wrappers, to UI Automation.
            Text(session.title)
                .desktopTextAccessibility(id: session.showsEssentialsWalkthrough ? "tour.essentialsTitle" : "tour.title")
                .fleetFont(.title2, weight: .bold)
                .desktopSidebarText(isHeading: true)
            HStack(spacing: 8) {
                Text("Sample fleet")
                    .desktopTextAccessibility(id: "tour.sampleBanner", spokenText: "Demo, \(session.sampleSummary)")
                    .fleetFont(.caption, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.accent)
                Text("\(session.index + 1)/\(session.steps.count)")
                    .desktopTextAccessibility(id: "tour.progress")
                    .fleetFont(.caption, weight: .semibold, design: .monospaced)
                Spacer(minLength: 0)
                lessonMenu
                Button("Close", action: onClose)
                    .desktopSidebarControl("Close", id: "tour.close", help: "Close the tour and return to App settings")
            }
            ProgressView(value: Double(session.index + 1) / Double(session.steps.count))
        }
    }

    private var lessonMenu: some View {
        let revision = session.revision
        return Menu("Lessons") {
            ForEach(Array(session.steps.enumerated()), id: \.element.id) { offset, lesson in
                Button(lesson.title) { session.goTo(offset, from: revision) }
            }
        }
        ._buttonWidth(Int(40 + 64 * min(2.25, max(1, textScale))))
        .desktopSidebarControl("Jump to a lesson", id: "tour.chooser")
        .fleetFont(.subheadline, weight: .semibold)
    }

    private var workspace: some View {
        let step = session.step
        let index = session.index
        return ForEach([session.revision], id: \.self) { revision in
            let advance: @MainActor @Sendable () -> Void = { session.goTo(index + 1, from: revision) }
            DesktopGuidedViewport(targetID: step.targetID(firstMinerID: session.sandbox.store.devices.first?.id),
                actionTitle: step.tapTitle ?? step.title, isInteractive: step.tapTitle != nil,
                action: advance) {
                screenContent(session.sandbox, step: step, advance: advance)
                    .environment(\.fleetGuidedEssentials, session.showsEssentialsWalkthrough)
            }
        }
    }

    @ViewBuilder
    private func screenContent(_ sample: FleetGuidedDemoSandbox, step: FleetGuidedDemoStep,
                               advance: @escaping @MainActor @Sendable () -> Void) -> some View {
        switch step.screen {
        case .fleet:
            DashboardView(store: sample.store, insights: sample.insights,
                searchText: SwiftCrossUI.Binding(get: { "" }, set: { _ in }),
                onSelectSidebarDestination: { _ in }, requestAddMiner: {}, requestMinerActions: { _ in })
        case .miner:
            if let device = sample.store.devices.first {
                MinerDetailView(device: device, store: sample.store,
                    onOpenMinerSettings: step.id == "minerSettings" ? advance : nil)
            }
        case .pools:
            if let device = sample.store.devices.first {
                MinerEssentialsPoolsView(device: device, store: sample.store)
            }
        case .coins:
            FleetCoinSelectionView(preferences: sample.store.preferences, automaticCoins: [.btc, .bch])
        case .settings, .notifications:
            MonitoringSettingsView(store: sample.store, onOpenDestination: { _ in },
                onOpenFramePacing: {}, onOpenFleetActivity: {}, onOpenTemperatureAlerts: {},
                onOpenPowerAlerts: {}, showPoolIconDemo: {},
                onOpenGuidedNotifications: step.id == "openAlerts" ? advance : nil)
        case .preferences:
            FleetPreferencesView(preferences: sample.store.preferences, store: sample.store)
        case .energy:
            FleetEnergyView(store: sample.store)
        case .report:
            FleetReportView(store: sample.store, onOpenGuidedPDF: advance)
        case .pdf:
            if let document = session.document { FleetReportDesktopPDFPreview(document: document) }
        }
    }

    private var lessonCoach: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(session.step.title)
                        .desktopTextAccessibility(id: "tour.step.\(session.step.id)")
                        .fleetFont(.title3, weight: .bold)
                        .desktopSidebarText(isHeading: true)
                    Text(session.step.desktopInstruction)
                        .desktopTextAccessibility(id: "tour.instruction")
                        .fleetFont(.subheadline)
                        .fleetOverviewInk(FleetTheme.secondary)
                    if session.step.tapTitle != nil {
                        Text("Activate the highlighted control")
                            .fleetFont(.caption, weight: .semibold)
                            .fleetOverviewInk(FleetTheme.accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            #if os(Windows)
            .inspect([.onCreate, .afterUpdate]) { (scroll: WinUI.ScrollViewer) in
                scroll.isTabStop = true
                WinUI.AutomationProperties.setName(scroll, "Lesson instructions")
                WinUI.AutomationProperties.setAutomationId(scroll, "tour.coachScroll")
            }
            #endif
            controls.layoutPriority(1)
        }
        .padding(12)
        .background { FleetWelcomeLighting(placement: .wideHero) }
        .fleetCard(padding: 0, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
    }

    private var controls: some View {
        let revision = session.revision
        let index = session.index
        let isLast = session.isLast
        let forward = isLast ? "Done" : "Next"
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button("Back") { session.goTo(index - 1, from: revision) }
                    .desktopSidebarControl("Back", id: "tour.back")
                    .disabled(index == 0)
                Button(forward) {
                    guard !session.isClosed, session.revision == revision else { return }
                    if isLast { onClose() } else { session.goTo(index + 1, from: revision) }
                }
                .desktopSidebarControl(forward, id: isLast ? "tour.done" : "tour.next")
            }
            if !session.showsEssentialsWalkthrough, let dontShowAgain {
                HStack(spacing: 8) {
                    Text("Don’t show again").fleetFont(.caption)
                    DesktopLabeledSwitch(title: "Don’t show again", id: "tour.dontShowAgain", isOn: dontShowAgain)
                }
            }
        }
    }
}

/// Reposition the same native children on resize. Branching inside GeometryReader
/// would discard the measured target when SwiftCrossUI probes the minimum size.
private struct DesktopTourLayout<Header: View, Workspace: View, Coach: View>: View {
    let header: Header
    let workspace: Workspace
    let coach: Coach
    let body = EmptyView()

    func children<Backend: BaseAppBackend>(
        backend: Backend, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?,
        environment: EnvironmentValues) -> any ViewGraphNodeChildren {
        DesktopTourChildren(
            header: AnyViewGraphNode(for: header, backend: backend, environment: environment),
            workspace: AnyViewGraphNode(for: workspace, backend: backend, environment: environment),
            coach: AnyViewGraphNode(for: coach, backend: backend, environment: environment))
    }

    func asWidget<Backend: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: Backend) -> Backend.Widget {
        let container = backend.createContainer()
        for (index, child) in children.widgets(for: backend).enumerated() {
            backend.insert(child, into: container, at: index)
        }
        return container
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        proposedSize: ProposedViewSize, environment: EnvironmentValues, backend: Backend) -> ViewLayoutResult {
        let children = children.requiring(DesktopTourChildren<Header, Workspace, Coach>.self)
        let minimum = ViewSize(400, 400)
        if proposedSize.width == 0, proposedSize.height == 0 {
            children.origins = nil
            return .leafView(size: minimum)
        }
        func length(_ proposal: Double?, minimum: Double) -> Double {
            guard let proposal, proposal.isFinite else { return minimum }
            return max(proposal, minimum)
        }
        let size = ViewSize(length(proposedSize.width, minimum: minimum.width),
                            length(proposedSize.height, minimum: minimum.height))
        let padding = 12.0
        let gap = 10.0
        let width = size.width - 2 * padding
        let top = children.header.computeLayout(with: header, proposedSize: .init(width, nil), environment: environment)
        let contentY = padding + top.size.height + gap
        let height = max(0, size.height - contentY - padding)
        let sideBySide = width >= 830 && environment.desktopTextScale < FleetTypography.expandedTextScale
        let workspaceWidth = sideBySide ? width - 320 : width
        let stackHeight = max(0, height - gap)
        let workspaceHeight = sideBySide ? height : min(stackHeight * 0.55, max(0, stackHeight - 155))
        let page = children.workspace.computeLayout(with: workspace, proposedSize: .init(workspaceWidth, workspaceHeight),
                                                    environment: environment)
        let explanation = children.coach.computeLayout(with: coach,
            proposedSize: .init(sideBySide ? 306 : width, sideBySide ? height : stackHeight - workspaceHeight),
            environment: environment)
        let coachX = sideBySide ? padding + workspaceWidth + 14 : padding
        let coachY = sideBySide ? contentY : contentY + workspaceHeight + gap
        children.origins = [(padding, padding), (padding, contentY), (coachX, coachY)].map {
            SIMD2(LayoutSystem.roundSize($0.0), LayoutSystem.roundSize($0.1))
        }
        return ViewLayoutResult(size: size, childResults: [top, page, explanation])
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        layout: ViewLayoutResult, environment: EnvironmentValues, backend: Backend) {
        let children = children.requiring(DesktopTourChildren<Header, Workspace, Coach>.self)
        guard let origins = children.origins else { return }
        for (index, node) in children.erasedNodes.enumerated() {
            _ = node.commit()
            backend.setPosition(ofChildAt: index, in: widget, to: origins[index])
        }
        backend.setSize(of: widget, to: layout.size.vector)
    }
}

@MainActor
private final class DesktopTourChildren<Header: View, Workspace: View, Coach: View>: ViewGraphNodeChildren {
    let header: AnyViewGraphNode<Header>
    let workspace: AnyViewGraphNode<Workspace>
    let coach: AnyViewGraphNode<Coach>
    var origins: [SIMD2<Int>]?

    var widgets: [AnyWidget] { [header.widget, workspace.widget, coach.widget] }
    var erasedNodes: [ErasedViewGraphNode] { [.init(wrapping: header), .init(wrapping: workspace), .init(wrapping: coach)] }

    init(header: AnyViewGraphNode<Header>, workspace: AnyViewGraphNode<Workspace>, coach: AnyViewGraphNode<Coach>) {
        self.header = header
        self.workspace = workspace
        self.coach = coach
    }
}
#endif
