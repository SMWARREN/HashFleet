import SwiftUI
import HashFleetCore

struct CKPoolLookupView: View {
    let insights: MiningInsightsStore
    var fleet: FleetStore?
    @State private var address = ""
    @State private var submittedAddress: String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var addressFocused: Bool
    private let addressAnchor = "poolLookup.address"
    private var externalDataEnabled: Bool {
        #if DEBUG
        if MiningInsightsStore.usesCKPoolLookupFixture { return true }
        #endif
        return fleet?.preferences.externalDataEnabled ?? true
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    introduction
                    if let fleet, !externalDataEnabled, !insights.isDemo {
                        externalDataNotice(fleet: fleet)
                    } else {
                        if externalDataEnabled, let result = insights.userLookup {
                            lookupResult(result, now: timeline.date)
                        }
                        FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                             minimumColumnWidth: 325, spacing: 14) {
                            lookupForm(now: timeline.date)
                            privacyCard
                        }
                        interpretationCard
                    }
                }
                .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
            }
            .fleetEditingScroll()
            .fleetRevealEditingField(addressFocused ? addressAnchor : nil)
        }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .navigationTitle("CKPool lookup")
        .navigationBarTitleDisplayMode(.inline)
        .fleetEditingDone(addressFocused, identifier: "poolLookup.keyboardDone") { addressFocused = false }
        .fleetPerformanceScreen("CKPool lookup")
        .onChange(of: address) {
            insights.clearLookup()
            submittedAddress = nil
        }
        .onChange(of: externalDataEnabled) {
            if !externalDataEnabled {
                addressFocused = false
                clearDraft()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { clearDraft() }
        }
        .onDisappear(perform: clearDraft)
    }

    private func externalDataNotice(fleet: FleetStore) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "wifi.slash")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text("External data is off")
                        .fleetFont(.title3, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("poolLookup.externalDataOff")
                    Text("Turn on Show external data in Fleet Preferences to use CKPool lookup.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            Divider().accessibilityHidden(true)
            MonitoringNoteRow(
                symbol: "lock.shield", title: "What CKPool receives",
                message: "When you submit a lookup, CKPool receives the public Bitcoin payout address you enter and sees your public IP.",
                tint: FleetTheme.ink
            )
            .accessibilityIdentifier("poolLookup.externalDataPrivacy")

            NavigationLink {
                FleetPreferencesView(preferences: fleet.preferences, store: fleet, entryFocus: .externalData)
            } label: {
                Label("Open Fleet Preferences", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac || typeSize.isAccessibilitySize))
            .accessibilityIdentifier("poolLookup.externalDataPreferences")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your side of the pool")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text("Check the hashrate, workers, and shares CKPool reports for a Bitcoin payout address.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                if insights.isDemo {
                    Label("Demo · not live", systemImage: "flask")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "magnifyingglass.circle")
                .font(.system(size: FleetLayout.isMac ? 43 : 29, weight: .medium))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: FleetLayout.isMac ? 104 : 62, height: FleetLayout.isMac ? 80 : 60)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
        }
        .padding(FleetLayout.isMac ? 22 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private func lookupForm(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("CKPool payout address")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)

            TextField("Enter a Bitcoin address", text: $address)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .textFieldStyle(.plain)
                .focused($addressFocused)
                .submitLabel(.done)
                .onSubmit { addressFocused = false }
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(addressFocused ? FleetTheme.accent : FleetTheme.controlBorder)
                        .allowsHitTesting(false)
                }
                .accessibilityLabel("CKPool Bitcoin payout address")
                .accessibilityIdentifier(addressAnchor)
                .privacySensitive()
                .id(addressAnchor)

            Text("Use a Bitcoin mainnet payout address. Leave off the .worker suffix.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            Text("CKPool receives this address and sees your public IP when you submit.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)

            Spacer(minLength: 0)
            Button(action: submitLookup) {
                HStack(spacing: 7) {
                    if insights.isLookingUp {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "magnifyingglass")
                    }
                    Text("Look up CKPool statistics")
                }
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(!canSubmit(at: now))
            .accessibilityIdentifier("poolLookup.submit")

            lookupStatus(now: now)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 16, cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("poolLookup.form")
    }

    @ViewBuilder private func lookupStatus(now: Date) -> some View {
        if insights.isDemo {
            Text("Address lookup is disabled in demo. No address is sent.")
                .foregroundStyle(FleetTheme.accent)
                .fleetFont(.caption)
        } else if insights.isLookingUp {
            Text("Waiting for CKPool…")
                .foregroundStyle(FleetTheme.secondary)
                .fleetFont(.caption)
        } else if now < insights.lookupAvailableAt {
            Text("Lookups are limited to once per minute.")
                .foregroundStyle(FleetTheme.secondary)
                .fleetFont(.caption)
        }
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Address privacy")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            MonitoringNoteRow(
                symbol: "lock.shield", title: "Public address only",
                message: "Only a public Bitcoin payout address belongs here. Keep seed phrases, private keys, and pool passwords private.",
                tint: FleetTheme.ink
            )
            Divider()
            MonitoringNoteRow(
                symbol: "tray", title: "Draft stays on this screen",
                message: "Hash Fleet uses the address you enter and clears it when you leave. Lookups go to raw.stats.ckpool.org over HTTPS.",
                tint: FleetTheme.ink
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 16, cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("poolLookup.privacy")
    }

    private var interpretationCard: some View {
        MonitoringNoteRow(
            symbol: "chart.bar", title: "Reading the results",
            message: "CKPool estimates hashrate from pool-side shares. Its share counter and your miner’s accepted shares are measured separately. "
                + "No wallet balance or expected payout is inferred.",
            tint: FleetTheme.ink
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, cornerRadius: 18)
    }

    private var trimmedAddress: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func canSubmit(at date: Date) -> Bool {
        externalDataEnabled && !insights.isDemo && !trimmedAddress.isEmpty
            && !insights.isLookingUp && date >= insights.lookupAvailableAt
    }

    private func submitLookup() {
        guard canSubmit(at: .now) else { return }
        addressFocused = false
        let query = trimmedAddress
        submittedAddress = query
        Task {
            guard canSubmit(at: .now), submittedAddress == query, trimmedAddress == query else { return }
            await insights.lookup(address: query)
        }
    }

    private func clearDraft() {
        insights.clearLookup()
        address = ""
        submittedAddress = nil
    }

    @ViewBuilder private func lookupResult(_ lookup: CKPoolUserLookup, now: Date) -> some View {
        switch lookup {
        case .found(let result):
            InsightsSourceCard(title: "CKPool account", result: result, isDemo: false, now: now, symbol: "chart.bar") { value in
                if let submittedAddress {
                    Text(submittedAddress)
                        .fleetFont(.caption, design: .monospaced)
                        .lineLimit(2)
                        .privacySensitive()
                }

                FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: FleetLayout.isMac ? 240 : 320, spacing: 12) {
                    resultPanel("Rolling hashrate") {
                        InsightsMetricColumns(metrics: [
                            .init(title: "5 minutes", value: InsightsFormat.hashrate(value.hashrate5MinutesHPS)),
                            .init(title: "1 hour", value: InsightsFormat.hashrate(value.hashrate1HourHPS)),
                            .init(title: "24 hours", value: InsightsFormat.hashrate(value.hashrate1DayHPS)),
                            .init(title: "7 days", value: InsightsFormat.hashrate(value.hashrate7DaysHPS))
                        ])
                    }
                    resultPanel("Workers & shares") {
                        InsightsRow("Workers", value: value.workers?.formatted() ?? "Not reported")
                        InsightsRow(
                            "Pool-reported shares",
                            value: value.shares.map { InsightsFormat.compact($0) } ?? "Not reported"
                        )
                        InsightsRow("Best share", value: value.bestShare.map { InsightsFormat.compact($0) } ?? "Not reported")
                        InsightsRow("Best ever", value: value.bestEver.map { InsightsFormat.compact($0) } ?? "Not reported")
                        InsightsRow(
                            "Last share",
                            value: value.lastShareAt?.formatted(date: .abbreviated, time: .standard) ?? "Not reported"
                        )
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("poolLookup.result")
        case .notFound:
            lookupNotice(
                title: "No CKPool statistics found for this address.",
                message: "This does not mean your miner or another pool is offline.",
                symbol: "magnifyingglass", tint: FleetTheme.accent, identifier: "poolLookup.notFound"
            )
        case .failed(let error):
            lookupNotice(
                title: "Lookup unavailable", message: error.localizedDescription,
                symbol: "exclamationmark.circle", tint: FleetTheme.warning, identifier: "poolLookup.error"
            )
        }
    }

    private func lookupNotice(
        title: LocalizedStringKey, message: String, symbol: String, tint: Color, identifier: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .fleetFont(.headline, weight: .semibold)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(identifier)
                Text(message)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, border: tint.opacity(0.30), cornerRadius: 18)
    }

    private func resultPanel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .fleetFont(.subheadline, weight: .semibold)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 14))
    }
}

#Preview("CKPool lookup") {
    NavigationStack {
        CKPoolLookupView(insights: MiningInsightsStore())
    }
}
