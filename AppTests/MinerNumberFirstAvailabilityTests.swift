import Foundation
import SwiftUI
import Testing
import HashFleetCore
@testable import HashFleet

@Suite
@MainActor
struct MinerNumberFirstAvailabilityTests {
    private var reported: [String: JSONValue] {
        ["hostname": .string("fixture"), "version": .string("v0.0.1"),
         "autofanspeed": .bool(true), "temptarget": .integer(62),
         "frequency": .integer(500), "coreVoltage": .integer(1050)]
    }

    private func availability(
        _ fields: [String: JSONValue], info: MinerProbeStatus = .supported,
        settings: MinerProbeStatus = .supported, firmware: MinerProbeStatus = .supported,
        actions: [MinerDetailQuickAction: MinerProbeStatus] = [:]
    ) -> MinerNumberFirstAvailability {
        .init(info: .init(raw: fields), infoStatus: info, settingsStatus: settings, firmwareStatus: firmware,
              actionStatuses: actions)
    }

    @Test func onlyIndividuallySupportedActionsAppearInOriginalOrder() {
        let mixed: [MinerDetailQuickAction: MinerProbeStatus] = [
            .restart: .supported, .identify: .supported, .pause: .failed(message: "HTTP 403"),
            .resume: .unsupported(statusCode: 405)
        ]
        #expect(availability(reported).quickActions.isEmpty)
        #expect(availability(reported, settings: .notChecked, actions: mixed).quickActions == [.identify, .restart])
        #expect(availability(reported, info: .notChecked, actions: mixed).quickActions.isEmpty)
        #expect(availability(["error": .string("invalid")], actions: mixed).quickActions.isEmpty)
    }

    @Test func eachSurfaceRequiresItsOwnEvidence() {
        let sample = NumberFirstPreview.minerFirmwareNotice
        let supported = availability(reported)
        #expect(supported.cooling && supported.tuning && supported.rawAPI)
        #expect(supported.firmwareUpdate(sample)?.latestVersion == "v0.0.2")

        for unknownOrDenied: MinerProbeStatus in [.notChecked, .failed(message: "HTTP 403"), .unsupported(statusCode: 405)] {
            let readOnly = availability(reported, settings: unknownOrDenied, firmware: unknownOrDenied)
            #expect(readOnly.rawAPI)
            #expect(!readOnly.cooling && !readOnly.tuning && readOnly.firmwareUpdate(sample) == nil)

            let noInfo = availability(reported, info: unknownOrDenied)
            #expect(!noInfo.rawAPI && !noInfo.cooling && !noInfo.tuning && noInfo.firmwareUpdate(sample) == nil)
        }

        let noFirmware = availability(reported, firmware: .notChecked)
        #expect(noFirmware.cooling && noFirmware.tuning && noFirmware.firmwareUpdate(sample) == nil)
        #expect(!availability(["error": .string("unauthorized")]).rawAPI)
    }

    @Test func settingsRequireValidReportedConfiguration() {
        var fields = reported
        fields["temptarget"] = nil
        fields["fanrpm"] = .integer(3100)
        #expect(!availability(fields).cooling && availability(fields).tuning)
        fields["autofanspeed"] = .bool(false)
        fields["manualFanSpeed"] = .integer(0)
        #expect(availability(fields).cooling)
        fields["frequency"] = nil
        fields["actualFrequency"] = .integer(500)
        #expect(availability(fields).cooling && !availability(fields).tuning)

        for invalid: JSONValue in [.integer(-1), .integer(101), .string("unknown")] {
            fields["manualFanSpeed"] = invalid
            #expect(!availability(fields).cooling)
        }
        fields = reported
        fields["coreVoltage"] = .integer(0)
        #expect(!availability(fields).tuning && availability(fields).cooling)
    }

    @Test func firmwareExampleNeedsAMatchingCurrentVersionAndNewerRelease() {
        let supported = availability(reported)
        #expect(supported.firmwareUpdate(nil) == nil)
        for (current, latest, failed) in [
            ("v0.0.0", "v0.0.2", false), ("v0.0.1", "v0.0.1", false), ("v0.0.1", "v0.0.2", true)
        ] {
            let notice = FirmwareUpdateNotice(currentVersion: current,
                releases: [FirmwareRelease(version: latest, url: nil)], checkedAt: .now, checkFailed: failed)
            #expect(supported.firmwareUpdate(notice) == nil)
        }
    }

    @Test func settingsHubPreservesOrderAndRequiresCategoryEvidence() {
        var fields = reported.merging([
            "statsFrequency": .integer(30), "rotation": .integer(90),
            "displayTimeout": .integer(-1), "invertscreen": .integer(0),
            "stratumURL": .string("pool.example"), "fallbackStratumURL": .string("backup.example"),
            "primaryPoolIndex": .integer(0), "secondaryPoolIndex": .integer(1),
            "pools": .array([.object(["stratumURL": .string("pool.example")])])
        ]) { _, new in new }
        let example = availability(fields)
        #expect(example.settingsCategories() == [.general, .pools, .display, .cooling, .tuning])
        #expect(example.showsSettingsHub(in: .essentials))
        #expect(example.showsSettingsHub(in: .full))

        fields["displayTimeout"] = .number(1.5)
        fields["statsFrequency"] = .integer(-1)
        fields["pools"] = .array([])
        #expect(availability(fields).settingsCategories() == [.cooling, .tuning])
    }

    @Test func essentialsCanShowReportedPoolRolesWithoutAdvancedAliasesOrAnAssignedFallback() {
        let modern: [String: JSONValue] = [
            "primaryPoolIndex": .integer(5), "secondaryPoolIndex": .integer(-1),
            "pools": .array([.object(["id": .integer(5), "stratumURL": .string("pool.example")])])
        ]
        let legacy: [String: JSONValue] = ["stratumURL": .string("pool.example")]
        for shape in [modern, legacy] {
            let fields = reported.merging(shape) { _, new in new }
            let example = availability(fields)
            #expect(example.settingsCategories(usesEssentialsPools: true).contains(.pools))
            #expect(!example.settingsCategories().contains(.pools))
            #expect(!availability(fields, settings: .unsupported(statusCode: 405))
                .settingsCategories(usesEssentialsPools: true).contains(.pools))
        }
    }

    @Test func settingsHubKeepsIndependentReadOnlyTools() {
        let denied = availability(reported, settings: .failed(message: "HTTP 403"), firmware: .notChecked)
        #expect(denied.settingsCategories().isEmpty)
        #expect(!denied.showsSettingsHub(in: .essentials))
        #expect(denied.showsSettingsHub(in: .full))
        #expect(denied.firmwareUpdate(NumberFirstPreview.minerFirmwareNotice) == nil)
        #expect(!availability(reported, info: .notChecked).showsSettingsHub(in: .full))
    }
}
