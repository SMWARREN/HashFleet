#if os(macOS)
import AppKit
import AppKitBackend
import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct DesktopMinerDiscoveryTests {
    @Test func originalDiscoveryKeepsPartialResultsAndAddsOnlyUnconfiguredMiners() async throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        let existing = MinerDevice(name: "Existing fixture", address: "http://192.0.2.41/")
        store.savedDevices = [existing]
        let results = [
            MinerDiscoveryCandidate(address: "192.0.2.41", name: "Existing fixture", model: "BM1370", detectedFamily: "bitaxe"),
            MinerDiscoveryCandidate(address: "192.0.2.42", name: "New fixture", model: "BM1370", detectedFamily: "bitaxe"),
            MinerDiscoveryCandidate(address: "192.0.2.43", name: "Another fixture", model: "BM1368", detectedFamily: "bitaxe")
        ]
        let plan = MinerDiscoveryScanPlan(localAddress: "192.0.2.10", hosts: results.map(\.address))
        var starts = 0
        var cancellationObserved = false
        var completions = 0
        var progressCallback: MinerDiscoveryCoordinator.ScanProgress?
        let discovery = MinerDiscoveryCoordinator(planProvider: { plan }, runner: { received, progress in
            #expect(received == plan)
            starts += 1
            if starts == 1 {
                progressCallback = progress
                do {
                    try await Task.sleep(for: .seconds(60))
                } catch is CancellationError {
                    cancellationObserved = true
                    throw CancellationError()
                }
            }
            return Array(results.reversed())
        })
        defer { discovery.cancel() }
        let harness = DesktopCompatibilityHarness(view: AddMinerView(store: store,
            onBulkAddSuccess: { completions += 1 }, allowsDeviceConnections: true, discovery: discovery),
            followsContentResize: true)
        func layout() { harness.layout(width: 1024, height: 768) }
        func press(_ id: String) throws {
            let button = try #require(find(id, in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }

        layout()
        #expect(starts == 0)
        try verifyDiscoveryIntroduction(in: harness)

        try press("addMiner.discoveryStart")
        let progressID = "addMiner.discoveryProgress"
        try await waitFor("Initial scan progress and fixture callback") {
            progressCallback != nil && find(progressID, in: harness.root) != nil
        }
        #expect(find(progressID, in: harness.root)?.accessibilityLabel()
                == "Scanning for miners. Checked 0 of 3 addresses. 0 miners found.")
        #expect(discovery.probedHosts == 0)
        let reportProgress = try #require(progressCallback)
        progressCallback = nil
        reportProgress([results[1]], 2)
        let partialProgress = "Scanning for miners. Checked 2 of 3 addresses. 1 miner found."
        // The view exists before any addresses have been checked. Wait for the native label,
        // not merely for the coordinator's updated count and the previously mounted view.
        try await waitFor("Rendered partial scan progress") {
            find(progressID, in: harness.root)?.accessibilityLabel() == partialProgress
        }
        #expect(discovery.state == .scanning(hostCount: 3))
        #expect(discovery.probedHosts == 2)
        let progress = try #require(find(progressID, in: harness.root) as? NSTextField)
        #expect(progress.stringValue == "Scanning for miners")
        #expect(progress.accessibilityLabel() == partialProgress)
        let progressTexts = descendants(of: harness.root).compactMap { $0 as? NSTextField }
        #expect(progressTexts.contains { $0.stringValue == "67%" })
        #expect(progressTexts.contains { $0.stringValue == "1 found" && !$0.isAccessibilityElement() })
        try press("addMiner.discoveryCancel")
        try await waitFor("Cancelled scan with partial results") {
            cancellationObserved && find("addMiner.discoveryOutcome", in: harness.root) != nil
        }
        #expect(cancellationObserved)
        #expect(discovery.state == .results && discovery.candidates == [results[1]])
        #expect(find("addMiner.discoveryResult.192.0.2.42", in: harness.root) != nil)
        #expect(store.isDemo && store.savedDevices == [existing])
        #expect(store.defaults.data(forKey: FleetStore.storageKey) == nil)

        try press("addMiner.discoveryStart")
        try await waitFor("Rescan results with duplicate badge") {
            find("addMiner.discoveryAddedCount", in: harness.root) != nil
        }
        #expect(starts == 2 && discovery.candidates == results)
        let duplicate = try #require(find("addMiner.discoveryResult.192.0.2.41", in: harness.root) as? NSCustomButton)
        #expect(duplicate.accessibilityValue() as? String == "Added")
        // The shim's AppKit accessibility action can invoke disabled controls. The shared
        // action must guard duplicates independently of the visual enabled state.
        _ = duplicate.accessibilityPerformPress()
        #expect(store.isDemo && store.savedDevices == [existing])
        try press("addMiner.discoveryResult.192.0.2.42")
        #expect(store.devices.count == 2 && !store.isDemo && completions == 0)
        #expect(find("addMiner.discoveryResult.192.0.2.43", in: harness.root) != nil)

        try press("addMiner.addAll")
        #expect(completions == 1)
        #expect(store.devices.count == 3)
        #expect(Set(store.devices.compactMap { (try? $0.validatedURL())?.host }) == Set(plan.hosts))
        #expect(store.devices.filter { $0.id == existing.id } == [existing])
        #expect(store.defaults.data(forKey: FleetStore.storageKey) != nil)
        #expect(!harness.window.isVisible)
    }

    private func verifyDiscoveryIntroduction(in harness: DesktopCompatibilityHarness<AddMinerView>) throws {
        #expect(find("addMiner.address", in: harness.root) != nil)
        let intro = try #require(find("addMiner.intro", in: harness.root))
        let heading = try #require(find("addMiner.introHeading", in: intro) as? NSTextField)
        let greeting = try #require(find("addMiner.bitsy", in: intro) as? NSTextField)
        #expect(heading.stringValue == "Connect a miner")
        #expect(greeting.stringValue == "I can find miners nearby, or you can enter an address.")
        #expect(descendants(of: intro).compactMap { $0 as? NSImageView }.contains {
            $0.image != nil && $0.bounds.size == NSSize(width: 68, height: 68)
        })
        #expect(find("addMiner.minerCluster", in: intro)?.bounds.width == 264)
        let scanTitle = try #require(find("addMiner.discoveryHeading", in: harness.root))
        let manualTitle = try #require(find("addMiner.manualDisclosure", in: harness.root))
        let scanFrame = scanTitle.convert(scanTitle.bounds, to: harness.root)
        let manualFrame = manualTitle.convert(manualTitle.bounds, to: harness.root)
        #expect(scanFrame.maxX < manualFrame.minX)
        #expect(abs(scanFrame.midY - manualFrame.midY) <= 1)
    }

    @Test func offlineAndUnavailableHostsKeepManualEntryWithoutRunningDiscovery() throws {
        let resources = DesktopDemoResources()
        var requests = 0
        let discovery = MinerDiscoveryCoordinator(planProvider: {
            requests += 1
            return nil
        }, runner: { _, _ in
            Issue.record("A discovery runner was called without a scan plan")
            return []
        })
        let offline = DesktopCompatibilityHarness(view: AddMinerView(store: resources.store, discovery: discovery))
        offline.layout(width: 800, height: 650)
        #expect(find("addMiner.offlineDiscovery", in: offline.root) != nil)
        #expect(find("addMiner.discoveryStart", in: offline.root) == nil)
        #expect(find("addMiner.address", in: offline.root) != nil)
        #expect(requests == 0)

        let authorized = DesktopCompatibilityHarness(view: AddMinerView(store: resources.store,
            allowsDeviceConnections: true, discovery: discovery))
        authorized.layout(width: 800, height: 650)
        let scan = try #require(find("addMiner.discoveryStart", in: authorized.root) as? NSCustomButton)
        #expect(scan.accessibilityPerformPress())
        authorized.layout(width: 800, height: 650)
        #expect(requests == 1)
        if case .unavailable = discovery.state {} else { Issue.record("Expected no local scan plan") }
        #expect(find("addMiner.discoveryRetry", in: authorized.root) != nil)
        #expect(find("addMiner.address", in: authorized.root) != nil)
        #expect(resources.store.isDemo && resources.store.savedDevices.isEmpty)
    }

    @Test func compactLargerTextKeepsManualFormScrollableAndDismissalVisible() throws {
        let resources = DesktopDemoResources()
        let harness = DesktopCompatibilityHarness(view: AddMinerView(store: resources.store))
        harness.layout(width: 440, height: 480, textScale: 1.75, probeMinimum: true)
        let root = harness.root
        #expect(root.bounds.size == NSSize(width: 440, height: 480))
        let title = try #require(find("addMiner.title", in: root))
        let intro = try #require(find("addMiner.intro", in: root))
        let greeting = try #require(find("addMiner.bitsy", in: intro) as? NSTextField)
        #expect(greeting.stringValue == "Connections are disabled in this offline preview.")
        let cancel = try #require(find("addMiner.dismiss", in: root) as? NSCustomButton)
        let field = try #require(find("addMiner.address", in: root))
        let scroll = try #require(field.enclosingScrollView)
        let document = try #require(scroll.documentView)
        let initialViewport = scroll.contentView.bounds
        let footerFrame = cancel.convert(cancel.bounds, to: root)
        #expect(root.bounds.contains(footerFrame) && !footerFrame.isEmpty)
        #expect(root.bounds.contains(title.convert(title.bounds, to: root)))
        #expect(!footerFrame.intersects(scroll.convert(scroll.bounds, to: root)))
        #expect(document.bounds.height > initialViewport.height)
        #expect(!initialViewport.contains(field.convert(field.bounds, to: scroll.contentView)))
        _ = document.scrollToVisible(field.convert(field.bounds, to: document))
        #expect(scroll.contentView.bounds.contains(field.convert(field.bounds, to: scroll.contentView)))
        #expect(cancel.convert(cancel.bounds, to: root) == footerFrame)
        #expect(find("addMiner.discoveryStart", in: root) == nil)
        #expect(resources.store.isDemo && resources.store.savedDevices.isEmpty)
    }

    private func waitFor(_ expected: Comment, until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        repeat {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(25))
        } while ContinuousClock.now < deadline
        try #require(condition(), expected)
    }

    private func find(_ identifier: String, in view: NSView) -> NSView? {
        descendants(of: view).first { $0.accessibilityIdentifier() == identifier }
    }

    private func descendants(of view: NSView) -> [NSView] {
        var pending = [view]
        var visited = Set<ObjectIdentifier>()
        var visible: [NSView] = []
        while let next = pending.popLast() {
            guard visited.insert(ObjectIdentifier(next)).inserted, !next.isHidden else { continue }
            visible.append(next)
            pending.append(contentsOf: next.subviews.reversed())
        }
        return visible
    }
}
#endif
