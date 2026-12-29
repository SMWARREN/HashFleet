#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif

struct FleetEnergyView: View {
    let store: FleetStore
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var desktopTextScale
    @State private var refreshMoment = Date()
    #else
    @Environment(\.dynamicTypeSize) private var typeSize
    #endif
    @State private var settings: FleetEnergySettings
    @State private var rateText: String
    @State private var currency: String
    @State private var feedback: RateFeedback?
    @State private var showsTelemetrySettings = false
    private let onOpenTelemetryPreferences: (() -> Void)?
    private let allowsSavedTelemetry: Bool
    #if HASHFLEET_DESKTOP_ADAPTER
    @State private var editingRate = false
    #else
    @FocusState private var editingRate: Bool
    #endif
    private let rateAnchor = "energy.rateField"

    private enum RateFeedback {
        case saved
        case invalid(String)
    }

    init(store: FleetStore, allowsSavedTelemetry: Bool = false, onOpenTelemetryPreferences: (() -> Void)? = nil) {
        self.store = store
        self.allowsSavedTelemetry = allowsSavedTelemetry
        self.onOpenTelemetryPreferences = onOpenTelemetryPreferences
        let settings = FleetEnergySettings(defaults: store.defaults)
        #if HASHFLEET_DESKTOP_ADAPTER
        _settings = State(wrappedValue: settings)
        _currency = State(wrappedValue: settings.currency)
        _rateText = State(wrappedValue: settings.rate.map {
            FleetEnergySettings.editableRate($0)
        } ?? "")
        #else
        _settings = State(initialValue: settings)
        _currency = State(initialValue: settings.currency)
        _rateText = State(initialValue: settings.rate.map {
            FleetEnergySettings.editableRate($0)
        } ?? "")
        #endif
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let _ = refreshMoment
        energyForm(FleetEnergyEstimate.capture(store: store))
            .background(FleetTheme.canvas)
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(10))
                    guard !Task.isCancelled else { return }
                    refreshMoment = .now
                }
            }
        #else
        TimelineView(.periodic(from: .now, by: 10)) { _ in
            energyForm(FleetEnergyEstimate.capture(store: store))
                .fleetRevealEditingField(editingRate ? rateAnchor : nil)
                .scrollContentBackground(.hidden)
                .background(FleetTheme.canvas)
        }
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("Electricity estimates") }
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showsTelemetrySettings) {
            FleetPreferencesView(preferences: store.preferences, store: store, entryFocus: .telemetryStorage)
        }
        .fleetEditingDone(editingRate, identifier: "energy.keyboardDone") { editingRate = false }
        .accessibilityIdentifier("energy.view")
        .fleetPerformanceScreen("Electricity estimates")
        #endif
    }

    private func energyForm(_ estimate: FleetEnergyEstimate) -> some View {
        FleetSettingsForm(minimumRows: 1) {
            projectionHero(estimate)
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopSettingsPair { rateSection } second: { loadSection(estimate) }
            #else
            rateSection
            loadSection(estimate)
            #endif
            FleetEnergyHistorySection(store: store, rate: settings.rate, currency: settings.currency,
                                      onOpenTelemetrySettings: telemetrySettingsAction, allowsSavedTelemetry: allowsSavedTelemetry)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fleetSectionFullWidth()
                #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetOverviewID("energy.view")
        #endif
    }

    private var telemetrySettingsAction: (() -> Void)? {
        #if HASHFLEET_DESKTOP_ADAPTER
        onOpenTelemetryPreferences
        #else
        return { showsTelemetrySettings = true }
        #endif
    }

    @ViewBuilder private func projectionHero(_ estimate: FleetEnergyEstimate) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetSettingsSection {
            FleetSettingsRow(showsSeparator: false) {
                DesktopOverviewAxis(stacked: desktopTextScale >= FleetTypography.expandedTextScale,
                                    rowSpacing: 12, stackSpacing: 12) {
                    projectionContent(estimate)
                    if desktopTextScale < FleetTypography.expandedTextScale {
                        DesktopBundledArtwork(resource: "FleetEnergyArt", width: 125, height: 95)
                    }
                }
            }
        }.fleetSettingsSectionIdentifier("energy.introSection")
        #else
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            layout {
                projectionContent(estimate)
                Image("FleetEnergyArt")
                    .resizable()
                    .scaledToFit()
                    .frame(width: FleetLayout.isMac ? 125 : 76, height: FleetLayout.isMac ? 95 : 72)
                    .background(FleetTheme.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 17))
                    .accessibilityHidden(true)
            }
            .padding(FleetLayout.isMac ? 22 : 17)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        }
        .fleetSettingsSectionIdentifier("energy.introSection")
        .fleetSectionFullWidth()
        #endif
    }

    private func projectionContent(_ estimate: FleetEnergyEstimate) -> some View {
        let cost = money(estimate.dailyCost(rate: settings.rate))
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Estimated daily cost")
                    .fleetFont(.subheadline, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.secondary)
                Text(cost)
                    .fleetFont(settings.rate == nil || estimate.dailyKWh == nil ? .title2 : .largeTitle, weight: .bold)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .monospacedDigit()
                    .fleetNumericUpdate(cost)
                    #endif
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .accessibilityElement(children: .combine)
            #endif
            .fleetTourTarget("guide.dailyCost")
            .fleetOverviewID("energy.dailyCostValue", heading: true)

            Text(projectionDetail(estimate))
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
            if estimate.isDemo { rateNotice("Demo / simulated power", symbol: "flask") }
            if estimate.reportingCount > 0 && estimate.reportingCount < estimate.deviceCount {
                rateNotice("Partial power coverage", symbol: "exclamationmark.circle")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func rateNotice(_ title: String, symbol: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Text(title).fleetFont(.caption, weight: .semibold).fleetOverviewInk(FleetTheme.warning)
        #else
        Label(title, systemImage: symbol).fleetFont(.caption, weight: .semibold).fleetOverviewInk(FleetTheme.warning)
        #endif
    }

    private var rateSection: some View {
        FleetSettingsSection("Your electricity rate") {
            FleetSettingsRow(showsSeparator: false) {
                VStack(alignment: .leading, spacing: 10) {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    TextField("Price per kWh", text: $rateText).frame(minHeight: 40)
                        .fleetOverviewID(rateAnchor)
                    #else
                    HStack(spacing: 8) {
                        TextField("Price per kWh", text: $rateText)
                            .textFieldStyle(.plain)
                            .keyboardType(.decimalPad)
                            .focused($editingRate)
                            .accessibilityLabel("Electricity price per kilowatt-hour")
                            .accessibilityIdentifier(rateAnchor)
                        if !rateText.isEmpty {
                            Text("per kWh")
                                .fleetFont(.caption)
                                .foregroundStyle(FleetTheme.secondary)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 11))
                    .overlay {
                        RoundedRectangle(cornerRadius: 11)
                            .strokeBorder(editingRate ? FleetTheme.accent : FleetTheme.controlBorder)
                            .allowsHitTesting(false)
                    }
                    #endif

                    #if HASHFLEET_DESKTOP_ADAPTER
                    FleetSettingsPicker("Currency", valueTitle: currency, selection: $currency,
                        choices: FleetEnergySettings.currencies.map { ($0, $0) })
                        .frame(minHeight: 44)
                    #else
                    FleetSettingsPicker("Currency", valueTitle: currency,
                        selection: $currency, valueColor: FleetTheme.accent) {
                        ForEach(FleetEnergySettings.currencies, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("energy.currencyPicker")
                    #endif

                    #if HASHFLEET_DESKTOP_ADAPTER
                    Button("Save electricity rate", action: saveRate)
                        .desktopSidebarControl("Save electricity rate", id: "energy.save")
                        .frame(maxWidth: .infinity, minHeight: 44)
                    #else
                    Button("Save electricity rate", action: saveRate)
                        .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                        .accessibilityIdentifier("energy.save")
                    #endif

                    rateFeedback
                    Text("Use the price from your bill in the matching currency. No currency conversion happens.")
                        .fleetFont(.footnote)
                        .fleetOverviewInk(FleetTheme.secondary)
                }
                .onChange(of: rateText) { feedback = nil }
                .onChange(of: currency) { feedback = nil }
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .id(rateAnchor)
            #endif
        }
        .fleetSettingsSectionIdentifier("energy.rateSection")
    }

    @ViewBuilder private var rateFeedback: some View {
        switch feedback {
        case .saved:
            Text("Rate saved on this device.")
                .fleetOverviewInk(FleetTheme.positive)
                .fleetFont(.footnote)
                .fleetOverviewID("energy.feedback")
        case .invalid(let message):
            Text(message)
                .fleetOverviewInk(FleetTheme.warning)
                .fleetFont(.footnote)
                .fleetOverviewID("energy.feedback")
        case nil:
            EmptyView()
        }
    }

    private func loadSection(_ estimate: FleetEnergyEstimate) -> some View {
        let dailyEnergy = quantity(estimate.dailyKWh, unit: "kWh")
        let monthlyCost = money(estimate.monthlyCost(rate: settings.rate))
        return FleetSettingsSection("At the current load") {
            FleetSettingsRow(showsSeparator: false) {
                VStack(alignment: .leading, spacing: 10) {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    DesktopSettingsValue(title: "Fresh power subtotal", value: quantity(estimate.watts, unit: "W"))
                        .fleetOverviewID("energy.measuredPowerValue")
                    #else
                    LabeledContent("Fresh power subtotal", value: quantity(estimate.watts, unit: "W"))
                        .fleetFont(.subheadline, weight: .semibold)
                        .accessibilityIdentifier("energy.measuredPowerValue")
                    #endif
                    Text("\(estimate.reportingCount) of \(estimate.deviceCount) miners have fresh power readings.")
                        .fleetFont(.footnote)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("energy.coverageLabel")
                    if estimate.reportingCount == 0 && estimate.deviceCount > 0 {
                        Text("Costs appear when a miner reports fresh power and a rate is saved.")
                            .fleetFont(.footnote)
                            .fleetOverviewInk(FleetTheme.secondary)
                    } else if estimate.reportingCount < estimate.deviceCount {
                        Text("Only miners reporting fresh power contribute to this estimate.")
                            .fleetFont(.footnote)
                            .fleetOverviewInk(FleetTheme.warning)
                    }
                    Divider()
                    #if HASHFLEET_DESKTOP_ADAPTER
                    DesktopSettingsValue(title: "Projected daily energy", value: dailyEnergy)
                        .fleetOverviewID("energy.dailyKWhValue")
                    DesktopSettingsValue(title: "Projected 30-day cost", value: monthlyCost)
                        .fleetOverviewID("energy.monthlyCostValue")
                    #else
                    LabeledContent("Projected daily energy") {
                        Text(dailyEnergy).fleetNumericUpdate(dailyEnergy)
                    }
                    .accessibilityIdentifier("energy.dailyKWhValue")
                    LabeledContent("Projected 30-day cost") {
                        Text(monthlyCost).fleetNumericUpdate(monthlyCost)
                    }
                    .accessibilityIdentifier("energy.monthlyCostValue")
                    #endif

                    Text("Projections assume this load holds around the clock. They are not metered consumption, bills, mining revenue or profit. "
                        + "Supply losses, other equipment, standing charges and tariff changes are excluded.")
                        .fleetFont(.footnote)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("energy.disclaimerLabel")
                }
            }
        }
        .fleetSettingsSectionIdentifier("energy.estimateSection")
    }

    private func saveRate() {
        do {
            try settings.save(rateText: rateText, currency: currency)
            feedback = .saved
            editingRate = false
        } catch {
            feedback = .invalid(error.localizedDescription)
        }
    }

    private func projectionDetail(_ estimate: FleetEnergyEstimate) -> String {
        guard let rate = settings.rate else {
            return "Enter a price per kWh to calculate a daily and 30-day cost."
        }
        guard estimate.watts != nil else { return "A fresh power reading is needed to calculate the cost." }
        let price = rate.formatted(.number.precision(.significantDigits(1...6)))
        return "At the current load, using \(price) \(settings.currency) per kWh."
    }

    private func quantity(_ value: Double?, unit: String) -> String {
        value.map { "\($0.formatted(.number.precision(.fractionLength(0...3)))) \(unit)" } ?? "Not reported"
    }

    private func money(_ value: Double?) -> String {
        guard settings.rate != nil else { return "Set your rate" }
        return value.map { $0.formatted(.currency(code: settings.currency)) } ?? "Not reported"
    }
}
