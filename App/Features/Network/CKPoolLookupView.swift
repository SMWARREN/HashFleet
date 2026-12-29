#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

struct CKPoolLookupView: View {
    let insights: MiningInsightsStore
    var fleet: FleetStore?
    let allowsExternalData: Bool
    let onOpenPreferences: (@MainActor @Sendable () -> Void)?
    @State private var address = ""
    @State private var submittedAddress: String?
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.scenePhase) private var desktopScenePhase
    @State private var desktopNow = Date()
    #else
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var addressFocused: Bool
    #endif
    private let addressAnchor = "poolLookup.address"

    init(
        insights: MiningInsightsStore,
        fleet: FleetStore? = nil,
        allowsExternalData: Bool = false,
        onOpenPreferences: (@MainActor @Sendable () -> Void)? = nil
    ) {
        self.insights = insights
        self.fleet = fleet
        self.allowsExternalData = allowsExternalData
        self.onOpenPreferences = onOpenPreferences
    }
    private var transportAllowed: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        allowsExternalData
        #else
        true
        #endif
    }

    var externalDataEnabled: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        allowsExternalData && fleet?.preferences.externalDataEnabled == true
        #else
        #if DEBUG
        if MiningInsightsStore.usesCKPoolLookupFixture { return true }
        #endif
        return fleet?.preferences.externalDataEnabled ?? true
        #endif
    }

    private var isDemo: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        // The workspace's demo exit is synchronous. Its insights service reconciles on the next turn.
        fleet?.isDemo ?? insights.isDemo
        #else
        insights.isDemo
        #endif
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        pageContent(now: desktopNow)
            .task {
                while !Task.isCancelled {
                    desktopNow = .now
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                }
            }
            .onChange(of: address) {
                insights.clearLookup()
                submittedAddress = nil
            }
            .onChange(of: externalDataEnabled) {
                if !externalDataEnabled { clearDraft() }
            }
            .onChange(of: isDemo) { clearDraft() }
            .onChange(of: desktopScenePhase) {
                if desktopScenePhase != .active { clearDraft() }
            }
            .onDisappear(perform: clearDraft)
        #else
        TimelineView(.periodic(from: .now, by: 15)) { timeline in pageContent(now: timeline.date) }
            .fleetEditingScroll()
            .fleetRevealEditingField(addressFocused ? addressAnchor : nil)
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
        #endif
    }

    @ViewBuilder private func pageContent(now: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                introduction
                if let fleet, !externalDataEnabled, !isDemo {
                    externalDataNotice(fleet: fleet)
                } else {
                    if externalDataEnabled, let result = insights.userLookup {
                        lookupResult(result, now: now)
                    }
                    #if HASHFLEET_DESKTOP_ADAPTER
                    NetworkDesktopPair(minimumWidth: 325, spacing: 14) {
                        lookupForm(now: now)
                    } second: {
                        privacyCard
                    }
                    #else
                    FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                         minimumColumnWidth: 325, spacing: 14) {
                        lookupForm(now: now)
                        privacyCard
                    }
                    #endif
                    interpretationCard
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
        }
    }

    private func externalDataNotice(fleet: FleetStore) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                #if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopPoolGlyph(symbol: "wifi.slash", tint: FleetTheme.accent)
                #else
                Image(systemName: "wifi.slash")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                #endif

                VStack(alignment: .leading, spacing: 5) {
                    Text("External data is off")
                        .fleetFont(.title3, weight: .bold)
                        .fleetOverviewID("poolLookup.externalDataOff", heading: true)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    Text(transportAllowed
                         ? "Turn on Show external data in Fleet Preferences to use CKPool lookup."
                         : "This offline workspace cannot send a payout address to CKPool.")
                        .fleetFont(.subheadline)
                        .foregroundColor(FleetTheme.secondary)
                    #else
                    Text("Turn on Show external data in Fleet Preferences to use CKPool lookup.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                    #endif
                }
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fixedSize(horizontal: false, vertical: true)
                #endif
            }

            Divider().accessibilityHidden(true)
            #if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopNoteRow(
                symbol: "lock.shield", title: "What CKPool receives",
                message: "When you submit a lookup, CKPool receives the public Bitcoin payout address you enter and sees your public IP."
            )
            .accessibilityIdentifier("poolLookup.externalDataPrivacy")
            #else
            MonitoringNoteRow(
                symbol: "lock.shield", title: "What CKPool receives",
                message: "When you submit a lookup, CKPool receives the public Bitcoin payout address you enter and sees your public IP.",
                tint: FleetTheme.ink
            )
            .accessibilityIdentifier("poolLookup.externalDataPrivacy")
            #endif

            #if HASHFLEET_DESKTOP_ADAPTER
            if transportAllowed, let onOpenPreferences {
                NetworkDesktopActionButton(title: "Open Fleet Preferences", identifier: "poolLookup.externalDataPreferences") {
                    onOpenPreferences()
                }
            }
            #else
            NavigationLink {
                FleetPreferencesView(preferences: fleet.preferences, store: fleet, entryFocus: .externalData)
            } label: {
                Label("Open Fleet Preferences", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac || typeSize.isAccessibilitySize))
            .accessibilityIdentifier("poolLookup.externalDataPreferences")
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
    }

    @ViewBuilder private var introduction: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        NetworkDesktopPoolBanner(symbol: "magnifyingglass.circle") { introductionText }
        #else
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
        layout {
            introductionText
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
        #endif
    }

    private var introductionText: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your side of the pool")
                .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                .fleetOverviewID("poolLookup.title", heading: true)
            Text("Check the hashrate, workers, and shares CKPool reports for a Bitcoin payout address.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
            if isDemo {
                #if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopLabel(title: "Demo · not live", symbol: "flask")
                    .fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.accent)
                #else
                Label("Demo · not live", systemImage: "flask")
                    .fleetFont(.caption, weight: .semibold).foregroundStyle(FleetTheme.accent)
                #endif
            }
        }
    }

    private func lookupForm(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("CKPool payout address")
                .fleetFont(.headline)
                .fleetOverviewID("poolLookup.form.title", heading: true)

            desktopAddressField

            Text("Use a Bitcoin mainnet payout address. Leave off the .worker suffix.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            Text("CKPool receives this address and sees your public IP when you submit.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)

            Spacer(minLength: 0)
            #if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopActionButton(title: "Look up CKPool statistics", identifier: "poolLookup.submit",
                                       isEnabled: canSubmit(at: now), action: submitLookup)
            #else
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
            #endif

            lookupStatus(now: now)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 16, cornerRadius: 18)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .accessibilityIdentifier("poolLookup.form")
    }

    @ViewBuilder private func lookupStatus(now: Date) -> some View {
        if isDemo {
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

    @ViewBuilder private var desktopAddressField: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        TextField("Enter a Bitcoin address", text: $address)
            .networkDesktopLookupField(id: addressAnchor)
            .disabled(isDemo || !externalDataEnabled)
            .frame(minHeight: 46)
        #else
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
        #endif
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Address privacy")
                .fleetFont(.headline)
                .fleetOverviewID("poolLookup.privacy.title", heading: true)
            note(
                symbol: "lock.shield", title: "Public address only",
                message: "Only a public Bitcoin payout address belongs here. Keep seed phrases, private keys, and pool passwords private."
            )
            Divider()
            note(
                symbol: "tray", title: "Draft stays on this screen",
                message: "Hash Fleet uses the address you enter and clears it when you leave. Lookups go to raw.stats.ckpool.org over HTTPS."
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 16, cornerRadius: 18)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .accessibilityIdentifier("poolLookup.privacy")
    }

    private var interpretationCard: some View {
        note(
            symbol: "chart.bar", title: "Reading the results",
            message: "CKPool estimates hashrate from pool-side shares. Its share counter and your miner’s accepted shares are measured separately. "
                + "No wallet balance or expected payout is inferred."
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, cornerRadius: 18)
    }

    private func note(symbol: String, title: String, message: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        NetworkDesktopNoteRow(symbol: symbol, title: title, message: message)
        #else
        MonitoringNoteRow(symbol: symbol, title: title, message: message, tint: FleetTheme.ink)
        #endif
    }

    private var trimmedAddress: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func canSubmit(at date: Date) -> Bool {
        transportAllowed && externalDataEnabled && !isDemo && !insights.isDemo && !trimmedAddress.isEmpty
            && !insights.isLookingUp && date >= insights.lookupAvailableAt
    }

    private func submitLookup() {
        guard canSubmit(at: .now) else { return }
        #if !HASHFLEET_DESKTOP_ADAPTER
        addressFocused = false
        #endif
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
                        #if !HASHFLEET_DESKTOP_ADAPTER
                        .privacySensitive()
                        #endif
                }

                #if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopPair(minimumWidth: 240, spacing: 12) { rollingRates(value) } second: { workerShares(value) }
                #else
                FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: FleetLayout.isMac ? 240 : 320, spacing: 12) {
                    rollingRates(value)
                    workerShares(value)
                }
                #endif
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .accessibilityElement(children: .contain)
            #endif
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

    private func rollingRates(_ value: CKPoolUserStatistics) -> some View {
        resultPanel("Rolling hashrate") {
            InsightsMetricColumns(metrics: [
                .init(title: "5 minutes", value: InsightsFormat.hashrate(value.hashrate5MinutesHPS)),
                .init(title: "1 hour", value: InsightsFormat.hashrate(value.hashrate1HourHPS)),
                .init(title: "24 hours", value: InsightsFormat.hashrate(value.hashrate1DayHPS)),
                .init(title: "7 days", value: InsightsFormat.hashrate(value.hashrate7DaysHPS))
            ])
        }
    }

    private func workerShares(_ value: CKPoolUserStatistics) -> some View {
        resultPanel("Workers & shares") {
            InsightsRow("Workers", value: value.workers?.formatted() ?? "Not reported")
            InsightsRow("Pool-reported shares", value: value.shares.map { InsightsFormat.compact($0) } ?? "Not reported")
            InsightsRow("Best share", value: value.bestShare.map { InsightsFormat.compact($0) } ?? "Not reported")
            InsightsRow("Best ever", value: value.bestEver.map { InsightsFormat.compact($0) } ?? "Not reported")
            InsightsRow("Last share", value: value.lastShareAt?.formatted(date: .abbreviated, time: .standard) ?? "Not reported")
        }
    }

    private func lookupNotice(
        title: String, message: String, symbol: String, tint: Color, identifier: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            #if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopPoolGlyph(symbol: symbol, tint: tint)
            #else
            Image(systemName: symbol)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            #endif

            VStack(alignment: .leading, spacing: 5) {
                #if HASHFLEET_DESKTOP_ADAPTER
                let heading = Text(title)
                #else
                let heading = Text(LocalizedStringKey(title))
                #endif
                heading
                    .fleetFont(.headline, weight: .semibold)
                    .fleetOverviewID(identifier, heading: true)
                Text(message)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .fixedSize(horizontal: false, vertical: true)
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, border: tint.opacity(0.30), cornerRadius: 18)
    }

    private func resultPanel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewID("poolLookup.panel.\(title)", heading: true)
            content()
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fleetCard(padding: 12, fill: FleetTheme.canvas, cornerRadius: 14)
        #else
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 14))
        #endif
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
#Preview("CKPool lookup") {
    NavigationStack {
        CKPoolLookupView(insights: MiningInsightsStore())
    }
}
#endif
