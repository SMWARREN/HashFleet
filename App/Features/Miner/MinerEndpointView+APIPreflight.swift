#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
extension MinerEndpointView {
    var apiPreflightPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "API preflight capabilities", deviceName: device.name,
                                  symbol: "checklist", identifier: "endpoint.preflight.title")

                if let error = model.error {
                    readEndpointFailure(title: "Preflight check failed",
                                        guidance: "Check the miner connection and whether its firmware supports this request.",
                                        reason: error, buttonTitles: ("Retry check", "Checking…"),
                                        identifier: "endpoint.preflight.failure") {
                        preflightRequestContext
                    }
                } else {
                    apiPreflightRequest
                    if let result = model.preflightResult {
                        apiPreflightResponse(result)
                    }
                }

                readEndpointRequestOptions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var preflightRequestContext: some View {
        readEndpointRequestContext("\(endpoint.method) \(endpoint.path)",
                                   target: "Target · \(device.address)",
                                   identifier: "endpoint.preflight")
    }

    private var apiPreflightRequest: some View {
        readEndpointPanel {
            MinerToolCommand {
                preflightRequestContext
                readEndpointButton(title: "Check capabilities", reloadTitle: "Check again", pendingTitle: "Checking…")
            }

            Text(store.isDemo ? "Preflight checks are unavailable in demo mode." :
                 "Inspect the API methods and browser access rules reported by the miner.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func apiPreflightResponse(_ result: MinerAPIPreflightResult) -> some View {
        readEndpointPanel {
            MinerAPIPreflightSummary(reading: MinerAPIPreflightReading(result))

            if result.body.isEmpty {
                Text("No response body")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("endpoint.preflight.noBody")
            } else {
                Divider().overlay(FleetTheme.separator)
                readEndpointRawResponse("endpoint.preflight.responseBody", title: "Response body")
            }
        }
    }
}
#endif

/// Presentation values only. The desktop page never retains a firmware response body.
struct MinerAPIPreflightReading {
    enum Field: String, CaseIterable, Identifiable {
        case methods, browserMethods, origin, headers

        var id: String { rawValue }

        func value(in result: MinerAPIPreflightResult) -> String? {
            switch self {
            case .methods: result.allowedMethods
            case .browserMethods: result.crossOriginMethods
            case .origin: result.allowedOrigin
            case .headers: result.allowedRequestHeaders
            }
        }
    }

    let statusCode: Int?
    let hasCapabilityHeaders: Bool
    private let values: [Field: String]

    init(_ result: MinerAPIPreflightResult) {
        statusCode = result.statusCode
        let reported = Field.allCases.compactMap { field in field.value(in: result).map { (field, $0) } }
        hasCapabilityHeaders = !reported.isEmpty
        #if HASHFLEET_DESKTOP_ADAPTER
        values = Dictionary(uniqueKeysWithValues: reported.compactMap { field, value in
            Self.safeValue(value, for: field).map { (field, $0) }
        })
        #else
        values = Dictionary(uniqueKeysWithValues: reported)
        #endif
    }

    subscript(_ field: Field) -> String? { values[field] }

    #if HASHFLEET_DESKTOP_ADAPTER
    private static let methods: Set<String> = ["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS", "CONNECT", "TRACE"]
    private static let requestHeaders = Dictionary(uniqueKeysWithValues: [
        "Accept", "Accept-Language", "Authorization", "Content-Language", "Content-Type", "If-Match",
        "If-Modified-Since", "If-None-Match", "Origin", "X-Requested-With", "*"
    ].map { ($0.lowercased(), $0) })

    static func safeValue(_ raw: String, for field: Field) -> String? {
        // Do not admit arbitrary text just because it arrived under a known header name.
        guard raw.utf8.count <= 512, raw.utf8.allSatisfy({ (32...126).contains($0) || $0 == 9 }) else { return nil }
        switch field {
        case .origin:
            if raw == "*" || raw == "null" { return raw }
            guard raw.hasPrefix("http://") || raw.hasPrefix("https://"),
                  let url = try? MinerDevice(name: "", address: raw).validatedURL(),
                  url.absoluteString == raw else { return nil }
            return raw
        case .methods, .browserMethods, .headers:
            let tokens = raw.split(separator: ",").compactMap { slice -> String? in
                let token = slice.trimmingCharacters(in: .whitespaces)
                if field == .headers { return requestHeaders[token.lowercased()] }
                return methods.contains(token) || (field == .browserMethods && token == "*") ? token : nil
            }
            var seen = Set<String>()
            let values = tokens.filter { seen.insert($0).inserted }
            return values.isEmpty ? nil : values.joined(separator: ", ")
        }
    }
    #endif
}

struct MinerAPIPreflightSummary: View {
    let reading: MinerAPIPreflightReading
    #if HASHFLEET_DESKTOP_ADAPTER
    private typealias FieldTitle = String
    #else
    private typealias FieldTitle = LocalizedStringKey
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        let reported = MinerAPIPreflightReading.Field.allCases.filter { reading[$0] != nil }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: headerAlignment, spacing: 8) {
                #if HASHFLEET_DESKTOP_ADAPTER
                Text("Preflight response")
                    .fleetFont(.headline)
                    .fleetOverviewID("endpoint.preflight.result", heading: true)
                #else
                Label {
                    Text(reading.statusCode == nil ? "Firmware status" : "Preflight response")
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(FleetTheme.positive)
                        .accessibilityHidden(true)
                }
                .fleetFont(.headline)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(reading.statusCode == nil ? "Firmware status" : "Preflight response")
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("endpoint.preflight.result")
                #endif

                if let status = reading.statusCode {
                    Spacer(minLength: 0)
                    Text("HTTP \(status.formatted(.number.grouping(.never)))")
                        .fleetFont(.caption, weight: .semibold, design: .monospaced)
                        .fleetOverviewInk(FleetTheme.positive)
                        #if HASHFLEET_DESKTOP_ADAPTER
                        .fleetOverviewID("endpoint.preflight.status")
                        .fleetCard(padding: 5, fill: FleetTheme.positive.opacity(0.10), borderWidth: 0, cornerRadius: 10)
                        #else
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(FleetTheme.positive.opacity(0.10), in: Capsule())
                        .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: true)
                        .accessibilityIdentifier("endpoint.preflight.status")
                        #endif
                }
            }

            #if HASHFLEET_DESKTOP_ADAPTER
            if reported.isEmpty {
                Text(reading.hasCapabilityHeaders ? "No recognized capability values" : "No capability headers reported")
                    .fleetFont(.subheadline, weight: .medium)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fleetOverviewID("endpoint.preflight.noHeaders")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fleetCard(padding: 10, fill: FleetTheme.raised, borderWidth: 0, cornerRadius: 10)
            } else {
                DesktopAdaptiveGrid(reported, minimumWidth: 132, columnSpacing: 8, rowSpacing: 8, maximumColumns: 2) {
                    fieldTile($0)
                }
            }
            Text("Only recognized values are shown. This check does not enable writes.")
                .fleetFont(.caption)
                .fleetOverviewInk(FleetTheme.secondary)
            #else
            if reading.statusCode == nil {
                Label("This firmware uses its status API for the check.", systemImage: "cpu")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("This firmware uses its status API for the check.")
                    .accessibilityIdentifier("endpoint.preflight.firmwareStatus")
            } else if reported.isEmpty {
                Label("No capability headers reported", systemImage: "list.bullet.rectangle")
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("No capability headers reported")
                    .accessibilityIdentifier("endpoint.preflight.noHeaders")
            } else {
                FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: 132, spacing: 8) {
                    ForEach(reported) { fieldTile($0) }
                }
            }
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
        #endif
    }

    private var headerAlignment: VerticalAlignment {
        #if HASHFLEET_DESKTOP_ADAPTER
        .top
        #else
        .firstTextBaseline
        #endif
    }

    private func title(for field: MinerAPIPreflightReading.Field) -> FieldTitle {
        switch field {
        case .methods: "HTTP methods"
        case .browserMethods: "Cross-origin methods"
        case .origin: "Allowed origin"
        case .headers: "Allowed request headers"
        }
    }

    @ViewBuilder private func fieldTile(_ field: MinerAPIPreflightReading.Field) -> some View {
        if let value = reading[field] {
            let id = "endpoint.preflight.header.\(field.id)"
            VStack(alignment: .leading, spacing: 5) {
                #if HASHFLEET_DESKTOP_ADAPTER
                if field == .origin && value != "*" && value != "null" {
                    FleetSensitiveValue(title: title(for: field), value: value, identifier: id)
                } else {
                    fieldText(field, value: value, id: id)
                }
                #else
                fieldText(field, value: value, id: id)
                #endif
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .fleetCard(padding: 10, fill: FleetTheme.canvas, borderWidth: 0, cornerRadius: 10)
            #else
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(10)
            .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 10))
            #endif
        }
    }

    @ViewBuilder private func fieldText(_ field: MinerAPIPreflightReading.Field, value: String, id: String) -> some View {
        Text(title(for: field))
            .fleetFont(.caption, weight: .medium)
            .fleetOverviewInk(FleetTheme.secondary)
        Text(value)
            .fleetFont(.footnote, weight: .semibold, design: .monospaced)
            #if !HASHFLEET_DESKTOP_ADAPTER
            .textSelection(.enabled)
            #endif
            .fleetOverviewID(id)
    }
}
