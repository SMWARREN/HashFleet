import SwiftUI
import HashFleetCore

/// Miner-reported notices and the dashboard visibility control.
extension MinerDetailView {
    /// Only genuine reported fault flags, shown once and never derived from temperatures or model
    /// names. Absent flags stay silent rather than implying a healthy or unsupported device.
    func faultBanner(_ alerts: MinerReportedAlerts) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .fleetFont(.headline, weight: .semibold)
                    .foregroundStyle(FleetTheme.warning)
                    .frame(width: 38, height: 38)
                    .background(FleetTheme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Miner notices")
                        .fleetFont(.headline, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("detail.notice.title")
                    Text("Reported by this miner")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(alerts.messages.enumerated()), id: \.offset) { index, message in
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 5))
                            .foregroundStyle(FleetTheme.warning)
                            .accessibilityHidden(true)
                        Text(message)
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("detail.notice.message.\(index)")
                    }
                }
            }
            Divider().accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    dashboardMuteContext.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    dashboardMuteControl.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 5) {
                    dashboardMuteContext
                    dashboardMuteControl
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.warning.opacity(0.34), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail.reportedFaults")
    }

    private var dashboardMuteContext: some View {
        Text("Miner notices stay visible here.")
            .fleetFont(.caption)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var dashboardMuteControl: some View {
        if isNoticeSilenced {
            Label("Muted on dashboard", systemImage: "bell.slash.fill")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(FleetTheme.raised, in: Capsule())
                .frame(minHeight: 44)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Dashboard notice muted for 4 hours")
                .accessibilityIdentifier("detail.notice.silencedStatus")
        } else {
            Button {
                MinerNoticeSnoozeStore.snooze(for: device.id, defaults: store.defaults)
                withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.2)) {
                    isNoticeSilenced = true
                }
            } label: {
                Label("Mute on dashboard for 4 hours", systemImage: "bell.slash")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
            .accessibilityHint("The dashboard notice can return after four hours.")
            .accessibilityIdentifier("detail.notice.snooze")
        }
    }
}
