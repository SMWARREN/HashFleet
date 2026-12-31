import Foundation
import HashFleetCore
import ReportCore
import SwiftUI
import UWP
import WinUI

// Native window navigation hosts the pinned report card and diagnostic sections.
// Saved miners and the loopback simulator have separate reviews. Samples never accept changes.
final class MinerDashboard {
    private let window: Window
    private let client = VirtualMiner()
    var page = StackPanel()
    var fleet = PreviewFleet()
    var selected: PreviewFleet.Miner?
    var order = PreviewFleet.Sort.original
    var search = ""
    // The XAML visual tree owns COM objects, not the Swift projections captured
    // weakly by event handlers. Keep those projections alive only on this page.
    var navigationControls: [FrameworkElement] = []
    var simulatorHistory = SimulatorHistory()
    private(set) var snapshot: LabSnapshot?
    var saved: RosterWorkspace?
    let demoInputs = EstimateInputs(rate: 0.15, difficulty: 1e14)
    let localInputs = EstimateInputs()
    private(set) var generation = 0
    var returnToFleet = true
    var destination: DesktopRoute?
    var workspace: DesktopWorkspace?
    var preferredColumns = 0
    var refreshJob: Task<Void, Never>?
    var displayNotice: String?
    var appearance = 0
    var essentials = false
    var dashboardWindow = "1m"
    var hideSidebar = false
    private let missing = CommandLine.arguments.contains("--missing")

    init(window: Window) {
        self.window = window
        if !missing {
            selected = fleet.miners.first
            restoreDisplay()
        }
    }

    func start(_ title: String, _ subtitle: String, route: DesktopRoute? = nil) {
        refreshJob?.cancel()
        refreshJob = nil
        destination = missing ? nil : route
        workspace = nil
        generation += 1
        navigationControls.removeAll()
        page = StackPanel()
        if appearance != 0 { page.requestedTheme = appearance == 2 ? .dark : .light }
        FleetTheme.dark = appearance == 2 || (appearance == 0 && page.actualTheme == .dark)
        page.spacing = 12
        page.margin = .init(left: 20, top: 18, right: 20, bottom: 20)
        let scroll = ScrollViewer()
        scroll.content = page
        scroll.horizontalContentAlignment = .stretch
        scroll.background = sidebarStyle.brush(sidebarStyle.dark ? 0x060B0E : 0xFFFFFF)
        scroll.requestedTheme = FleetTheme.dark ? .dark : .light
        AutomationProperties.setAutomationId(scroll, "workspace.detail")
        let heading: FrameworkElement
        if destination == .dashboard {
            heading = dashboardHeading(title, subtitle)
        } else {
            heading = Text(title).fleetFont(.headline, weight: .semibold).accessibilityAddTraits(.isHeader).native
        }
        if destination != nil {
            let shell = DesktopWorkspace(owner: self, content: scroll, heading: heading)
            workspace = shell
            shell.grid.requestedTheme = scroll.requestedTheme
            window.content = shell.grid
        } else {
            window.content = scroll
            page.children.append(heading)
        }
        if destination != .dashboard { add(Text(subtitle).fleetFont(.subheadline).foregroundStyle(.warning)) }
    }

    func add<V: View>(_ element: V) { page.children.append(element.native) }

    func action(_ title: String, _ id: String, primary: Bool = false,
                _ work: @escaping (MinerDashboard) -> Void) {
        page.children.append(control(title, id, primary: primary, work))
    }

    func control(_ title: String, _ id: String, primary: Bool = false,
                 _ work: @escaping (MinerDashboard) -> Void) -> WinUI.Button {
        let button = WinUI.Button()
        button.content = Text(title).fleetFont(.subheadline, weight: .semibold).native
        button.horizontalAlignment = .stretch
        button.horizontalContentAlignment = .left
        button.minHeight = 44
        button.cornerRadius = .init(topLeft: 12, topRight: 12, bottomRight: 12, bottomLeft: 12)
        button.background = primary ? sidebarStyle.brush(sidebarStyle.dark ? 0x774909 : 0xFFB62E) : FleetTheme.surface.brush
        AutomationProperties.setName(button, title)
        AutomationProperties.setAutomationId(button, id)
        let expected = generation
        _ = button.click.addHandler { [weak self] _, _ in
            guard let self, self.generation == expected else { return }
            work(self)
        }
        return button
    }

    private var reading: MinerInfo {
        if let saved { return saved.current?.info ?? MinerInfo(raw: [:]) }
        return snapshot?.info ?? selected?.info ?? MinerInfo(raw: [:])
    }

    var name: String {
        if let saved { return saved.selection?.name ?? "My miners" }
        return snapshot == nil ? (selected?.name ?? "Sample miner") : "Virtual Gamma"
    }

    func overview(_ message: String? = nil) {
        returnToFleet = false
        if let saved { return showRoster(saved, message: message) }
        start(name, message ?? (snapshot == nil ? "Demo fleet · Sample readings" : "Local simulator · No hardware"), route: .miner)
        let observed = snapshot?.observedAt ?? selected.map { _ in fleet.capturedAt }
        let reportID = snapshot == nil ? (selected?.id ?? 1) : 1
        let miner = reportRow(id: reportID, info: reading, observed: observed,
                              captured: snapshot == nil ? fleet.capturedAt : Date())
        var panels: [FrameworkElement] = [FleetReportMinerPreview(miner: miner).native, detailPanel {
            action("Miner diagnostics", "diagnostics") { $0.diagnostics() }
            if snapshot != nil || selected != nil {
                action("History & mining activity", "history") { $0.history(aggregate: false) }
            }
        }]
        if let snapshot {
            panels.append(detailPanel { simulatorControls(snapshot) })
        } else if selected != nil {
            panels.append(detailPanel {
                add(Text("Virtual miner").fleetFont(.headline, weight: .semibold))
                action("Connect Virtual Gamma", "connect", primary: true) { $0.load() }
                add(Text("Start the virtual_settings.py simulator on this machine first. Only 127.0.0.1:18388 is used.")
                    .fleetFont(.caption).foregroundStyle(.secondary))
            })
        }
        if let snapshot {
            let model = simulatorHistory.detail(info: snapshot.info, observed: snapshot.observedAt)
            panels += DetailCards(model, owner: self).elements(style: sidebarStyle)
        } else if let selected {
            panels += DetailCards(selected.detail(observed: fleet.capturedAt), owner: self).elements(style: sidebarStyle)
        }
        cards(panels, detail: true)
    }

    private func simulatorControls(_ snapshot: LabSnapshot) {
        add(Text("Automatic cooling: \(snapshot.target) °C   ·   Pool 0: \(snapshot.pool.rawValue)"))
        action("Edit automatic cooling", "cooling") { $0.cooling(snapshot) }
        action("Edit pool slot 0", "pool") { $0.pool(snapshot) }
        action("Refresh readings", "refresh") { $0.load() }
        action("Disconnect simulator", "disconnect") { owner in
            owner.snapshot = nil
            owner.simulatorHistory = SimulatorHistory()
            owner.overview()
        }
    }

    func diagnostics() {
        start("Miner diagnostics", name, route: .miner)
        action("Back to dashboard", "back") { $0.overview() }
        let sections = MinerDiagnosticsView(model: MinerDiagnosticsModel(info: reading))
        page.children.append(sections.readings(controls: &navigationControls))
        if let snapshot {
            add(Text("Firmware: settings-lab-1   ·   Pool 0: \(snapshot.pool.rawValue)"))
        }
    }

    private func cooling(_ current: LabSnapshot) {
        start("Automatic cooling", "Current target: \(current.target) °C · Enter a different whole number from 35 to 66.")
        let field = TextBox()
        field.placeholderText = "Target temperature (°C)"
        AutomationProperties.setName(field, "Target temperature")
        AutomationProperties.setAutomationId(field, "target")
        page.children.append(field)
        let error = TextBlock()
        error.textWrapping = .wrap
        error.foreground = FleetTheme.warning.brush
        page.children.append(error)
        action("Review cooling change", "review", primary: true) { owner in
            guard let value = Int(field.text), (35...66).contains(value), current.target != value else {
                error.text = "Choose a new target from 35 to 66 °C. Nothing sent."
                return
            }
            owner.review(.cooling(value), current, "Automatic cooling: \(current.target) °C → \(value) °C")
        }
        cancel()
    }

    private func pool(_ current: LabSnapshot) {
        start("Pool slot 0", "Configured: \(current.pool.rawValue) · SV1 · Port 3333 · Worker demo")
        let next: LabPool = current.pool == .primary ? .backup : .primary
        action("Review switch to \(next.rawValue)", "review", primary: true) {
            $0.review(.pool(next), current, "Pool 0: \(current.pool.rawValue) → \(next.rawValue) · SV1 · Port 3333 · Worker demo")
        }
        cancel()
    }

    private func review(_ change: LabChange, _ current: LabSnapshot, _ summary: String) {
        start("Review changes", "Virtual Gamma · 127.0.0.1:18388 · Simulator only")
        add(Text(summary).fleetFont(.subheadline, weight: .semibold))
        cancel()
        action("Apply to virtual miner", "apply", primary: true) { $0.load(change, current) }
    }

    private func cancel() {
        action("Cancel", "cancel") { $0.overview("Cancelled. Nothing sent.") }
    }

    func load(_ change: LabChange? = nil, _ current: LabSnapshot? = nil) {
        start("Virtual Gamma", change == nil ? "Reading settings…" : "Checking device, applying once and verifying…")
        guard let dispatcher = page.dispatcherQueue else { return }
        let expected = generation
        Task.detached { [weak self, client] in
            let result: LabSnapshot?
            let message: String?
            do {
                if let change, let current {
                    result = try await client.apply(change, reviewing: current)
                    message = "Verified on Virtual Gamma."
                } else {
                    result = try await client.read()
                    message = nil
                }
            } catch {
                result = nil
                if case LabError.unconfirmed = error {
                    message = "Change not confirmed. Reconnect to check before retrying."
                } else {
                    message = "Simulator unavailable or settings changed. Nothing sent. Reconnect to refresh."
                }
            }
            _ = try? dispatcher.tryEnqueue { [weak self] in
                guard let self, self.generation == expected else { return }
                if let result {
                    self.simulatorHistory.record(result.info, observedAt: result.observedAt)
                } else {
                    self.simulatorHistory = SimulatorHistory()
                }
                self.snapshot = result
                self.overview(message)
            }
        }
    }
}
