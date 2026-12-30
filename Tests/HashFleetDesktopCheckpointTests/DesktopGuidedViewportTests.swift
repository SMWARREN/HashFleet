#if os(macOS)
import AppKit
import AppKitBackend
import HashFleetCore
@_spi(Backends) import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct DesktopGuidedViewportTests {
    @Test func clippedTargetRejectsInvalidAndEdgeOnlyGeometry() {
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 80)
        let partlyVisible = CGRect(x: -10, y: 20, width: 30, height: 10)
        #expect(FleetTourGeometry.clippedTarget(partlyVisible, outset: 0, in: bounds) ==
                CGRect(x: 0, y: 20, width: 20, height: 10))
        #expect(FleetTourGeometry.clippedTarget(partlyVisible, outset: 5, in: bounds) ==
                CGRect(x: 0, y: 15, width: 25, height: 20))
        let invalid: [CGRect] = [
            .null, .infinite, .zero,
            .init(x: CGFloat.nan, y: 0, width: 10, height: 10),
            .init(x: 0, y: 0, width: 10, height: CGFloat.infinity),
            .init(x: 15, y: 20, width: -10, height: 20),
            .init(x: 10, y: 30, width: 20, height: -10),
            .init(x: 100, y: 0, width: 10, height: 10),
            .init(x: 0, y: 80, width: 10, height: 10)
        ]
        for rect in invalid {
            #expect(!FleetTourGeometry.isValid(rect, in: bounds))
            #expect(FleetTourGeometry.clippedTarget(rect, outset: 12, in: bounds) == nil)
        }
        #expect(FleetTourGeometry.clippedTarget(partlyVisible, outset: -1, in: bounds) == nil)
        #expect(FleetTourGeometry.clippedTarget(partlyVisible, outset: .infinity, in: bounds) == nil)
        #expect(FleetTourGeometry.clippedTarget(partlyVisible, outset: 0, in: .infinite) == nil)
    }

    @Test func spotlightRecoversWhenPageIsHiddenDuringFirstLayout() async throws {
        let mounted = DesktopCompatibilityHarness(view: DesktopGuidedViewport(
            targetID: "guide.sample", actionTitle: "Sample", isInteractive: false, action: {},
            content: { SampleButtons(duplicate: false, rawAction: {}) }
        ))
        mounted.layout(width: 480, height: 260)
        let host = try #require(find("tour.spotlight", in: mounted.root))
        let sample = try #require(find("fixture.sample", in: host))
        var page = sample as NSView
        while let parent = page.superview, parent !== host { page = parent }
        try #require(page.superview === host)
        page.isHidden = true
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        #expect(find("tour.highlight", in: host)?.isHidden == true)
        page.isHidden = false
        let highlight = try await requireVisible("tour.highlight", in: host)
        #expect(highlight.frame == sample.convert(sample.bounds, to: host))
    }

    @Test func onlyTheMeasuredOverlayActionRunsAndStaleGeometryCannotReplay() async throws {
        var rawActivations = 0
        var guideActivations = 0
        let source = SampleButtons(duplicate: false, rawAction: { rawActivations += 1 })
        func lesson(_ anchor: String = "guide.sample", interactive: Bool = true, duplicate: Bool = false) -> some View {
            DesktopGuidedViewport(
                targetID: anchor, actionTitle: "Use the highlighted action", isInteractive: interactive,
                action: { guideActivations += 1 },
                content: { SampleButtons(duplicate: duplicate, rawAction: { rawActivations += 1 }) }
            )
        }
        let ordinary = DesktopCompatibilityHarness(view: source)
        ordinary.layout(width: 480, height: 260)
        let ordinaryButton = try #require(find("fixture.sample", in: ordinary.root) as? NSCustomButton)
        #expect(ordinaryButton.accessibilityPerformPress())
        #expect(rawActivations == 1)
        #expect(find("tour.spotlight", in: ordinary.root) == nil)

        let mounted = DesktopCompatibilityHarness(view: lesson())
        mounted.layout(width: 480, height: 260)
        let overlay = try await requireVisible("tour.tapTarget", in: mounted.root) as? NSButton
        let button = try #require(overlay)
        let host = try #require(find("tour.spotlight", in: mounted.root))
        let sample = try #require(find("fixture.sample", in: mounted.root) as? NSCustomButton)
        let neighbor = try #require(find("fixture.neighbor", in: mounted.root) as? NSCustomButton)
        #expect(button.accessibilityLabel() == "Use the highlighted action")
        #expect(button.frame == sample.convert(sample.bounds, to: host))
        #expect(!button.frame.intersects(neighbor.convert(neighbor.bounds, to: host)))
        #expect(!sample.isAccessibilityElement() && !neighbor.isAccessibilityElement())
        #expect(!sample.acceptsFirstResponder && !neighbor.acceptsFirstResponder)
        _ = sample.accessibilityPerformPress()
        _ = neighbor.accessibilityPerformPress()
        #expect(rawActivations == 1 && guideActivations == 0)

        var page = sample as NSView
        while let parent = page.superview, parent !== host { page = parent }
        try #require(page.superview === host)
        page.isHidden = true
        _ = button.sendAction(try #require(button.action), to: button.target)
        #expect(guideActivations == 0, "A stale screen rectangle cannot activate a target that disappeared")
        page.isHidden = false
        _ = try await requireVisible("tour.tapTarget", in: mounted.root)
        button.performClick(nil)
        #expect(rawActivations == 1 && guideActivations == 1)
        button.performClick(nil)
        #expect(guideActivations == 1, "Repeat events cannot advance the same mounted lesson twice")

        mounted.layout(width: 320, height: 185, textScale: 1.75, view: lesson(interactive: false))
        let highlight = try await requireVisible("tour.highlight", in: mounted.root)
        #expect(button.isHidden && !button.isEnabled)
        #expect(highlight.accessibilityLabel() == "Highlighted area: Use the highlighted action")
        #expect(highlight.frame == sample.convert(sample.bounds, to: host))
        button.performClick(nil)
        #expect(guideActivations == 1)

        mounted.layout(width: 320, height: 185, view: lesson("guide.missing"))
        _ = try await requireVisible("tour.preparing", in: mounted.root)
        #expect(button.isHidden && !button.isEnabled && highlight.isHidden)
        mounted.layout(width: 320, height: 185, view: lesson(duplicate: true))
        _ = try await requireVisible("tour.preparing", in: mounted.root)
        #expect(button.isHidden && !button.isEnabled && highlight.isHidden)
        button.performClick(nil)
        #expect(guideActivations == 1)
        #expect(!ordinary.window.isVisible && !mounted.window.isVisible)
    }

    @Test func originalCoinPickerRevealsOnlyItsDGBSwitchAtLargeText() async throws {
        let sandbox = FleetGuidedDemoSandbox()
        defer { sandbox.cleanup() }
        let preferences = sandbox.store.preferences
        preferences.dashboardCoins = [.btc, .bch]
        var activations = 0
        let mounted = DesktopCompatibilityHarness(view: DesktopGuidedViewport(
            targetID: "guide.coin.DGB", actionTitle: "Select DigiByte", isInteractive: true,
            action: { activations += 1 },
            content: {
                FleetCoinSelectionView(preferences: preferences, automaticCoins: [.btc, .bch])
            }
        ))
        mounted.layout(width: 360, height: 430, textScale: 1.75)
        let dgb = try #require(find("coinSelection.DGB", in: mounted.root) as? NSSwitch)
        let btc = try #require(find("coinSelection.BTC", in: mounted.root) as? NSSwitch)
        let scroll = try #require(dgb.enclosingScrollView)
        let document = try #require(scroll.documentView)
        #expect(find("coinSelection.done", in: mounted.root) == nil)
        #expect(document.bounds.height > scroll.contentView.bounds.height)
        let visibleActivation = try await requireVisible("tour.tapTarget", in: mounted.root)
        let activation = try #require(visibleActivation as? NSButton)
        let host = try #require(find("tour.spotlight", in: mounted.root))
        let actualTarget = dgb.convert(dgb.bounds, to: host)
        let clip = scroll.contentView.convert(scroll.contentView.bounds, to: host)
        #expect(activation.frame == actualTarget.intersection(clip).intersection(host.bounds))
        #expect(clip.contains(activation.frame))
        #expect(activation.accessibilityLabel() == "Select DigiByte")
        #expect(!dgb.isEnabled && !btc.isEnabled && !dgb.isAccessibilityElement())
        dgb.state = .on
        _ = dgb.sendAction(try #require(dgb.action), to: dgb.target)
        #expect(preferences.dashboardCoins == [.btc, .bch])
        activation.performClick(nil)
        #expect(activations == 1 && preferences.dashboardCoins == [.btc, .bch])
        #expect(sandbox.blockedRequestCount == 0 && !mounted.window.isVisible)
    }

    @Test(arguments: [false, true])
    func originalDashboardAnchorsMatchTheLessonMode(essentials: Bool) async throws {
        let sandbox = FleetGuidedDemoSandbox(showsEssentialsWalkthrough: essentials)
        defer { sandbox.cleanup() }
        await sandbox.prepare()
        let steps = essentials ? FleetGuidedDemoStep.essentials : FleetGuidedDemoStep.all
        let firstMiner = try #require(sandbox.store.devices.first)
        let raw = RawActions()
        var activations: [String] = []

        for step in steps where ["overview", "history", "openMiner", "openCoins", "coinResult"].contains(step.id) {
            let target = step.target == "guide.miner" ? "guide.miner.\(firstMiner.id.uuidString)" : step.target
            _ = sandbox.enter(step)
            let mount = DesktopCompatibilityHarness(view: DesktopGuidedViewport(
                targetID: target, actionTitle: step.tapTitle ?? step.title, isInteractive: step.tapTitle != nil,
                action: { activations.append(step.id) },
                content: {
                    DashboardView(store: sandbox.store, insights: sandbox.insights, searchText: Binding(get: { "" }, set: { _ in }),
                                  onSelectSidebarDestination: { _ in raw.count += 1 },
                                  requestAddMiner: { raw.count += 1 }, requestMinerActions: { _ in raw.count += 1 })
                        .environment(\.fleetGuidedEssentials, essentials)
                }
            ))
            mount.layout(width: 430, height: 475, textScale: 1.75)
            let id = step.tapTitle == nil ? "tour.highlight" : "tour.tapTarget"
            let overlay = try await requireVisible(id, in: mount.root)
            if let action = overlay as? NSButton, step.tapTitle != nil {
                action.performClick(nil)
                action.performClick(nil)
            }
            if step.id == "coinResult" {
                #expect(find("dashboard.chain.DGB", in: mount.root) != nil)
                #expect(sandbox.store.preferences.dashboardCoins == [.btc, .bch, .dgb])
            }
            #expect(!mount.window.isVisible)
        }
        #expect(activations == (essentials ? ["openMiner"] : ["openMiner", "openCoins"]))
        #expect(raw.count == 0 && sandbox.blockedRequestCount == 0)
    }

    @Test func originalSettingsEnergyAndReportRevealRealControlsWithoutActivatingThem() async throws {
        let sandbox = FleetGuidedDemoSandbox()
        defer { sandbox.cleanup() }
        let raw = RawActions()
        var activations: [String] = []
        let steps = FleetGuidedDemoStep.all + FleetGuidedDemoStep.essentials
        let testedIDs: Set<String> = ["dashboardView", "openPreferences", "appearance", "openEnergy", "energy",
                                       "openReports", "previewReport", "pdf"]
        for step in steps where testedIDs.contains(step.id) {
            let preview = sandbox.enter(step).map { FleetReportPortablePDF(report: $0) }
            let mount = DesktopCompatibilityHarness(view: DesktopGuidedViewport(
                targetID: step.target, actionTitle: step.tapTitle ?? step.title, isInteractive: step.tapTitle != nil,
                action: { activations.append(step.id) },
                content: {
                    switch step.screen {
                    case .settings:
                        MonitoringSettingsView(store: sandbox.store, onOpenDestination: { _ in raw.count += 1 },
                                               onOpenFramePacing: { raw.count += 1 }, onOpenFleetActivity: { raw.count += 1 },
                                               onOpenTemperatureAlerts: { raw.count += 1 }, onOpenPowerAlerts: { raw.count += 1 },
                                               showPoolIconDemo: { raw.count += 1 })
                    case .preferences:
                        FleetPreferencesView(preferences: sandbox.store.preferences, store: sandbox.store)
                    case .energy:
                        FleetEnergyView(store: sandbox.store)
                    case .report:
                        FleetReportView(store: sandbox.store, onAddMiner: { raw.count += 1 })
                    case .pdf:
                        if let preview { FleetReportDesktopPDFPreview(document: preview) }
                    default:
                        EmptyView()
                    }
                }
            ))
            mount.layout(width: 410, height: 440, textScale: 1.75)
            let id = step.tapTitle == nil ? "tour.highlight" : "tour.tapTarget"
            let overlay = try await requireVisible(id, in: mount.root)
            if step.tapTitle != nil {
                let activation = try #require(overlay as? NSButton)
                #expect(activation.accessibilityLabel() == step.tapTitle)
                activation.performClick(nil)
            }
            if step.id == "previewReport" {
                #expect(mount.sheetContent(containing: "fleetReport.pdf.sheet") == nil)
                #expect(find("fleetReport.savePDF", in: mount.root) == nil)
            }
            if step.id == "pdf" {
                #expect(find("fleetReport.pdfPage", in: mount.root) != nil)
                #expect(find("fleetReport.pdf.done", in: mount.root) == nil)
            }
            #expect(!mount.window.isVisible)
        }
        #expect(activations == ["openPreferences", "openEnergy", "openReports", "previewReport"])
        #expect(raw.count == 0 && sandbox.blockedRequestCount == 0)
    }

    @Test func originalMinerDetailCoolingPreservesReportedSensorsAndIsReadOnlyInTheGuide() async throws {
        let sandbox = FleetGuidedDemoSandbox()
        defer { sandbox.cleanup() }
        let store = sandbox.store
        let miner = try #require(store.devices.first)
        store.snapshots[miner.id] = MinerSnapshot(
            info: .init(raw: ["temp": .number(58), "temp2": .number(61), "fanSpeed": .number(0), "fanRpm": .number(1600)]),
            previousInfo: .init(raw: ["temp": .number(55), "vrTemp": .number(50)]), updatedAt: Date()
        )
        let ordinary = DesktopCompatibilityHarness(view: MinerDetailView(device: miner, store: store))
        ordinary.layout(width: 760, height: 720)
        let disclosure = try #require(find("detail.coolingDisclosure", in: ordinary.root) as? NSCustomButton)
        #expect(disclosure.accessibilityValue() as? String == "Expanded")
        #expect(text("detail.metric.Temperature 2", in: ordinary.root) == "61 °C")
        #expect(text("detail.metric.VR temp", in: ordinary.root) == "Not reported")
        #expect(text("detail.metric.Fan speed", in: ordinary.root) == "0 %")
        #expect(text("detail.metric.Fan rotation", in: ordinary.root) == "1,600 RPM")
        #expect(find("detail.coolingComparison.vrTemp", in: ordinary.root) == nil)
        #expect(text("detail.coolingComparison.chipTemp", in: ordinary.root) == "Chip temp: Now 58°C, up 3°C, was 55°C")
        try #require(disclosure.accessibilityPerformPress())
        ordinary.layout(width: 760, height: 720)
        #expect(find("detail.metric.Fan rotation", in: ordinary.root) == nil)

        let guided = DesktopCompatibilityHarness(view: DesktopGuidedViewport(
            targetID: "guide.cooling", actionTitle: "Check temperature and cooling", isInteractive: false,
            action: { Issue.record("A read-only cooling lesson must not activate") },
            content: { MinerDetailView(device: miner, store: store) }
        ))
        guided.layout(width: 420, height: 440, textScale: 1.75)
        _ = try await requireVisible("tour.highlight", in: guided.root)
        let restricted = try #require(find("detail.coolingDisclosure", in: guided.root) as? NSCustomButton)
        #expect(!restricted.isAccessibilityElement() && !restricted.acceptsFirstResponder)
        _ = restricted.accessibilityPerformPress()
        guided.layout(width: 420, height: 440, textScale: 1.75)
        #expect(find("detail.metric.Fan rotation", in: guided.root) != nil)
        #expect(find("tour.tapTarget", in: guided.root)?.isHidden == true)
        #expect(sandbox.blockedRequestCount == 0 && !guided.window.isVisible)
    }

    @Test func essentialsGuidesTheOriginalMinerSettingsLinkAndPoolsReadings() async throws {
        let sandbox = FleetGuidedDemoSandbox(showsEssentialsWalkthrough: true)
        defer { sandbox.cleanup() }
        let miner = try #require(sandbox.store.devices.first)
        let settings = try #require(FleetGuidedDemoStep.essentials.first { $0.id == "minerSettings" })
        let pools = try #require(FleetGuidedDemoStep.essentials.first { $0.id == "pools" })
        let raw = RawActions()
        var next = 0
        let minerPage = DesktopCompatibilityHarness(view: DesktopGuidedViewport(
            targetID: settings.target, actionTitle: try #require(settings.tapTitle), isInteractive: true,
            action: { next += 1 },
            content: { MinerDetailView(device: miner, store: sandbox.store, onOpenMinerSettings: { raw.count += 1 }) }
        ))
        minerPage.layout(width: 420, height: 440, textScale: 1.75)
        let link = try #require(find("detail.previewControls.settings", in: minerPage.root) as? NSCustomButton)
        let overlay = try await requireVisible("tour.tapTarget", in: minerPage.root)
        _ = link.accessibilityPerformPress()
        (overlay as? NSButton)?.performClick(nil)
        #expect(next == 1 && raw.count == 0)

        let poolsPage = DesktopCompatibilityHarness(view: DesktopGuidedViewport(
            targetID: pools.target, actionTitle: pools.title, isInteractive: false,
            action: { Issue.record("The guide must not activate a pool connection") },
            content: { MinerEssentialsPoolsView(device: miner, store: sandbox.store) }
        ))
        poolsPage.layout(width: 420, height: 440, textScale: 1.75)
        _ = try await requireVisible("tour.highlight", in: poolsPage.root)
        let first = try #require(find("settings.pools.primary", in: poolsPage.root))
        let second = try #require(find("settings.pools.fallback", in: poolsPage.root))
        let host = try #require(find("tour.spotlight", in: poolsPage.root))
        #expect(first.convert(first.bounds, to: host).minY < second.convert(second.bounds, to: host).minY)
        #expect(!(first is NSButton) && !(second is NSButton))
        #expect(find("tour.tapTarget", in: poolsPage.root)?.isHidden == true)
        #expect(sandbox.blockedRequestCount == 0 && !poolsPage.window.isVisible)
    }

    private func text(_ identifier: String, in root: NSView) -> String? {
        func firstText(in view: NSView) -> String? {
            if let field = view as? NSTextField { return field.stringValue }
            return view.subviews.lazy.compactMap { firstText(in: $0) }.first
        }
        return find(identifier, in: root).flatMap { firstText(in: $0) }
    }

    private func requireVisible(_ identifier: String, in root: NSView) async throws -> NSView {
        for _ in 0..<30 {
            root.layoutSubtreeIfNeeded()
            if let view = find(identifier, in: root), !view.isHiddenOrHasHiddenAncestor, !view.bounds.isEmpty { return view }
            try await Task.sleep(for: .milliseconds(20))
        }
        let view = try #require(find(identifier, in: root))
        try #require(!view.isHiddenOrHasHiddenAncestor && !view.bounds.isEmpty, "Expected a visible \(identifier) in the mounted graph")
        return view
    }

    private func find(_ identifier: String, in root: NSView) -> NSView? {
        if root.accessibilityIdentifier() == identifier { return root }
        for subview in root.subviews {
            if let match = find(identifier, in: subview) { return match }
        }
        return nil
    }

    private struct SampleButtons: View {
        let duplicate: Bool
        let rawAction: @MainActor () -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                Button("Sample") { rawAction() }
                    .desktopSidebarControl("Sample", id: "fixture.sample")
                    .fleetTourTarget("guide.sample")
                Button("Neighbor") { rawAction() }
                    .desktopSidebarControl("Neighbor", id: "fixture.neighbor")
                    .fleetTourTarget(duplicate ? "guide.sample" : "guide.neighbor")
            }
            .padding(24)
        }
    }

    @MainActor private final class RawActions {
        var count = 0
    }
}
#endif
