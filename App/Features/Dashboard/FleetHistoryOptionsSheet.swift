#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct FleetHistoryOptionsSheet: View {
    let showsComparison: Bool
    @Binding var window: HistoryWindow
    @Binding var displayMode: FleetHistoryDisplay
    @Environment(\.dismiss) private var dismiss
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var textScale
    #else
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                if showsComparison { chartView }
                savedRanges
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .padding(16)
            #else
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .foregroundColor(FleetTheme.ink)
        .frame(idealWidth: 520, idealHeight: showsComparison ? 452 : 362)
        .background(FleetTheme.canvas)
        .desktopSidebarText(id: "historyOptions.sheet")
        #else
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 520, height: showsComparison ? 452 : 362, startsCompactOnPhone: true)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("historyOptions.sheet")
        #endif
    }

    private var header: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return FleetHorizontalFit {
            HStack(spacing: 10) {
                desktopTitle.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                desktopClose
            }
        } fallback: {
            VStack(alignment: .leading, spacing: 8) {
                desktopTitle
                desktopClose
            }
        }
        .fleetCard(padding: 14, border: FleetTheme.accent.opacity(0.30), cornerRadius: 18)
        #else
        let shape = RoundedRectangle(cornerRadius: 18)
        return HStack(spacing: 10) {
            Text("History options")
                .fleetFont(.title2, weight: .bold)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("historyOptions.title")
            Spacer(minLength: 0)
            Button("Close history options", systemImage: "xmark", action: { dismiss() })
                .labelStyle(.iconOnly)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .frame(width: 44, height: 44)
                .background(FleetTheme.raised.opacity(0.85), in: Circle())
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("historyOptions.close")
        }
        .padding(14)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        #endif
    }

    private var chartView: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return VStack(alignment: .leading, spacing: 8) {
            Text("Chart view").fleetFont(.headline)
                .desktopSidebarText(id: "historyOptions.chartView", isHeading: true)
            DesktopOverviewAxis(stacked: textScale >= FleetTypography.expandedTextScale, rowSpacing: 6, stackSpacing: 6) {
                ForEach(FleetHistoryDisplay.allCases, id: \.self) { mode in
                    desktopOption(mode.title, id: "historyOptions.chartView.\(mode.rawValue)", selected: mode == displayMode) {
                        displayMode = mode
                        dismiss()
                    }
                }
            }
        }
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
        #else
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return VStack(alignment: .leading, spacing: 8) {
            Text("Chart view")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            layout {
                ForEach(FleetHistoryDisplay.allCases, id: \.self) { mode in
                    let selected = mode == displayMode
                    Button {
                        displayMode = mode
                        dismiss()
                    } label: {
                        Text(mode.title)
                            .fleetFont(.subheadline, weight: .semibold)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(selected ? FleetTheme.buttonInk : FleetTheme.ink)
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(selected ? FleetTheme.accent : FleetTheme.raised,
                                        in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("historyOptions.chartView.\(mode.rawValue)")
                }
            }
        }
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
        #endif
    }

    private var savedRanges: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Saved history")
                .fleetFont(.headline)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopSidebarText(id: "historyOptions.saved", isHeading: true)
                #else
                .accessibilityAddTraits(.isHeader)
                #endif
                .padding(.bottom, 4)
            ForEach(HistoryWindow.savedRanges) { range in
                let selected = range == window
                #if HASHFLEET_DESKTOP_ADAPTER
                desktopOption(range.rangeTitle, id: "dashboard.historyRange.\(range.identifier)", selected: selected) {
                    window = range
                    dismiss()
                }
                #else
                Button {
                    window = range
                    dismiss()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "calendar")
                            .foregroundStyle(FleetTheme.accent)
                            .accessibilityHidden(true)
                        Text(range.rangeTitle)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(FleetTheme.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .fleetFont(.subheadline, weight: selected ? .semibold : .medium)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .background(selected ? FleetTheme.accent.opacity(0.12) : FleetTheme.canvas,
                                in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("dashboard.historyRange.\(range.identifier)")
                #endif
            }
        }
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private var desktopTitle: some View {
        Text("History options").fleetFont(.title2, weight: .bold)
            .fixedSize(horizontal: false, vertical: true)
            .desktopSidebarText(id: "historyOptions.title", isHeading: true)
    }

    private var desktopClose: some View {
        Button(action: { dismiss() }, label: {
            DesktopSidebarGlyph(kind: .clear).icon(FleetTheme.secondary)
                .frame(minWidth: 44, minHeight: 44)
        })
        .desktopSidebarControl("Close history options", id: "historyOptions.close")
    }

    private func desktopOption(_ title: String, id: String, selected: Bool,
                               action: @MainActor @Sendable @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title).fleetFont(.subheadline, weight: selected ? .semibold : .medium)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if selected { DesktopSidebarGlyph(kind: .check).icon(FleetTheme.accent, size: 12) }
            }
            .padding(.horizontal, 10)
            // A stack probes with infinite width. Keep the Spacer inside the sheet's
            // finite width before SwiftCrossUI converts the button label size to Int.
            .frame(maxWidth: 520, minHeight: 44, alignment: .leading)
        }
        .desktopSidebarControl(title, id: id, status: selected ? "Selected" : "")
    }
    #endif
}
