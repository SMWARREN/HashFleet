import SwiftUI

struct FleetEnergyView: View {
    let store: FleetStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var settings: FleetEnergySettings
    @State private var rateText: String
    @State private var currency: String
    @State private var feedback: RateFeedback?
    @State private var showsTelemetrySettings = false
    @FocusState private var editingRate: Bool
    private let rateAnchor = "energy.rateField"

    private enum RateFeedback {
        case saved
        case invalid(String)
    }

    init(store: FleetStore) {
        self.store = store
        let settings = FleetEnergySettings(defaults: store.defaults)
        _settings = State(initialValue: settings)
        _currency = State(initialValue: settings.currency)
        _rateText = State(initialValue: settings.rate.map {
            FleetEnergySettings.editableRate($0)
        } ?? "")
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { _ in
            let estimate = FleetEnergyEstimate.capture(store: store)
            FleetSettingsForm(minimumRows: 1) {
                projectionHero(estimate)
                rateSection
                loadSection(estimate)
                FleetEnergyHistorySection(store: store, rate: settings.rate, currency: settings.currency,
                                          onOpenTelemetrySettings: { showsTelemetrySettings = true })
                    .fleetSectionFullWidth()
            }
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
    }

    private func projectionHero(_ estimate: FleetEnergyEstimate) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        let cost = money(estimate.dailyCost(rate: settings.rate))
        return FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            layout {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Estimated daily cost")
                            .fleetFont(.subheadline, weight: .semibold)
                            .foregroundStyle(FleetTheme.secondary)
                        Text(cost)
                            .fleetFont(settings.rate == nil || estimate.dailyKWh == nil ? .title2 : .largeTitle, weight: .bold)
                            .monospacedDigit()
                            .fleetNumericUpdate(cost)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("energy.dailyCostValue")
                    .fleetTourTarget("guide.dailyCost")

                    Text(projectionDetail(estimate))
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                    if estimate.isDemo {
                        Label("Demo / simulated power", systemImage: "flask")
                            .fleetFont(.caption, weight: .semibold)
                            .foregroundStyle(FleetTheme.warning)
                    }
                    if estimate.reportingCount > 0 && estimate.reportingCount < estimate.deviceCount {
                        Label("Partial power coverage", systemImage: "exclamationmark.circle")
                            .fleetFont(.caption, weight: .semibold)
                            .foregroundStyle(FleetTheme.warning)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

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
    }

    private var rateSection: some View {
        FleetSettingsSection("Your electricity rate") {
            FleetSettingsRow(showsSeparator: false) {
                VStack(alignment: .leading, spacing: 10) {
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

                    FleetSettingsPicker("Currency", valueTitle: currency,
                        selection: $currency, valueColor: FleetTheme.accent) {
                        ForEach(FleetEnergySettings.currencies, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("energy.currencyPicker")

                    Button("Save electricity rate", action: saveRate)
                        .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                        .accessibilityIdentifier("energy.save")

                    rateFeedback
                    Text("Use the price from your bill in the matching currency. No currency conversion happens.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .onChange(of: rateText) { feedback = nil }
                .onChange(of: currency) { feedback = nil }
            }
            .id(rateAnchor)
        }
        .fleetSettingsSectionIdentifier("energy.rateSection")
    }

    @ViewBuilder private var rateFeedback: some View {
        switch feedback {
        case .saved:
            Text("Rate saved on this device.")
                .foregroundStyle(FleetTheme.positive)
                .fleetFont(.footnote)
                .accessibilityIdentifier("energy.feedback")
        case .invalid(let message):
            Text(message)
                .foregroundStyle(FleetTheme.warning)
                .fleetFont(.footnote)
                .accessibilityIdentifier("energy.feedback")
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
                    LabeledContent("Fresh power subtotal", value: quantity(estimate.watts, unit: "W"))
                        .fleetFont(.subheadline, weight: .semibold)
                        .accessibilityIdentifier("energy.measuredPowerValue")
                    Text("\(estimate.reportingCount) of \(estimate.deviceCount) miners have fresh power readings.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("energy.coverageLabel")
                    if estimate.reportingCount == 0 && estimate.deviceCount > 0 {
                        Text("Costs appear when a miner reports fresh power and a rate is saved.")
                            .fleetFont(.footnote)
                            .foregroundStyle(FleetTheme.secondary)
                    } else if estimate.reportingCount < estimate.deviceCount {
                        Text("Only miners reporting fresh power contribute to this estimate.")
                            .fleetFont(.footnote)
                            .foregroundStyle(FleetTheme.warning)
                    }
                    Divider()
                    LabeledContent("Projected daily energy") {
                        Text(dailyEnergy).fleetNumericUpdate(dailyEnergy)
                    }
                    .accessibilityIdentifier("energy.dailyKWhValue")
                    LabeledContent("Projected 30-day cost") {
                        Text(monthlyCost).fleetNumericUpdate(monthlyCost)
                    }
                    .accessibilityIdentifier("energy.monthlyCostValue")

                    Text("Projections assume this load holds around the clock. They are not metered consumption, bills, mining revenue or profit. "
                        + "Supply losses, other equipment, standing charges and tariff changes are excluded.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("energy.disclaimerLabel")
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
