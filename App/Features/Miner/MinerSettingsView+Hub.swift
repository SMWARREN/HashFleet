import SwiftUI
import HashFleetCore

extension MinerSettingsView {

    func settingsHubCard<Content: View>(@ViewBuilder content: @escaping () -> Content) -> some View {
        MinerControlsCard(content: content)
    }

    /// Visible caption for a control inside a redesign card. Menu pickers outside a
    /// Form render only their current value, so the label is shown alongside them.
    func fieldLabel(_ title: String) -> some View {
        Text(title).fleetFont(.subheadline).foregroundStyle(FleetTheme.ink)
    }

    func settingsHubHeader(_ title: String, subtitle: String, symbol: String) -> some View {
        MinerControlsHeader(title: title, subtitle: subtitle, symbol: symbol)
    }

    func settingsMasthead(
        _ title: String = "Miner settings",
        symbol: String = "slider.horizontal.3",
        titleID: String = "settings.hubTitle",
        editingNote: String = "Save or confirm to send edits to this miner.",
        showsAddress: Bool = false,
        showsEditingNote: Bool = true
    ) -> some View {
        settingsMasthead(title, titleID: titleID, editingNote: showsEditingNote ? editingNote : nil, showsAddress: showsAddress) {
            Image(systemName: symbol)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 52, height: 52)
                .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
        }
    }

    func settingsMasthead<Accessory: View>(
        _ title: String,
        titleID: String,
        editingNote: String?,
        showsAddress: Bool = false,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        let inset: CGFloat = FleetLayout.isMac ? 22 : 16
        return VStack(alignment: .leading, spacing: 12) {
            if store.isDemo {
                Label("DEMO · READ ONLY", systemImage: "sparkles")
                    .fleetFont(.caption, weight: .semibold, design: .monospaced)
                    .foregroundStyle(FleetTheme.accent)
            }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .fleetFont(.largeTitle, weight: .bold)
                        .tracking(-0.8)
                        .foregroundStyle(FleetTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier(titleID)
                    Text(device.name)
                        .fleetFont(.subheadline, weight: .medium)
                        .foregroundStyle(FleetTheme.secondary)
                    if showsAddress {
                        Text(device.address)
                            .fleetFont(.caption, design: .monospaced)
                            .foregroundStyle(FleetTheme.secondary)
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !dynamicTypeSize.isAccessibilitySize {
                    accessory()
                }
            }
            if !store.isDemo, !offlineReadOnly, let editingNote {
                Label(editingNote, systemImage: "checkmark.shield")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(inset)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay {
            shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30))
                .allowsHitTesting(false)
        }
    }

    func settingsHubGroup<Rows: View>(
        _ title: String,
        @ViewBuilder rows: () -> Rows
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 2)
            if FleetLayout.isMac {
                FleetMinerDetailGrid(
                    maximumColumns: dynamicTypeSize.isAccessibilitySize ? 1 : 3,
                    minimumColumnWidth: 300,
                    spacing: 10
                ) {
                    rows()
                }
            } else {
                VStack(alignment: .leading, spacing: 8, content: rows)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func settingsHubTile(
        _ title: String, subtitle: String, symbol: String, showsChevron: Bool = true
    ) -> some View {
        let tint: Color = switch symbol {
        case "fan", "display", "stethoscope": FleetTheme.chartThird
        case "network", "checkmark.seal": FleetTheme.positive
        case "arrow.clockwise": FleetTheme.warning
        default: FleetTheme.accent
        }
        return HStack(spacing: 12) {
            Image(systemName: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(tint)
                .frame(width: settingsIconColumnWidth + 12, height: settingsIconColumnWidth + 12)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                Text(subtitle)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 2)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .fleetFont(.caption2, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: FleetLayout.isMac ? 66 : 56, maxHeight: .infinity,
               alignment: .leading)
        .background(FleetTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(FleetTheme.separator.opacity(0.85))
                .allowsHitTesting(false)
        }
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }

    func settingsHubRow(_ title: String, value: String?, symbol: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(FleetTheme.ink)
                Spacer()
                if let value { Text(value).foregroundStyle(FleetTheme.ink) }
                if let symbol { Image(systemName: symbol).foregroundStyle(FleetTheme.secondary) }
            }
        }
        .buttonStyle(.plain)
        .fleetFont(.subheadline)
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) { Divider().overlay(FleetTheme.separator) }
    }

    func settingsHubCategory(
        _ title: String,
        subtitle: String,
        symbol: String,
        id: String,
        destination: @escaping () -> AnyView
    ) -> some View {
        let link = NavigationLink(destination: destination()) {
            settingsHubTile(title, subtitle: subtitle, symbol: symbol)
        }
        .buttonStyle(.plain)
        .fleetPointerHover()
        .accessibilityIdentifier(id)
        #if os(macOS)
        // Keep the destination-closure link opaque to the custom desktop Layout.
        return AnyView(link)
        #else
        return link
        #endif
    }

    func reviewQuickChanges() {
        editingFocus.wrappedValue = nil
        do {
            let review = try MinerSettingsReview(
                original: info,
                hostname: hostname,
                statsFrequency: statsFrequency,
                autoFan: autoFan,
                temperatureTarget: temperatureTarget
            )
            submit(.settings, json: review.payload, fromQuickChanges: true)
        } catch { self.error = error.localizedDescription }
    }

    var compatibilitySubtitle: String {
        if store.isDemo { return "Demo preview · no miner is contacted" }
        guard let stored = store.capabilities.reports[device.id] else {
            return "Not checked yet · two read operations, nothing written"
        }
        if stored.infoStatus.isFailed || stored.asicStatus.isFailed { return "Last check did not finish · retry" }
        if stored.infoStatus == .supported && stored.asicStatus == .supported { return "Both reads supported" }
        if stored.infoStatus == .supported || stored.asicStatus == .supported {
            return "Partly supported by this firmware"
        }
        return "Neither read is served by this firmware"
    }

    func draftDestination(_ draft: MinerSettingsDraft) -> some View {
        MinerEndpointView(
            device: device,
            store: store,
            endpoint: draft.endpoint,
            initialJSON: draft.json,
            insights: insights
        )
        .safeAreaInset(edge: .top) {
            if let notice = draft.notice {
                DisclosureGroup("Full-slot replacement · omitted fields reset") {
                    Text(notice).fleetFont(.caption).textSelection(.enabled)
                }
                .fleetFont(.footnote).foregroundStyle(FleetTheme.warning)
                .padding(12).background(FleetTheme.canvas)
            }
        }
    }

    func proposalPage<Content: View>(
        _ title: String,
        subtitle: String,
        showsSaveFeedback: Bool = true,
        @ViewBuilder content: () -> Content
    ) -> some View {
        settingsEditorPage(title, showsSaveFeedback: showsSaveFeedback) {
            minerIdentityHeader
                .fleetStaggeredEntrance(index: 0, reduceMotion: reduceMotion)

            if store.isDemo {
                FleetStatusBadge(title: "DEMO · READ ONLY", color: FleetTheme.accent)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .fleetStaggeredEntrance(index: 1, reduceMotion: reduceMotion)
            }

            pageTitle(title, subtitle: subtitle)
                .fleetStaggeredEntrance(index: store.isDemo ? 2 : 1, reduceMotion: reduceMotion)
            Text(
                "Nothing is sent while you edit. Save sends only the reviewed changes shown here; "
                    + "hardware, pool, firmware and raw requests require explicit confirmation."
            )
                .fleetFont(.footnote).foregroundStyle(FleetTheme.secondary)
                .fleetStaggeredEntrance(index: store.isDemo ? 3 : 2, reduceMotion: reduceMotion)
            if store.isDemo {
                Label("Demo settings are previews only", systemImage: "lock.fill")
                    .fleetFont(.footnote).foregroundStyle(FleetTheme.secondary)
            }
        } content: {
            content()
        }
    }

    func settingsEditorPage<Header: View, Content: View, Footer: View>(
        _ title: String,
        showsSaveFeedback: Bool = true,
        @ViewBuilder header: () -> Header,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header()
                if offlineReadOnly { MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id)) }
                if showsSaveFeedback {
                    if let error { Text(error).fleetFont(.footnote).foregroundStyle(FleetTheme.warning) }
                    directSaveStatus
                }
                content()
                    .disabled(offlineReadOnly)
                footer()
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
        .fleetRevealEditingField(editingFocus.wrappedValue)
        .fleetEditingDone(editingFocus.wrappedValue != nil, identifier: "settings.keyboardDone") {
            editingFocus.wrappedValue = nil
        }
        .scrollIndicators(.hidden)
        .navigationTitle(title)
        .fleetPerformanceScreen(title)
        .navigationBarTitleDisplayMode(.inline)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .toolbar {
            if initialCategory != .general && initialCategory != .display && initialCategory != .pools && initialCategory != .advanced {
                ToolbarItem(placement: .principal) {
                    MinerNavigationTitle(pageTitle: title)
                }
            }
        }
        .environment(\.minerNavigationIdentity, navigationIdentity)
        .onAppear { error = nil; saveMessage = nil }
        .navigationDestination(item: $draft) { request in draftDestination(request) }
    }

    func proposalReviewButton(_ title: String, action: @escaping () -> Void) -> some View {
        let isSave = title.hasPrefix("Save")
        return Button(title, action: action)
            .buttonStyle(FleetPrimaryButtonStyle(tone: isSave ? .accent : .secondary, size: .compact, fullWidth: true))
            .disabled(isSaving)
            .padding(.top, 5)
    }
}
