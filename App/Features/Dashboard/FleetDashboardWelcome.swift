import SwiftUI

extension View {
    func fleetDashboardWelcome(store: FleetStore, canPresent: Bool) -> some View {
        modifier(FleetDashboardWelcomePresentation(store: store, canPresent: canPresent))
    }
}

/// The window owns the sheet so changing between the compact stack and split view does not
/// recreate it. Only a person's choice or native dismissal resolves the welcome preference.
private struct FleetDashboardWelcomePresentation: ViewModifier {
    let store: FleetStore
    let canPresent: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var showing = false
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    private var isEligible: Bool {
        canPresent && store.preferences.shouldOfferDashboardChoice && !store.isDemo
            && store.devices.isEmpty && store.persistenceError == nil
            && !ProcessInfo.processInfo.arguments.contains("--show-feature-tour")
    }

    private var presentation: Binding<Bool> {
        Binding(get: { showing }, set: { newValue in
            // SwiftUI writes false for interactive dismissal. Navigation clears the state
            // directly, so a competing destination never silently chooses a dashboard.
            if showing && !newValue { store.preferences.continueWithCurrentDashboard() }
            showing = newValue
        })
    }

    func body(content: Content) -> some View {
        let ready = isEligible && scenePhase == .active
        content
            .task(id: ready) {
                guard ready else { return }
                // Let the scene restore its initial destination before opening this sheet.
                await Task.yield()
                guard !Task.isCancelled else { return }
                showing = true
            }
            .onChange(of: isEligible) { _, eligible in
                if !eligible { showing = false }
            }
            .fleetDismissPresentationsOnNavigation { showing = false }
            .sheet(isPresented: presentation) {
                welcomeSheet.preferredColorScheme(store.preferences.appearance.colorScheme)
            }
    }

    private func choose(_ mode: FleetPreferences.DashboardMode) {
        if store.preferences.shouldOfferDashboardChoice { store.preferences.dashboardMode = mode }
        showing = false
    }

    private var welcomeSheet: FleetDashboardWelcomeSheet {
        #if os(macOS)
        FleetDashboardWelcomeSheet(choose: choose)
        #else
        FleetDashboardWelcomeSheet(
            floating: horizontalSizeClass == .regular && verticalSizeClass == .regular,
            short: verticalSizeClass == .compact,
            offersWalkthrough: NumberFirstPreview.usesLivePhoneLayouts && horizontalSizeClass == .compact,
            choose: choose
        )
        #endif
    }
}

private struct FleetDashboardWelcomeSheet: View {
    #if os(iOS)
    let floating: Bool
    let short: Bool
    let offersWalkthrough: Bool
    private let compactPhoneHeight: CGFloat = 440
    #endif
    let choose: (FleetPreferences.DashboardMode) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showingWalkthrough = false

    private var usesModeColumns: Bool {
        #if os(macOS)
        !typeSize.isAccessibilitySize
        #else
        false
        #endif
    }

    var body: some View {
        sizedPanel.sheet(isPresented: $showingWalkthrough) {
            FleetPageNavigationStack { FleetTourView(showsEssentialsWalkthrough: true) }
                .fleetPageSheet()
        }
    }

    @ViewBuilder private var sizedPanel: some View {
        #if os(macOS)
        panel.fleetMinerDialog(width: 540, height: 360)
        #else
        if floating {
            if #available(iOS 18, *) {
                panel.frame(width: 500, height: typeSize.isAccessibilitySize ? 690 : 390)
                    .scrollBounceBehavior(.basedOnSize)
                    .presentationSizing(.fitted)
            } else {
                panel.scrollBounceBehavior(.basedOnSize)
            }
        } else {
            Group {
                if #available(iOS 18.0, *) {
                    panel.fleetMinerDialog(width: 540, height: 360, startsCompactOnPhone: !short,
                                           compactPhoneHeight: compactPhoneHeight)
                } else {
                    panel.scrollBounceBehavior(.basedOnSize)
                        .presentationDetents(typeSize.isAccessibilitySize || short
                            ? [.large] : [.height(compactPhoneHeight), .large])
                }
            }
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
        }
        #endif
    }

    private var panel: some View {
        ScrollView { contents }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FleetTheme.canvas.ignoresSafeArea())
        .foregroundStyle(FleetTheme.ink)
        .presentationBackground(FleetTheme.canvas)
        .accessibilityIdentifier("dashboard.chooseView.sheet")
    }

    private var contents: some View {
        VStack(alignment: .leading, spacing: 12) {
            masthead
            FleetMinerDetailGrid(maximumColumns: usesModeColumns ? 2 : 1,
                                 minimumColumnWidth: 205, spacing: 10) {
                option(.essentials)
                option(.full)
            }
            footer
        }
        .padding(16)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
    }

    private var masthead: some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Welcome to Hash Fleet")
                    .fleetFont(.title, weight: .bold)
                    .tracking(-0.6)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("dashboard.chooseView")
                Text("Choose your dashboard view.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                Image(BitsyMood.wave.assetName)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 68)
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var footer: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(spacing: 4) {
            layout {
                #if os(iOS)
                if offersWalkthrough {
                    Button { showingWalkthrough = true } label: {
                        Label("Show walkthrough", systemImage: "play.circle")
                            .fleetFont(.callout, weight: .semibold)
                            .foregroundStyle(FleetTheme.accent)
                            .multilineTextAlignment(.center)
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Practice with sample miners without choosing a view.")
                    .accessibilityIdentifier("dashboard.chooseView.walkthrough")
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                }
                #endif
                Button {
                    choose(.essentials)
                } label: {
                    Text("Not now")
                        .fleetFont(.callout, weight: .semibold)
                        .foregroundStyle(FleetTheme.secondary)
                        .frame(minWidth: 48, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("dashboard.chooseView.skip")
                .accessibilityHint("Starts in Essentials.")
            }
            Text("Change anytime in App settings.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("dashboard.chooseView.settingsNote")
        }
        .frame(maxWidth: .infinity)
    }

    private func option(_ mode: FleetPreferences.DashboardMode) -> some View {
        let detail = mode == .full ? "Adds comparisons, diagnostics, and API tools" : mode.summary
        let shape = RoundedRectangle(cornerRadius: 15)
        let isEssentials = mode == .essentials
        let layout = usesModeColumns
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 11))
        return Button { choose(mode) } label: {
            layout {
                Image(systemName: isEssentials ? "chart.line.uptrend.xyaxis" : "square.grid.2x2")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(isEssentials ? FleetTheme.accent : FleetTheme.chartThird)
                    .frame(width: 38, height: 38)
                    .background((isEssentials ? FleetTheme.accent : FleetTheme.chartThird).opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: usesModeColumns ? .center : .leading, spacing: 4) {
                    Text(mode.title).fleetFont(.headline)
                    Text(detail).fleetFont(.subheadline).foregroundStyle(FleetTheme.secondary)
                }
                .multilineTextAlignment(usesModeColumns ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: usesModeColumns ? .center : .leading)
                if !usesModeColumns { optionChevron }
            }
            .foregroundStyle(FleetTheme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: usesModeColumns ? 120 : 64,
                   maxHeight: usesModeColumns ? .infinity : nil, alignment: usesModeColumns ? .top : .center)
            .background(FleetTheme.surface, in: shape)
            .overlay(alignment: .topTrailing) {
                if usesModeColumns { optionChevron.padding(12).allowsHitTesting(false) }
            }
            .overlay {
                shape.strokeBorder(isEssentials ? FleetTheme.accent.opacity(0.46) : FleetTheme.separator)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .fleetPointerHover()
        .accessibilityLabel("\(mode.title). \(detail)")
        .accessibilityIdentifier("dashboard.chooseView.\(mode.rawValue)")
    }

    private var optionChevron: some View {
        Image(systemName: "chevron.forward")
            .fleetFont(.footnote, weight: .semibold)
            .foregroundStyle(FleetTheme.secondary)
            .accessibilityHidden(true)
    }
}
