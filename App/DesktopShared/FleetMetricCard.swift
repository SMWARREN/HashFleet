#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

/// The production Overview metric card, also compiled by the desktop compatibility target.
struct FleetMetricCard: View {
    let presentation: FleetMetricCardPresentation

    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #endif

    init(_ presentation: FleetMetricCardPresentation) {
        self.presentation = presentation
    }

    init(title: String, value: String, unit: String, symbol: String,
         caption: String, identifier: String, accessibleValue: String) {
        self.init(FleetMetricCardPresentation(
            title: title, value: value, unit: unit, symbol: symbol,
            caption: caption, identifier: identifier, accessibleValue: accessibleValue
        ))
    }

    @ViewBuilder var body: some View {
        let content = VStack(alignment: .leading, spacing: 8) {
            heading
            reading
            caption
        }
        .frame(maxWidth: .infinity, maxHeight: fillsAvailableHeight ? .infinity : nil, alignment: .topLeading)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset, border: FleetTheme.separator)
        #if HASHFLEET_DESKTOP_ADAPTER
        content
        #else
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(presentation.title), \(presentation.accessibleValue). \(presentation.caption)")
            .accessibilityIdentifier(presentation.identifier)
        #endif
    }

    private var fillsAvailableHeight: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        true
        #else
        FleetLayout.isMac
        #endif
    }

    private var heading: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Text(presentation.title)
            .desktopTextAccessibility(id: presentation.identifier)
            .font(.headline)
            .foregroundColor(FleetTheme.ink)
        #else
        HStack(alignment: .firstTextBaseline) {
            Text(presentation.title)
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Image(systemName: presentation.symbol)
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityHidden(true)
        }
        #endif
    }

    private var reading: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        // A native wrapping label keeps the value and its unit under one UI Automation element.
        let value = presentation.unit.isEmpty ? presentation.value : "\(presentation.value) \(presentation.unit)"
        return Text(value)
            .desktopTextAccessibility(id: presentation.identifier + ".value", spokenText: presentation.accessibleValue)
            .font(.system(.title2, weight: .semibold))
            .foregroundColor(FleetTheme.ink)
        #else
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                metricValue
                metricUnit
            }
            VStack(alignment: .leading, spacing: 4) {
                metricValue
                metricUnit
            }
        }
        #endif
    }

    private var caption: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Text(presentation.caption)
            .desktopTextAccessibility(id: presentation.identifier + ".caption")
            .font(.footnote)
            .foregroundColor(FleetTheme.secondary)
        #else
        Text(presentation.caption)
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var metricValue: some View {
        Text(presentation.value)
            .fleetFont(.title2, weight: .semibold)
            .monospacedDigit()
            .fleetNumericUpdate(presentation.value, reduceMotion: reduceMotion)
    }

    @ViewBuilder
    private var metricUnit: some View {
        if !presentation.unit.isEmpty {
            Text(presentation.unit).fleetFont(.subheadline, weight: .medium).foregroundStyle(FleetTheme.secondary)
        }
    }
    #endif
}
