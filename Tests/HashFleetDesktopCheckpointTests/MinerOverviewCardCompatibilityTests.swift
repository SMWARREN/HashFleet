#if os(macOS)
import AppKit
import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

/// Real original card and real portable models, rendered by the offscreen AppKit backend.
/// This suite performs no discovery, HTTP calls, fleet operations or visible window actions.
@MainActor
@Suite(.serialized)
struct MinerOverviewCardCompatibilityTests {
    private func device(name: String = "Fixture miner") -> MinerDevice {
        MinerDevice(name: name, address: "miner-fixture.invalid")
    }

    private func info(_ updates: [String: JSONValue] = [:]) -> MinerInfo {
        var raw: [String: JSONValue] = [
            "ASICModel": .string("BM1370"), "hashRate": .number(1218),
            "temp": .number(70), "power": .number(18.5), "fanspeed": .number(60),
            "bestDiff": .string("1.2G"), "bestSessionDiff": .string("9.2M"),
            "activePoolIndex": .integer(0),
            "pools": .array([.object(["id": .integer(0), "url": .string("btc.solofury.com")])])
        ]
        raw.merge(updates) { _, new in new }
        return MinerInfo(raw: raw)
    }

    @Test func presentationUsesTheOriginalLoadingDemoAndLastKnownRules() {
        let loaded = MinerSnapshot(info: info())
        let empty = MinerSnapshot(info: nil)
        let failed = MinerSnapshot(info: nil, error: "Fixture timeout")
        let stale = MinerSnapshot(info: info(), error: "Fixture timeout")
        let reconnecting = MinerSnapshot(info: info(), isReconnecting: true)
        let waitingReconnect = MinerSnapshot(info: nil, error: "Fixture timeout", isReconnecting: true)
        let cases: [(MinerSnapshot?, Bool, Bool, FleetMinerPresentationState)] = [
            (nil, false, false, .loading), (empty, false, true, .loading),
            (failed, false, false, .unreachable), (stale, false, true, .stale),
            (loaded, false, false, .online), (loaded, false, true, .live),
            (reconnecting, false, false, .reconnecting), (waitingReconnect, false, true, .loading),
            (loaded, true, false, .sample), (failed, true, true, .sample)
        ]
        for (snapshot, demo, live, expected) in cases {
            #expect(MinerOverviewCard.resolvePresentation(snapshot: snapshot, isDemo: demo, isLive: live) == expected)
        }
    }

    @Test func originalDemoCardsKeepTheirReportedNamesReadingsAndBestShares() throws {
        let devices = DemoFleet.devices
        let snapshots = DemoFleet.snapshots(for: devices)
        for device in devices {
            let snapshot = try #require(snapshots[device.id])
            let info = try #require(snapshot.info)
            let rate = try #require(FleetFormat.sensor(info, keys: "hashRate", "hashrate"))
            let view = MinerOverviewCard(device: device, snapshot: snapshot, isDemo: true)
            let harness = DesktopCompatibilityHarness(view: view)
            harness.layout(width: 560, height: nil)
            let text = fields(in: harness.root).map(\.stringValue)
            #expect(text.contains(device.name))
            #expect(text.contains(info.asicModel))
            #expect(text.contains("Sample"))
            #expect(text.contains(FleetFormat.hashrate(rate)))
            #expect(text.contains(FleetFormat.hashrateUnit(rate)))
            if let best = MiningDifficultyFormat.short(info.raw["bestDiff"]) {
                #expect(text.contains("Best \(best)"))
            }
            #expect(!text.contains("Last known reading"))
            #expect(!text.contains(where: { $0.hasPrefix("Connection error:") }))
            #expect(!harness.window.isVisible)
        }
    }

    @Test func allFourCardModesUseTheSameVisibleMetricsAndIdentifiers() throws {
        let device = device()
        for compact in [false, true] {
            for numberFirst in [false, true] {
                let view = MinerOverviewCard(device: device, snapshot: MinerSnapshot(info: info()),
                                             isDemo: false, compact: compact, isLive: true, numberFirst: numberFirst)
                let harness = DesktopCompatibilityHarness(view: view)
                harness.layout(width: 560, height: nil)
                let text = fields(in: harness.root).map(\.stringValue)
                #expect(text.contains(device.name))
                #expect(text.contains("Live"))
                #expect(text.contains("Hot 70°C"))
                #expect(text.contains("Hashrate"))
                #expect(text.contains("BM1370") == (!compact && !numberFirst))
                #expect(text.contains("Fan speed") == !compact)
                #expect(text.contains("Temperature") == (!compact || numberFirst))
                #expect(text.contains("Power: 18.5 W") == (compact && !numberFirst))
                #expect(text.contains(where: { $0.hasPrefix("Best ") }) == (!numberFirst || !compact))
                #expect(descendants(in: harness.root).contains {
                    $0.accessibilityIdentifier() == "dashboard.card.status.\(device.id.uuidString)"
                })
                #expect(fields(in: harness.root).first { $0.stringValue == "Hot 70°C" }?.accessibilityLabel()
                        == "Running hot, 70 degrees Celsius")
                #expect(images(in: harness.root).count == 1, "The configured coin uses its original image, not ticker text")
                #expect(!text.contains("More readings"), "That control belongs to the unchanged parent caller")
            }
        }
    }

    @Test func loadingDoesNotInventZeroAndLoadedMissingDiffersFromExplicitZero() throws {
        let device = device()
        let harness = DesktopCompatibilityHarness(view: MinerOverviewCard(device: device, snapshot: nil, isDemo: false))
        harness.layout(width: 360, height: nil)
        let text = fields(in: harness.root).map(\.stringValue)
        let labels = descendants(in: harness.root).compactMap { $0.accessibilityLabel() }
        #expect(text.contains("Connecting") && text.contains("Waiting for first reading"))
        #expect(labels.contains("Loading hashrate"))
        #expect(labels.contains("Loading difficulty"))
        #expect(labels.contains("Loading ASIC model"))
        #expect(!text.contains("0") && !text.contains("Not reported"))
        #expect(!descendants(in: harness.root).contains { $0.accessibilityIdentifier() == "dashboard.fleetHashrate" })
        #expect(descendants(in: harness.root).contains {
            $0.accessibilityIdentifier() == "dashboard.bestRow.\(device.id.uuidString)"
        })

        let missing = MinerSnapshot(info: MinerInfo(raw: [:]))
        harness.layout(width: 360, height: nil,
                       view: MinerOverviewCard(device: device, snapshot: missing, isDemo: false))
        let missingText = fields(in: harness.root).map(\.stringValue)
        #expect(missingText.filter { $0 == "Not reported" }.count == 4)
        #expect(!missingText.contains("Waiting for first reading"))
        #expect(!missingText.contains(where: { $0.hasPrefix("Best ") }))

        let zero = MinerInfo(raw: ["hashRate": .number(0), "temp": .number(0), "power": .number(0),
                                  "fanspeed": .number(0), "bestDiff": .integer(0)])
        harness.layout(width: 360, height: nil,
                       view: MinerOverviewCard(device: device, snapshot: MinerSnapshot(info: zero), isDemo: false))
        let zeroText = fields(in: harness.root).map(\.stringValue)
        #expect(zeroText.contains(FleetFormat.hashrate(0)))
        #expect(zeroText.contains("0 °C") && zeroText.contains("0.0 W") && zeroText.contains("0%"))
        #expect(zeroText.contains("Best 0"))
        #expect(!zeroText.contains("Not reported"))
    }

    @Test func staleReconnectAndHTTPFallbackWarningsKeepTheOriginalPrecedence() throws {
        let device = device()
        func card(_ snapshot: MinerSnapshot, demo: Bool = false, liveError: String? = "Fixture socket failure") -> MinerOverviewCard {
            MinerOverviewCard(device: device, snapshot: snapshot, isDemo: demo, isLive: true,
                              liveConnectionError: liveError)
        }
        let stale = MinerSnapshot(info: info(), error: "Fixture timeout")
        let harness = DesktopCompatibilityHarness(view: card(stale))
        harness.layout(width: 420, height: nil)
        var text = fields(in: harness.root).map(\.stringValue)
        #expect(text.contains("Unreachable") && text.contains("Connection error: Fixture timeout"))
        #expect(text.contains("Last known reading"))
        #expect(!text.contains("Live monitoring unavailable · using HTTP refresh"))
        #expect(!text.contains("Hot 70°C"))
        #expect(descendants(in: harness.root).contains {
            $0.accessibilityIdentifier() == "dashboard.miner.error.\(device.id.uuidString)"
        })

        harness.layout(width: 420, height: nil, view: card(MinerSnapshot(info: info(), isReconnecting: true)))
        text = fields(in: harness.root).map(\.stringValue)
        #expect(text.contains("Reconnecting…") && text.contains("Last known reading"))
        #expect(!text.contains(where: { $0.hasPrefix("Connection error:") || $0.hasPrefix("Live monitoring") }))
        harness.layout(width: 420, height: nil, view: card(MinerSnapshot(info: info())))
        text = fields(in: harness.root).map(\.stringValue)
        #expect(text.contains("Live monitoring unavailable · using HTTP refresh"))
        #expect(!text.contains("Last known reading"))
        #expect(descendants(in: harness.root).contains {
            $0.accessibilityIdentifier() == "dashboard.miner.liveError.\(device.id.uuidString)"
        })
        harness.layout(width: 420, height: nil, view: card(stale, demo: true))
        text = fields(in: harness.root).map(\.stringValue)
        #expect(text.contains("Sample"))
        #expect(!text.contains("Last known reading") && !text.contains(where: { $0.hasPrefix("Connection error:") }))
    }

    @Test func reportedNoticeTitlesSuppressionAndSnoozeExpiryRemainLive() async throws {
        let device = device()
        let suite = "app.hashfleet.tests.card.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let paused = info(["miningPaused": .bool(true)])
        func card(_ info: MinerInfo, error: String? = nil, reconnecting: Bool = false) -> MinerOverviewCard {
            MinerOverviewCard(device: device, snapshot: MinerSnapshot(info: info, error: error, isReconnecting: reconnecting),
                              isDemo: false, noticeDefaults: defaults)
        }
        let harness = DesktopCompatibilityHarness(view: card(paused))
        harness.layout(width: 420, height: nil)
        #expect(fields(in: harness.root).contains { $0.stringValue == "Mining paused · see details" })
        harness.layout(width: 420, height: nil, view: card(info(["isUsingFallbackStratum": .bool(true)])))
        #expect(fields(in: harness.root).contains { $0.stringValue == "Mining fallback · see details" })
        harness.layout(width: 420, height: nil, view: card(info(["hardware_fault": .string("Fixture warning")])))
        #expect(fields(in: harness.root).contains { $0.stringValue == "Miner status notice · see details" })
        for (error, reconnecting) in [(String?("Fixture timeout"), false), (nil, true)] {
            harness.layout(width: 420, height: nil, view: card(paused, error: error, reconnecting: reconnecting))
            #expect(!fields(in: harness.root).contains { $0.stringValue.contains("see details") })
        }

        MinerNoticeSnoozeStore.snooze(for: device.id,
            at: Date().addingTimeInterval(-MinerNoticeSnoozeStore.duration + 0.3), defaults: defaults)
        let snoozed = DesktopCompatibilityHarness(view: card(paused))
        snoozed.layout(width: 420, height: nil)
        #expect(!fields(in: snoozed.root).contains { $0.stringValue.contains("see details") })
        // The original task must actually wake and change @State, not just initialize it.
        try await Task.sleep(for: .milliseconds(550))
        snoozed.layout(width: 420, height: nil)
        #expect(!MinerNoticeSnoozeStore.isSnoozed(for: device.id, defaults: defaults))
        #expect(fields(in: snoozed.root).contains { $0.stringValue == "Mining paused · see details" })
        #expect(!snoozed.window.isVisible)
    }

    @Test func combinedAccessibilityContainsSpokenUnitsAndOriginalNavigationHint() throws {
        let device = device()
        let harness = DesktopCompatibilityHarness(view: MinerOverviewCard(device: device,
            snapshot: MinerSnapshot(info: info()), isDemo: false, isLive: true))
        harness.layout(width: 560, height: nil)
        let group = try #require(descendants(in: harness.root).first {
            $0.accessibilityHelp() == "Open miner details and controls"
        })
        let spoken = try #require(group.accessibilityLabel())
        #expect(spoken.contains(device.name) && spoken.contains("Live"))
        #expect(spoken.contains("Hashrate"))
        #expect(spoken.contains("\(FleetFormat.hashrate(1218)) \(FleetFormat.hashrateUnit(1218))"))
        #expect(spoken.contains("Temperature, 70 degrees Celsius"))
        #expect(spoken.contains("Power, 18.5 watts") && spoken.contains("Fan speed, 60 percent"))
        #expect(spoken.components(separatedBy: "Power").count == 2,
                "The metric title is decorative when its value already speaks the title and unit")
        #expect(spoken.components(separatedBy: FleetFormat.hashrateUnit(1218)).count == 2,
                "The visible hashrate unit must be spoken once, not duplicated")
        #expect(spoken.contains("Running hot, 70 degrees Celsius"))
        #expect(group.accessibilityChildren()?.isEmpty == true)
        #expect(!group.acceptsFirstResponder)
        #expect(!spoken.contains("btc.solofury.com") && !spoken.contains(device.address))
    }

    @Test func narrowAndLargeTextReflowWithoutDuplicateReadingsOrClipping() throws {
        let device = device(name: "Fixture miner with a long accessible display name")
        for numberFirst in [false, true] {
            let view = MinerOverviewCard(device: device, snapshot: MinerSnapshot(info: info()),
                                         isDemo: false, isLive: true, numberFirst: numberFirst)
            let harness = DesktopCompatibilityHarness(view: view)
            for (width, scale) in [(560.0, 1.0), (244, 1), (320, 1.8), (560, 1)] {
                harness.layout(width: width, height: nil, textScale: scale)
                let text = fields(in: harness.root)
                #expect(text.filter { $0.stringValue == "Hashrate" }.count == 1)
                #expect(text.filter { $0.stringValue == FleetFormat.hashrate(1218) }.count == 1)
                #expect(text.filter { $0.stringValue == device.name }.count == 1)
                for field in text {
                    let parent = try #require(field.superview)
                    let rect = parent.convert(field.alignmentRect(forFrame: field.frame), to: harness.root)
                    #expect(rect.minX >= -0.5 && rect.maxX <= width + 0.5,
                            "Out-of-bounds original card reading \(field.stringValue): \(rect)")
                    #expect(rect.height > 0)
                }
            }
        }
    }

    @Test func nativeHashratePairKeepsSixPointSpacingAndTheActualTextBaselines() throws {
        let view = DesktopMinerCardBaseline(
            value: DesktopReadingText(text: "1.218", oneLine: true).fleetFont(.title, weight: .semibold),
            unit: DesktopReadingText(text: "TH/s", oneLine: true).fleetFont(.subheadline, weight: .medium),
            spacing: 6
        )
        let harness = DesktopCompatibilityHarness(view: view)
        for scale in [1.0, 1.8] {
            harness.layout(width: 500, height: nil, textScale: scale)
            let text = fields(in: harness.root)
            let number = try #require(text.first { $0.stringValue == "1.218" })
            let unit = try #require(text.first { $0.stringValue == "TH/s" })
            let a = try #require(number.superview).convert(number.alignmentRect(forFrame: number.frame), to: harness.root)
            let b = try #require(unit.superview).convert(unit.alignmentRect(forFrame: unit.frame), to: harness.root)
            let af = try #require(number.font)
            let bf = try #require(unit.font)
            #expect(abs(b.minX - a.maxX - 6) <= 0.5)
            // AppKit containers are unflipped. Convert each typographic baseline, not
            // the top-oriented layout offset, into the root's native coordinates.
            let numberBaseline = harness.root.isFlipped ? a.maxY + af.descender : a.minY - af.descender
            let unitBaseline = harness.root.isFlipped ? b.maxY + bf.descender : b.minY - bf.descender
            #expect(abs(numberBaseline - unitBaseline) <= 1)
        }
    }

    @Test func originalCoinAssetsAndMiningContextNeverLeakPoolCredentialsOrGuessAnActiveCoin() throws {
        for coin in MiningPoolCoin.allCases {
            let url = try #require(DesktopMinerCoinIcon.resourceURL(for: coin))
            #expect(url.lastPathComponent == DesktopMinerCoinIcon.resourceName(for: coin) + ".png")
            let data = try Data(contentsOf: url)
            #expect(Array(data.prefix(8)) == [137, 80, 78, 71, 13, 10, 26, 10])
            let decoded = try #require(NSBitmapImageRep(data: data))
            #expect(decoded.pixelsWide > 0 && decoded.pixelsHigh > 0)
            let icon = DesktopCompatibilityHarness(view: DesktopMinerCoinIcon(coin: coin, ticker: coin.ticker, size: 22))
            icon.layout(width: 22, height: nil)
            #expect(images(in: icon.root).count == 1)
            #expect(fields(in: icon.root).isEmpty)
            #expect(descendants(in: icon.root).contains { $0.layer?.masksToBounds == true && $0.layer?.cornerRadius == 11 })
        }
        let context = MinerMiningContext.resolve(info: info())
        #expect(context.coinLabel == "BTC" && context.providerLabel == "SoloFury")
        let row = MinerMiningContextRow(context: context, isLastKnown: true, identifier: "fixture.miningContext")
        let harness = DesktopCompatibilityHarness(view: row)
        harness.layout(width: 320, height: nil)
        let field = try #require(fields(in: harness.root).first)
        #expect(field.stringValue == "SoloFury")
        #expect(field.accessibilityIdentifier() == "fixture.miningContext")
        #expect(field.accessibilityLabel() == "Mining context, BTC · SoloFury, Active · Slot 0, Last known")
        #expect(MinerMiningContext.resolve(info: info(["primaryPoolIndex": .integer(0)])).routeLabel == "Active · Primary")
        let invalidActive = info(["activePoolIndex": .integer(7)])
        #expect(MinerMiningContext.resolve(info: invalidActive).pool == nil)
        #expect(MinerMiningContext.resolve(info: nil).headline == "Pool not reported")
    }

    private func descendants(in view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants(in: $0) }
    }
    private func fields(in view: NSView) -> [NSTextField] { descendants(in: view).compactMap { $0 as? NSTextField } }
    private func images(in view: NSView) -> [NSImageView] { descendants(in: view).compactMap { $0 as? NSImageView } }
}
#endif
