#if HASHFLEET_DESKTOP_ADAPTER
#if os(Windows)
@_spi(Backends) import SwiftCrossUI
import class WinUI.Window
#else
import SwiftCrossUI
#if os(macOS)
import AppKit
#endif
#endif

typealias DesktopDashboardWelcomeSheet = FleetDashboardWelcomeSheet
#else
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

#endif

struct FleetDashboardWelcomeSheet: View {
    #if HASHFLEET_DESKTOP_ADAPTER
    let choose: @MainActor @Sendable (FleetPreferences.DashboardMode) -> Void
    let continueWithCurrent: @MainActor @Sendable () -> Void
    @Environment(\.desktopTextScale) private var textScale
    #if os(Windows)
    @Environment(\.window) private var window
    #endif
    private var expanded: Bool { textScale >= FleetTypography.expandedTextScale }

    init(choose: @escaping @MainActor @Sendable (FleetPreferences.DashboardMode) -> Void,
         continueWithCurrent: @escaping @MainActor @Sendable () -> Void) {
        self.choose = choose
        self.continueWithCurrent = continueWithCurrent
    }

    var body: some View {
        let limit = viewportLimit
        return GeometryReader { viewport in
            ScrollView {
                contents(modeColumns: viewport.size.width >= 480 && !expanded)
            }
            #if os(macOS)
            .inspect([.onCreate, .afterUpdate]) { (scroll: NSScrollView) in
                // The pinned AppKit backend gives its document the full viewport width.
                // Use overlay scrollers here so a legacy inset cannot clip the options.
                scroll.scrollerStyle = .overlay
            }
            #endif
        }
        .frame(idealWidth: limit.width, maxWidth: limit.width, idealHeight: limit.height, maxHeight: limit.height)
        .background(FleetTheme.canvas)
        .fleetOverviewInk(FleetTheme.ink)
        .fleetOverviewID("dashboard.chooseView.sheet")
    }

    private var viewportLimit: (width: Double, height: Double) {
        let preferred = (width: 540.0, height: expanded ? 560.0 : 390.0)
        #if os(Windows)
        if let root = (window as? WinUI.Window)?.content?.xamlRoot,
           root.size.width > 0, root.size.height > 0 {
            return (min(preferred.width, max(1, Double(root.size.width) - 80)),
                    min(preferred.height, max(1, Double(root.size.height) - 80)))
        }
        #endif
        return preferred
    }
    #else
    #if os(iOS)
    let floating: Bool
    let short: Bool
    let offersWalkthrough: Bool
    private let compactPhoneHeight: CGFloat = 440
    #endif
    let choose: (FleetPreferences.DashboardMode) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showingWalkthrough = false
    private var expanded: Bool { typeSize.isAccessibilitySize }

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
        ScrollView { contents(modeColumns: usesModeColumns) }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FleetTheme.canvas.ignoresSafeArea())
        .foregroundStyle(FleetTheme.ink)
        .presentationBackground(FleetTheme.canvas)
        .accessibilityIdentifier("dashboard.chooseView.sheet")
    }
    #endif

    private func contents(modeColumns: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            masthead
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopOverviewAxis(stacked: !modeColumns, rowSpacing: 10, stackSpacing: 10) { options(modeColumns) }
            #else
            FleetMinerDetailGrid(maximumColumns: modeColumns ? 2 : 1,
                                 minimumColumnWidth: 205, spacing: 10) {
                options(modeColumns)
            }
            #endif
            footer
        }
        .padding(16)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func options(_ modeColumns: Bool) -> some View {
        option(.essentials, usesModeColumns: modeColumns)
        option(.full, usesModeColumns: modeColumns)
    }

    private var masthead: some View {
        #if !HASHFLEET_DESKTOP_ADAPTER
        let shape = RoundedRectangle(cornerRadius: 20)
        #endif
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Welcome to Hash Fleet")
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .fleetOverviewID("dashboard.chooseView", heading: true)
                    #endif
                    .fleetFont(.title, weight: .bold)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .tracking(-0.6)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("dashboard.chooseView")
                    #endif
                Text("Choose your dashboard view.")
                    .fleetFont(.subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !expanded {
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopBundledArtwork(resource: "BitsyWave", width: 68, height: 68)
                    .frame(width: 72, height: 68)
                #else
                Image(BitsyMood.wave.assetName)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 68)
                    .accessibilityHidden(true)
                #endif
            }
        }
        .padding(14)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background { FleetWelcomeLighting(placement: .wideHero) }
        #else
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        #endif
    }

    private var footer: some View {
        #if !HASHFLEET_DESKTOP_ADAPTER
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        #endif
        return VStack(spacing: 4) {
            #if HASHFLEET_DESKTOP_ADAPTER
            skipButton
            #else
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
                skipButton
            }
            #endif
            Text("Change anytime in App settings.")
                .fleetFont(.footnote)
                .fleetOverviewInk(FleetTheme.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .fleetOverviewID("dashboard.chooseView.settingsNote")
        }
        .frame(maxWidth: .infinity)
    }

    private var skipButton: some View {
        Button {
            #if HASHFLEET_DESKTOP_ADAPTER
            continueWithCurrent()
            #else
            choose(.essentials)
            #endif
        } label: {
            Text("Not now")
                .fleetFont(.callout, weight: .semibold)
                .fleetOverviewInk(FleetTheme.secondary)
                .frame(minWidth: 48, minHeight: 48)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .contentShape(Rectangle())
                #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .desktopSidebarControl("Not now", id: "dashboard.chooseView.skip", help: "Starts in Essentials.", compactFocus: true)
        .buttonStyle(.plain)
        #else
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier("dashboard.chooseView.skip")
        .accessibilityHint("Starts in Essentials.")
        #endif
    }

    private func option(_ mode: FleetPreferences.DashboardMode, usesModeColumns: Bool) -> some View {
        let detail = mode == .full ? "Adds comparisons, diagnostics, and API tools" : mode.summary
        #if HASHFLEET_DESKTOP_ADAPTER
        return Button { choose(mode) } label: {
            DesktopMeasuredControlLabel {
                DesktopOverviewAxis(stacked: usesModeColumns, rowSpacing: 11, stackSpacing: 8) {
                    if !expanded {
                        Group {
                            if mode == .essentials {
                                DesktopFleetHistoryGlyph(kind: .trend, tint: FleetTheme.accent, size: 18)
                            } else {
                                FleetOverviewGlyph(kind: .columns, tint: FleetTheme.chartThird, size: 18)
                            }
                        }
                        .frame(maxWidth: usesModeColumns ? .infinity : 38, minHeight: 38)
                    }
                    optionMessage(mode: mode, detail: detail, centered: usesModeColumns)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: usesModeColumns ? 120 : 64, alignment: .center)
                .fleetCard(padding: 0, fill: FleetTheme.surface,
                           border: mode == .essentials ? FleetTheme.accent.opacity(0.46) : FleetTheme.separator,
                           cornerRadius: 15)
            }
        }
        .desktopSidebarControl("\(mode.title). \(detail)", id: "dashboard.chooseView.\(mode.rawValue)", compactFocus: true)
        .buttonStyle(.plain)
        #else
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
                optionMessage(mode: mode, detail: detail, centered: usesModeColumns)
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
        #endif
    }

    private func optionMessage(mode: FleetPreferences.DashboardMode, detail: String, centered: Bool) -> some View {
        VStack(alignment: centered ? .center : .leading, spacing: 4) {
            Text(mode.title).fleetFont(.headline)
            Text(detail).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
        }
        .multilineTextAlignment(centered ? .center : .leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var optionChevron: some View {
        Image(systemName: "chevron.forward")
            .fleetFont(.footnote, weight: .semibold)
            .foregroundStyle(FleetTheme.secondary)
            .accessibilityHidden(true)
    }
    #endif
}
