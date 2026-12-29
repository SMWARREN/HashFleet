#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

/// The same guarded apply action in two presentations. Easy keeps the review and acknowledgement
/// together; Advanced retains the full payload card. Neither presentation owns a write path.
struct MinerTuningReview: View {
    let mode: MinerTuningControlMode
    let compactAdvanced: Bool
    let summary: String
    let stagedJSON: String?
    @Binding var riskAcknowledged: Bool
    let isBeyondReference: Bool
    let voltageRestriction: String?
    let isDemo: Bool
    let isOffline: Bool
    let isApplying: Bool
    let canApply: Bool
    let error: String?
    let statusMessage: String?
    #if HASHFLEET_DESKTOP_ADAPTER
    let onReview: @MainActor @Sendable () -> Void
    #else
    let onReview: () -> Void
    #endif

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        MinerControlsCard { reviewContent }
        #else
        Group {
            if mode == .easy {
                MinerControlsCard { reviewContent }
            } else {
                reviewContent.fleetCard(padding: FleetSurfaceSpacing.cardInset, fill: FleetTheme.surface,
                                        border: FleetTheme.separator, cornerRadius: 18)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(mode == .easy ? "tuningSession.easyReview" : "tuningSession.review")
        #endif
    }

    private var reviewContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            #if HASHFLEET_DESKTOP_ADAPTER
            easyReview
            #else
            if mode == .easy {
                easyReview
            } else {
                Label {
                    Text(compactAdvanced ? "Review changes" : "One settings update")
                } icon: {
                    Image(systemName: "curlybraces.square.fill")
                        .foregroundStyle(FleetTheme.accent)
                        .accessibilityHidden(true)
                }
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tuningSession.reviewTitle")
                if !compactAdvanced {
                    Text("The exact JSON stays here. One review flow covers the tuning change without a second screen.")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                MinerTuningPayloadView(stagedJSON: stagedJSON)
            }
            #endif
            feedback
            #if HASHFLEET_DESKTOP_ADAPTER
            let title = isApplying ? "Applying…" : "Apply tuning change"
            Button(title, action: onReview)
                .desktopSidebarControl(title, id: "tuningSession.apply")
                .disabled(!canApply)
            #else
            Button(action: onReview) {
                HStack {
                    Label(isApplying ? "Applying…" : "Apply tuning change", systemImage: "checkmark.shield.fill")
                    Spacer(minLength: 8)
                    if isApplying { ProgressView().controlSize(.small) }
                }
                .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
            .disabled(!canApply)
            .accessibilityIdentifier("tuningSession.apply")
            if mode == .advanced && !compactAdvanced {
                Text(isDemo ? "Demo mode shows the payload but never writes."
                     : "One confirmation sends the payload, refreshes current readings and records the result below.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            #endif
        }
    }

    private var easyReview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(summary)
                .fleetOverviewID("tuningSession.changeSummary")
                .fleetFont(.subheadline, weight: .semibold)
                .fixedSize(horizontal: false, vertical: true)
            if let voltageRestriction {
                reviewLabel(voltageRestriction, symbol: "lock.shield.fill")
                    .fleetFont(.caption, weight: .semibold)
                    .fleetOverviewInk(.red)
                    .fleetOverviewID("tuningSession.voltageRestriction")
            } else if isBeyondReference {
                reviewLabel("Above firmware reference. Extra heat, power and hardware risk.", symbol: "exclamationmark.octagon.fill")
                    .fleetFont(.caption, weight: .semibold)
                    .fleetOverviewInk(.red)
                    .fleetOverviewID("tuningSession.overReferenceWarning")
            }
            Text("Changes can increase heat and power and damage hardware. Reported choices are not safety guarantees.")
                .fleetFont(.caption)
                .fleetOverviewInk(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            #if HASHFLEET_DESKTOP_ADAPTER
            HStack(spacing: 8) {
                Text("I understand the hardware risks").desktopDecorativeText().fleetFont(.subheadline)
                DesktopLabeledSwitch(title: "I understand the hardware risks",
                                     id: "tuningSession.riskAcknowledgement", isOn: $riskAcknowledged)
                    .disabled(isApplying)
            }
            #else
            Toggle("I understand the hardware risks", isOn: $riskAcknowledged)
                .fleetFont(.subheadline)
                .disabled(isApplying)
                .accessibilityIdentifier("tuningSession.riskAcknowledgement")
            #endif
            if isDemo || isOffline {
                #if HASHFLEET_DESKTOP_ADAPTER
                let message = isDemo ? "Demo · no changes are sent" : "Read only · tuning changes unavailable"
                #else
                let message = isDemo ? "Demo · no changes are sent" : "Read only · reconnect to apply"
                #endif
                reviewLabel(message, symbol: "lock.fill")
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.warning)
                    .fleetOverviewID("tuningSession.writeRestriction")
            }
        }
    }

    private func reviewLabel(_ text: String, symbol: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Text(text)
        #else
        Label(text, systemImage: symbol)
        #endif
    }

    @ViewBuilder private var feedback: some View {
        if let error {
            Text(error)
                .fleetOverviewID("tuningSession.error")
                .fleetFont(.footnote)
                .fleetOverviewInk(FleetTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let statusMessage {
            reviewLabel(statusMessage, symbol: "checkmark.circle.fill")
                .fleetOverviewID("tuningSession.status")
                .fleetFont(.footnote, weight: .semibold)
                .fleetOverviewInk(FleetTheme.positive)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
struct MinerTuningPayloadView: View {
    let stagedJSON: String?

    var body: some View {
        if let stagedJSON {
            Text(stagedJSON)
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(FleetSurfaceSpacing.cardInset)
                .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("tuningSession.payload")
        } else {
            Text("Change a value to stage a valid firmware payload.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("tuningSession.payloadUnavailable")
        }
    }
}
#endif
