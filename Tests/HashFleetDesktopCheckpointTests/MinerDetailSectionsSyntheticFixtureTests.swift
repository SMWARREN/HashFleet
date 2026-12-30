#if os(macOS)
import AppKit
import AppKitBackend
import Testing
@testable import HashFleetDesktopCompatibility

/// Synthetic desktop-only exercise of the original detail section function names.
/// The demo store denies all requests, external pool data is disabled, and no runtime starts.
@MainActor
@Suite(.serialized)
struct MinerDetailSectionsSyntheticFixtureTests {
    @Test func originalFirmwareIdentityAndPoolSectionsRenderStoredFixtureOnly() throws {
        let resources = DesktopDemoResources()
        let device = try #require(resources.store.devices.first)
        let detail = MinerDetailView(device: device, store: resources.store, insights: resources.insights)
        let harness = DesktopCompatibilityHarness(view: detail)
        harness.layout(width: 980, height: 900)
        let button = try #require(descendants(in: harness.root).first {
            $0.accessibilityIdentifier() == "detail.poolsDisclosure"
        } as? NSCustomButton)
        #expect(button.accessibilityValue() as? String == "Collapsed")
        #expect(button.accessibilityPerformPress())
        harness.layout(width: 980, height: 900)
        #expect(button.accessibilityValue() as? String == "Expanded")

        let text = descendants(in: harness.root).compactMap { ($0 as? NSTextField)?.stringValue }
        let identifiers = descendants(in: harness.root).compactMap { $0.accessibilityIdentifier() }
        #expect(identifiers.contains("detail.firmwareTelemetry"))
        #expect(identifiers.contains("detail.identityDisclosure"))
        #expect(identifiers.contains("minerPools.card"))
        #expect(text.contains("Firmware telemetry"))
        #expect(text.contains("Identity & firmware"))
        #expect(text.contains("Pool status"))
        let writeNotice = try #require(descendants(in: harness.root).first {
            $0.accessibilityIdentifier() == "detail.controlsUnavailable"
        })
        #expect(descendants(in: writeNotice).contains {
            ($0 as? NSTextField)?.stringValue == "Device-setting changes are not available on Windows yet."
        })
        #expect(!text.contains(device.address))
        #expect(!text.contains("Apply settings"))
        #expect(!identifiers.contains("detail.rename"))
        #expect(!identifiers.contains("detail.removeFromFleet"))
        #expect(!harness.window.isVisible)
    }

    private func descendants(in view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants(in: $0) }
    }
}
#endif
