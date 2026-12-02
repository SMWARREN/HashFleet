import SwiftUI
import WidgetKit
import AppIntents
import HashFleetCore

struct FleetWidgetRefreshButton: View {
    let presentation: FleetWidgetRefreshPresentation

    var body: some View {
        Group {
            if presentation.isEnabled {
                Button(intent: RefreshFleetWidgetIntent()) {
                    Group {
                        if presentation.isRefreshing {
                            // Indeterminate circular ProgressView becomes an empty capacity gauge
                            // in widgets. Archive an explicit activity ring instead of a blank spinner.
                            Circle()
                                .trim(from: 0.12, to: 0.85)
                                .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .frame(width: 16, height: 16)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(presentation.isRefreshing)
                .accessibilityLabel(presentation.isRefreshing ? "Refreshing fleet" : "Refresh fleet")
                .accessibilityHint(presentation.isRefreshing
                    ? "Reading local miners. The saved reading stays visible until this finishes."
                    : presentation.message ?? "Requires unlock and the miners' local network. Read only.")
                .accessibilityIdentifier("widget.refresh")
            } else {
                Link(destination: FleetWidgetTheme.deepLink) {
                    Image(systemName: "arrow.up.right")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Open Hash Fleet to prepare refresh")
                .accessibilityIdentifier("widget.prepareRefresh")
            }
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(FleetWidgetTheme.orange)
        .fleetWidgetAccentable(role: .badge)
    }
}
