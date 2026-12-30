import HashFleetCore
import Testing
#if SWIFT_PACKAGE
@testable import HashFleetDesktopCompatibility
#else
@testable import HashFleetMac
#endif

struct FleetSidebarRowTests {
    @Test func copyKeepsTheAddressButBrowserUsesTheValidatedDeviceURL() {
        let device = MinerDevice(name: "Example", address: "HTTPS://Miner-Demo.Invalid:443/")
        let commands = FleetMinerRowCommands(device: device)
        #expect(commands.address == device.address)
        #expect(commands.webInterface?.absoluteString == "https://miner-demo.invalid")
    }

    @Test func invalidAddressCannotBecomeABrowserCommand() {
        let device = MinerDevice(name: "Example", address: "miner-demo.invalid/extra")
        let commands = FleetMinerRowCommands(device: device)
        #expect(commands.address == device.address)
        #expect(commands.webInterface == nil)
    }

    @Test func firstChangeArmsThePulseAndOnlySubsequentChangesAnimate() {
        var transition = FleetStatusTransition()
        let states = [true, true, false, false, true, true, false]
        let pulses = zip(states, states.dropFirst()).map {
            transition.recordChange(from: $0.0, to: $0.1, animationsEnabled: true)
        }
        #expect(pulses == [false, false, false, true, false, true])
    }

    @Test func reducedMotionDoesNotQueueAPulse() {
        var transition = FleetStatusTransition()
        let states = [(false, true, true), (true, false, false), (false, false, true), (false, true, true)]
        let pulses = states.map { transition.recordChange(from: $0.0, to: $0.1, animationsEnabled: $0.2) }
        #expect(pulses == [false, false, false, true])
    }

    #if SWIFT_PACKAGE
    @Test func compressedReadingsHaveTheSameThreeQuarterFontFloorAsTheMac() {
        #expect(DesktopReadingText.scale(available: 90, ideal: 80, minimum: 0.75) == 1)
        #expect(DesktopReadingText.scale(available: 70, ideal: 80, minimum: 0.75) == 0.875)
        #expect(DesktopReadingText.scale(available: 40, ideal: 80, minimum: 0.75) == 0.75)
        #expect(DesktopReadingText.scale(available: 40, ideal: 0, minimum: 0.75) == 1)
    }
    #endif
}
