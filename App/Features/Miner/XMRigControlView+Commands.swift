import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import WinUI
#endif
#else
import SwiftUI
#endif
import HashFleetCore

extension XMRigControlView {
    var commands: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mining commands")
                .fleetOverviewID("xmrig.control.commands", heading: true)
                .fleetFont(.headline)
                .fleetOverviewInk(FleetTheme.ink)
            Text("Review the command before sending it to this miner.")
                .fleetFont(.footnote)
                .fleetOverviewInk(FleetTheme.secondary)
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopOverviewAxis(stacked: !usesColumns, rowSpacing: 12, stackSpacing: 12, rowAlignment: .top) {
                actionCard(.pause, applies: isPaused == false)
                actionCard(.resume, applies: isPaused == true)
            }
            #else
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 250, spacing: 12) {
                actionCard(.pause, applies: isPaused != true)
                actionCard(.resume, applies: isPaused != false)
            }
            #endif
        }
    }

    private func actionCard(_ action: Action, applies: Bool) -> some View {
        let enabled = applies && !isSending && canReview && isCurrent
        #if HASHFLEET_DESKTOP_ADAPTER
        return VStack(alignment: .leading, spacing: 6) {
            Text(action.summary).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action.title) { stageFixtureReview(action) }
                .desktopSidebarControl(action.title, id: "xmrig.control.\(action.rawValue)", help: action.summary)
                .disabled(!enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 12)
        #else
        return MinerControlsCard(fillsHeight: usesColumns) {
            Text(action.summary)
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, maxHeight: usesColumns ? .infinity : nil, alignment: .topLeading)
            Button {
                pendingAction = action
            } label: {
                Label(action.title, systemImage: action.symbol)
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: enabled ? .accent : .secondary, size: .compact, fullWidth: true))
            .disabled(!enabled)
            .accessibilityIdentifier("xmrig.control.\(action.rawValue)")
        }
        #endif
    }

    @ViewBuilder var feedback: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if isSending {
            Text("Sending fixture command…").fleetOverviewID("xmrig.control.sending").fleetFont(.footnote)
        }
        if let resultMessage {
            Text(resultMessage).fleetOverviewID("xmrig.control.result")
                .fleetFont(.footnote).fleetOverviewInk(FleetTheme.positive)
        }
        if let errorMessage {
            Text(errorMessage).fleetOverviewID("xmrig.control.error")
                .fleetFont(.footnote).fleetOverviewInk(FleetTheme.warning)
        }
        #else
        if isSending {
            ProgressView("Sending command…")
                .fleetFont(.footnote)
                .accessibilityIdentifier("xmrig.control.sending")
        }
        if let resultMessage {
            Label(resultMessage, systemImage: "checkmark.circle.fill")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.positive)
                .accessibilityIdentifier("xmrig.control.result")
        }
        if let errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.warning)
                .accessibilityIdentifier("xmrig.control.error")
        }
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    static func fixtureWorker(_ info: MinerInfo?) -> String? {
        guard let worker = info?.raw["hostname"]?.stringValue, !worker.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return worker
    }

    static func fixturePaused(_ info: MinerInfo?) -> Bool? {
        guard case .bool(let paused) = info?.raw["miningPaused"] else { return nil }
        return paused
    }

    private func stageFixtureReview(_ action: Action) {
        guard canReview, !isSending, fixtureReview == nil,
              let paused = isPaused, paused != (action == .pause), let worker = Self.fixtureWorker(snapshot?.info)
        else { return }
        fixtureReview = FixtureReview(action: action, worker: worker, wasPaused: paused)
    }

    func matchesReview(_ review: FixtureReview) -> Bool {
        canReview && isPaused == review.wasPaused && Self.fixtureWorker(snapshot?.info) == review.worker
            && Self.fixtureWorker(store.snapshot(for: device.id)?.info) == review.worker
    }

    func sendFixtureCommand(_ review: FixtureReview) {
        guard matchesReview(review), !isSending, let fixtureTransport else { return }
        isSending = true
        resultMessage = nil
        errorMessage = nil
        let client = XMRigAPIClient(fixtureDevice: device, fixtureTransport: fixtureTransport)
        commandTask = Task {
            defer { isSending = false }
            var attempted = false
            do {
                let fresh = try await client.summary()
                guard !Task.isCancelled else { return }
                guard matchesReview(review), Self.fixtureWorker(fresh) == review.worker,
                      Self.fixturePaused(fresh) == review.wasPaused else {
                    errorMessage = "The fixture's identity or mining state changed. Nothing was sent."
                    return
                }
                try Task.checkCancellation()
                attempted = true
                try await Self.execute(review.action, using: client)
                try Task.checkCancellation()
                let readback = try await client.summary()
                guard !Task.isCancelled, matchesReview(review) else {
                    fixtureStateUnverified = true
                    return
                }
                guard Self.fixtureWorker(readback) == review.worker,
                      Self.fixturePaused(readback) == (review.action == .pause) else {
                    fixtureStateUnverified = true
                    errorMessage = "Fixture command accepted, but the new state was not verified. No retry was sent."
                    return
                }
                fixtureReadback = MinerSnapshot(info: readback, updatedAt: .now)
                resultMessage = "Fixture \(review.action.rawValue) verified by a fresh read."
            } catch {
                if attempted { fixtureStateUnverified = true }
                if !Task.isCancelled {
                    errorMessage = attempted ? "Fixture command or readback failed. No retry was sent."
                        : "The fixture could not be refreshed. Nothing was sent."
                }
            }
        }
    }
    #else
    func sendConfirmedAction() {
        guard let action = confirmedAction else { return }
        confirmedAction = nil
        if store.isXMRigReviewFixture {
            samplePaused = action == .pause
        } else {
            send(action)
        }
    }

    private func send(_ action: Action) {
        guard canSend, !isSending else {
            errorMessage = "Controls are read only. Reconnect and refresh the saved miner first."
            return
        }
        isSending = true
        resultMessage = nil
        errorMessage = nil
        commandTask = Task {
            defer { isSending = false }
            do {
                // Re-read after confirmation. Cached UI state never authorizes a command.
                guard await store.refreshAfterWrite(for: device), canSend, !Task.isCancelled else {
                    errorMessage = "No current connection confirmed. Nothing was sent."
                    return
                }
                let token = MinerCredentialStore.token(for: device.keychainCredentialReference)
                let client = XMRigAPIClient(device: device, bearerToken: token, session: store.session)
                try Task.checkCancellation()
                try await Self.execute(action, using: client)
                let refreshed = await store.refreshAfterWrite(for: device)
                guard !Task.isCancelled else { return }
                resultMessage = "XMRig accepted the \(action.rawValue) command."
                    + (refreshed ? "" : " Fresh state is unavailable. Refresh before another command.")
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
    #endif

    private static func execute(_ action: Action, using client: XMRigAPIClient) async throws {
        switch action {
        case .pause: try await client.pause()
        case .resume: try await client.resume()
        }
    }
}
