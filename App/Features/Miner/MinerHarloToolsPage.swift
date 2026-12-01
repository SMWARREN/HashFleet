import SwiftUI
import HashFleetCore

/// Harlo OS extras from the published local API: updates, time, schedules, lighting,
/// Discord alerts, Matter power plug, network, LAN fleet, web logs and factory reset.
/// Every write is a single request; destructive ones always confirm.
struct MinerHarloToolsPage: View {
    let device: MinerDevice
    @Bindable var store: FleetStore

    @State private var updates: [String: JSONValue] = [:]
    @State private var time: [String: JSONValue] = [:]
    @State private var schedules: [[String: JSONValue]] = []
    @State private var lighting: [String: JSONValue] = [:]
    @State private var discord: [String: JSONValue] = [:]
    @State private var matter: [String: JSONValue] = [:]
    @State private var network: [String: JSONValue] = [:]
    @State private var fleet: [String: JSONValue] = [:]

    @State private var ntpServer = ""
    @State private var timezone = ""
    @State private var webhook = ""
    @State private var alertsEnabled = false
    @State private var cooldown = 300
    @State private var plugCode = ""
    @State private var plugAddress = ""
    @State private var minerName = ""
    @State private var wifiSSID = ""
    @State private var wifiPassword = ""
    @State private var wifiNetworks: [String] = []

    @State private var schedSlot = 1
    @State private var schedTime = "21:00"
    @State private var schedDays: Set<Int> = [1, 2, 3, 4, 5]
    @State private var schedKind = 0
    @State private var schedFreq = 500
    @State private var schedMV = 1150
    @State private var schedFan = 60

    @State private var busy = false
    @State private var activeLoads = 0
    @State private var expandedTool: Tool?
    @State private var message: String?
    @State private var failure: String?
    @State private var confirm: ConfirmAction?
    @State private var confirmedAction: ConfirmAction?
    @Environment(\.dynamicTypeSize) private var textSize

    #if DEBUG
    init(device: MinerDevice, store: FleetStore) {
        self.device = device
        self.store = store
    }

    /// Seeds loaded Harlo data so tests render the populated cards without contacting a miner.
    init(device: MinerDevice, store: FleetStore, preview: HarloPreview) {
        self.device = device
        self.store = store
        _updates = State(initialValue: preview.updates)
        _time = State(initialValue: preview.time)
        _schedules = State(initialValue: preview.schedules)
        _lighting = State(initialValue: preview.lighting)
        _discord = State(initialValue: preview.discord)
        _matter = State(initialValue: preview.matter)
        _network = State(initialValue: preview.network)
        _fleet = State(initialValue: preview.fleet)
        _wifiNetworks = State(initialValue: preview.wifiNetworks)
        _message = State(initialValue: preview.message)
        _failure = State(initialValue: preview.failure)
        _minerName = State(initialValue: preview.minerName)
        _ntpServer = State(initialValue: preview.ntpServer)
        _timezone = State(initialValue: preview.timezone)
        _webhook = State(initialValue: preview.webhook)
        _plugCode = State(initialValue: preview.plugCode)
        _plugAddress = State(initialValue: preview.plugAddress)
        _wifiSSID = State(initialValue: preview.wifiSSID)
    }
    #endif

    struct ConfirmAction: Identifiable {
        let id = UUID()
        let title: String
        let buttonTitle: String
        let symbol: String
        let detail: String
        var showsVersions = false
        var installedVersion: String? = nil
        var updateVersion: String? = nil
        let run: () async throws -> Void
    }

    private var client: HarloOSClient {
        HarloOSClient(adapter: MinerFirmwareAdapter(device: device, session: store.session))
    }
    private var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }
    private var controlsDisabled: Bool { busy || confirmedAction != nil || store.isDemo }
    private static let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    private static let scheduleKinds = ["Stop mining", "Start mining", "Reboot", "Tuning", "Fan speed", "Display on", "Display off"]

    private enum Tool: String {
        case name, time, schedules, lighting, network, wifi, fleet, alerts, matter, maintenance
    }

    private var deviceTools: [Tool] {
        lighting["zones"] == nil ? [.name, .time, .schedules] : [.name, .time, .schedules, .lighting]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                masthead
                feedback
                updatesCard.disabled(controlsDisabled)
                toolGroup("Device & automation", tools: deviceTools)
                toolGroup("Connections", tools: [.network, .wifi, .fleet])
                toolGroup("Integrations", tools: [.alerts, .matter])
                toolPanel(.maintenance)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(FleetTheme.canvas)
        .navigationTitle("Harlo OS")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("Harlo OS tools")
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $confirm, onDismiss: performConfirmedAction) { action in
            MinerHarloCommandReview(device: device, action: action) {
                confirmedAction = action
            }
        }
    }

    // MARK: Cards

    private var masthead: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Harlo OS tools")
                    .fleetFont(.title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("harlo.title")
                Text(device.name)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                if store.isDemo {
                    Text("Demo tools are read only.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                Image(systemName: "square.grid.2x2")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    @ViewBuilder private var feedback: some View {
        if busy || activeLoads > 0 {
            ProgressView(busy ? "Sending command…" : "Loading miner tools…")
                .fleetFont(.footnote)
                .accessibilityIdentifier("harlo.loading")
        }
        if let message {
            Label(message, systemImage: "checkmark.circle.fill")
                .fleetFont(.footnote).foregroundStyle(FleetTheme.positive)
                .accessibilityIdentifier("harlo.result")
        }
        if let failure {
            Label(failure, systemImage: "exclamationmark.triangle.fill")
                .fleetFont(.footnote).foregroundStyle(FleetTheme.warning)
                .accessibilityIdentifier("harlo.error")
        }
    }

    private var updatesCard: some View {
        let available = updates["available"]?.boolValue
        let version = reportedVersion(updates["version"])
        let installed = reportedVersion(updates["installed_version"])
        let phase = updates["phase"]?.stringValue
        let updateInProgress = ["downloading", "verifying", "installing", "rebooting"].contains(phase?.lowercased() ?? "")
        return MinerControlsCard {
            MinerControlsHeader(title: "Firmware updates",
                                subtitle: available == true ? "An update is available."
                                    : available == false ? "Firmware is up to date." : "Check Harlo’s update server.",
                                symbol: "arrow.down.circle")
            Divider().accessibilityHidden(true)
            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 3,
                                 minimumColumnWidth: 135, spacing: 8) {
                updateValue("Installed", installed, id: "installed")
                if available == true {
                    updateValue("Available", version, id: "available")
                }
                if let phase, phase != "ready", phase != "idle" {
                    updateValue("Status", phase, id: "phase")
                }
            }
            actionRow {
                button("Check for updates", id: "harlo.updateCheck", tone: available == true ? .secondary : .accent) {
                    try await client.checkForUpdate()
                }
                if available == true {
                    Button(version.map { "Install \($0)" } ?? "Install update") {
                        confirm = ConfirmAction(
                            title: "Install firmware update?",
                            buttonTitle: "Install update",
                            symbol: "arrow.down.circle",
                            detail: "Mining stops while the miner downloads, verifies and installs the update. The miner then reboots.",
                            showsVersions: true,
                            installedVersion: installed,
                            updateVersion: version
                        ) { try await client.installUpdate() }
                    }
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
                    .disabled(updateInProgress)
                    .accessibilityIdentifier("harlo.updateInstall")
                }
            }
            if available == true, let version {
                Toggle("Hide notice for \(version)", isOn: Binding(
                    get: { updates["ignored"]?.boolValue == true },
                    set: { hide in
                        perform(hide ? "Update notice hidden" : "Update notice restored") {
                            try await client.setUpdateIgnored(version: version, ignored: hide)
                        }
                    }
                ))
                .accessibilityIdentifier("harlo.updateIgnore")
            }
        }
    }

    private func reportedVersion(_ value: JSONValue?) -> String? {
        guard let version = value?.stringValue, !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return version
    }

    private func updateValue(_ label: String, _ value: String?, id: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            Text(value ?? "Not reported")
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityIdentifier("harlo.update.\(id)")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(FleetTheme.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
    }

    private var nameCard: some View {
        toolCard(.name, "Miner name", "Name shown on the miner’s screen and web page.", "tag") {
            Text("Leave blank to use the model name.")
                .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                TextField("Miner name", text: $minerName).textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                button("Save", id: "harlo.nameSave") { try await client.setMinerName(minerName) }
            }
        }
    }

    private var wifiCard: some View {
        toolCard(.wifi, "Wi-Fi", "Find or join a wireless network.", "wifi") {
            actionRow {
                button("Scan", id: "harlo.wifiScan", tone: .secondary) {
                    wifiNetworks = try await client.wifiNetworks()
                }
                if !wifiNetworks.isEmpty {
                    Menu(wifiSSID.isEmpty ? "Choose network" : wifiSSID) {
                        ForEach(wifiNetworks, id: \.self) { ssid in Button(ssid) { wifiSSID = ssid } }
                    }
                    .accessibilityIdentifier("harlo.wifiNetworks")
                }
            }
            TextField("Network name", text: $wifiSSID).textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityIdentifier("harlo.wifiNetworkName")
            SecureField("Password", text: $wifiPassword).textFieldStyle(.roundedBorder)
            Button("Connect") {
                let ssid = wifiSSID, pass = wifiPassword
                confirm = ConfirmAction(
                    title: "Connect the miner to \(ssid)?",
                    buttonTitle: "Connect",
                    symbol: "wifi",
                    detail: "The miner leaves its current network. If the password is wrong you may need its HARLO-SETUP access point to recover."
                ) {
                    try await client.connectWiFi(ssid: ssid, password: pass)
                    wifiPassword = ""
                }
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
            .disabled(wifiSSID.isEmpty)
            .accessibilityIdentifier("harlo.wifiConnect")
        }
    }

    private var timeCard: some View {
        toolCard(.time, "Time", "Clock, time zone, and synchronization.", "clock") {
            row("Miner time", time["local_time"]?.stringValue)
            row("Synced", time["synced"]?.boolValue.map { $0 ? "Yes" : "No" })
            TextField("NTP server", text: $ntpServer).textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField("Timezone (e.g. America/New_York)", text: $timezone).textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            actionRow {
                button("Save", id: "harlo.timeSave") { try await client.setTime(server: ntpServer, timezone: timezone) }
                button("Use local time zone", id: "harlo.timeZoneLocal", tone: .secondary) {
                    try await client.setTime(server: ntpServer, timezone: TimeZone.current.identifier)
                }
                button("Sync now", id: "harlo.timeSync", tone: .secondary) { try await client.syncTime() }
            }
        }
    }

    private var schedulesCard: some View {
        toolCard(.schedules, "Schedules", "Run up to eight timed actions on the miner.", "calendar") {
            if schedules.isEmpty {
                Text("No schedules saved.").fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
            ForEach(Array(schedules.enumerated()), id: \.offset) { _, s in
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(harloScheduleAction(s))
                            .fleetFont(.subheadline, weight: .semibold)
                            .foregroundStyle(FleetTheme.ink)
                        Text(harloScheduleTiming(s))
                            .fleetFont(.caption)
                            .foregroundStyle(FleetTheme.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let id = s["id"]?.intValue {
                        Button(role: .destructive) {
                            perform("Schedule \(id) deleted") { try await client.deleteSchedule(slot: id) }
                        } label: {
                            Image(systemName: "trash").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Delete schedule \(id)")
                        .accessibilityIdentifier("harlo.scheduleDelete.\(id)")
                    }
                }
            }
            Divider()
            actionRow {
                Stepper("Slot \(schedSlot)", value: $schedSlot, in: 1...8)
                TextField("Time (HH:MM)", text: $schedTime)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: textSize.isAccessibilitySize ? nil : 112)
                    .accessibilityIdentifier("harlo.scheduleTime")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 74 : 43), spacing: 5)], spacing: 5) {
                ForEach(0..<7, id: \.self) { day in
                    scheduleDayButton(day)
                }
            }
            Picker("Action", selection: $schedKind) {
                ForEach(Self.scheduleKinds.indices, id: \.self) { Text(Self.scheduleKinds[$0]).tag($0) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("harlo.scheduleAction")
            .onChange(of: schedKind) { FleetHaptics.selection() }
            if schedKind == 3 {
                actionRow {
                    Stepper("\(schedFreq) MHz", value: $schedFreq, in: 100...1200, step: 5)
                        .accessibilityIdentifier("harlo.scheduleFrequency")
                    Stepper("\(schedMV) mV", value: $schedMV, in: 900...1400, step: 5)
                        .accessibilityIdentifier("harlo.scheduleVoltage")
                }
            } else if schedKind == 4 {
                Stepper("Fan \(schedFan)%", value: $schedFan, in: 20...100, step: 5)
                    .accessibilityIdentifier("harlo.scheduleFan")
            }
            button("Save schedule", id: "harlo.scheduleSave") {
                let body = try HarloOSClient.scheduleBody(
                    enabled: true, days: Array(schedDays), time: schedTime, action: scheduleAction
                )
                try await client.saveSchedule(slot: schedSlot, body: body)
            }
        }
    }

    private func scheduleDayButton(_ day: Int) -> some View {
        let selected = schedDays.contains(day)
        let shape = RoundedRectangle(cornerRadius: 10)
        return Button {
            if selected { schedDays.remove(day) } else { schedDays.insert(day) }
        } label: {
            Text(Self.dayNames[day])
                .fleetFont(.caption2, weight: .semibold)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(FleetTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? FleetTheme.accent.opacity(0.18) : FleetTheme.surface, in: shape)
                .overlay { shape.strokeBorder(selected ? FleetTheme.accent : FleetTheme.controlBorder) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Calendar(identifier: .gregorian).weekdaySymbols[day])
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var lightingCard: some View {
        toolCard(.lighting, "Lighting", "Fan light zones and effects.", "lightbulb") {
            let rules = lighting["rules"]?.objectValue ?? [:]
            Toggle("Automatic lighting", isOn: Binding(
                get: { rules["enabled"]?.boolValue == true },
                set: { on in perform("Automatic lighting \(on ? "on" : "off")") { try await client.setAutomaticLighting(on) } }
            ))
            .accessibilityIdentifier("harlo.lightAuto")
            ForEach(Array((lighting["zones"]?.arrayValue ?? []).compactMap(\.objectValue).enumerated()), id: \.offset) { _, z in
                let zone = z["zone"]?.intValue ?? 1
                let effect = z["effect"]?.intValue ?? 1
                HStack {
                    Text("Zone \(zone)").fleetFont(.subheadline)
                    Spacer()
                    Menu(HarloOSClient.lightEffects[safe: effect] ?? "Effect") {
                        ForEach(HarloOSClient.lightEffects.indices, id: \.self) { idx in
                            Button(HarloOSClient.lightEffects[idx]) {
                                perform("Zone \(zone) set to \(HarloOSClient.lightEffects[idx])") {
                                    try await client.setZone(
                                        zone, on: idx != 0, colorHex: z["color"]?.stringValue ?? "ffffff",
                                        brightness: z["brightness"]?.intValue ?? 50, effect: idx
                                    )
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("harlo.zone.\(zone)")
                }
            }
            button("Preview block-found lighting", id: "harlo.lightTest", tone: .secondary) {
                try await client.testLighting(event: "block")
            }
        }
    }

    private var alertsCard: some View {
        toolCard(.alerts, "Discord alerts",
                 discord["webhook_configured"]?.boolValue == true ? "Webhook saved." : "Set up webhook delivery.", "bell") {
            Toggle("Enable alerts", isOn: $alertsEnabled).accessibilityIdentifier("harlo.alertsEnabled")
            SecureField("Webhook URL (blank keeps the saved one)", text: $webhook).textFieldStyle(.roundedBorder)
            Stepper("At most one message every \(cooldown)s", value: $cooldown, in: 0...86_400, step: 60)
            actionRow {
                button("Save", id: "harlo.alertsSave") {
                    try await client.saveDiscord(current: discord, enabled: alertsEnabled,
                                                 webhookURL: webhook.isEmpty ? nil : webhook, cooldownSeconds: cooldown)
                    webhook = ""
                }
                button("Send test", id: "harlo.alertsTest", tone: .secondary) { try await client.testDiscord() }
            }
            if let last = discord["last_delivery"]?.stringValue {
                Text("Last delivery: \(last)").fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
        }
    }

    private var matterCard: some View {
        let configured = matter["configured"]?.boolValue ?? matter["paired"]?.boolValue ?? false
        return toolCard(.matter, "Matter smart plug", "Measure wall power with a paired plug.", "powerplug") {
            if configured {
                row("Plug power", matter["power_w"]?.doubleValue.map { String(format: "%.1f W", $0) })
                row("State", matter["state"]?.stringValue)
                actionRow {
                    Button("Unpair") {
                        confirm = ConfirmAction(
                            title: "Unpair the plug?", buttonTitle: "Unpair plug", symbol: "powerplug",
                            detail: "Deletes the saved pairing and tries to remove it from the plug. The outlet stays on."
                        ) {
                            try await client.unpairPlug()
                        }
                    }
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                    .accessibilityIdentifier("harlo.matterUnpair")
                    Button("Forget locally") {
                        confirm = ConfirmAction(
                            title: "Forget the plug?", buttonTitle: "Forget plug", symbol: "powerplug",
                            detail: "Deletes the saved pairing on the miner only."
                        ) {
                            try await client.forgetPlug()
                        }
                    }
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                    .accessibilityIdentifier("harlo.matterForget")
                }
            } else {
                TextField("Matter setup code", text: $plugCode).textFieldStyle(.roundedBorder)
                TextField("Plug IP address (optional)", text: $plugAddress).textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                button("Pair plug", id: "harlo.matterPair") {
                    try await client.pairPlug(setupCode: plugCode, address: plugAddress)
                    plugCode = ""
                }
            }
        }
    }

    private var networkCard: some View {
        let interfaces = (network["interfaces"]?.arrayValue ?? []).compactMap(\.objectValue)
        return toolCard(.network, "Network", "Connection status and addresses.", "network") {
            if interfaces.isEmpty {
                Text("No network interfaces reported.")
                    .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
            ForEach(Array(interfaces.enumerated()), id: \.offset) { _, n in
                let state = n["available"]?.boolValue == false ? "Not available"
                    : n["active"]?.boolValue == true ? "Active" : n["connected"]?.boolValue == true ? "Connected" : "Inactive"
                row(n["id"]?.stringValue?.capitalized ?? "Interface",
                    [state, n["ip"]?.stringValue, n["ssid"]?.stringValue].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
            }
        }
    }

    private var fleetCard: some View {
        let devices = (fleet["devices"]?.arrayValue ?? []).compactMap(\.objectValue)
        return toolCard(.fleet, "Nearby miners",
                        fleet["devices"] == nil ? "Discover miners on the local network." : "\(devices.count) found on the local network.",
                        "dot.radiowaves.left.and.right") {
            ForEach(Array(devices.prefix(12).enumerated()), id: \.offset) { _, d in
                row(d["name"]?.stringValue ?? d["model"]?.stringValue ?? "Miner",
                    "\(d["ip"]?.stringValue ?? "") · \(d["online"]?.boolValue == true ? "online" : "offline")")
            }
            button(fleet["scanning"]?.boolValue == true ? "Scanning…" : "Scan LAN", id: "harlo.fleetScan", tone: .secondary) {
                try await client.scanFleet()
            }
        }
    }

    private var maintenanceCard: some View {
        toolCard(.maintenance, "Maintenance", "Web logging and factory reset.", "wrench.and.screwdriver") {
            actionRow {
                button("Pause web logs", id: "harlo.logsPause", tone: .secondary) { try await client.setWebLogging(false) }
                button("Resume web logs", id: "harlo.logsResume", tone: .secondary) { try await client.setWebLogging(true) }
            }
            Divider().accessibilityHidden(true)
            Text("Factory reset erases the miner’s saved settings.")
                .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            Button("Factory reset", role: .destructive) {
                confirm = ConfirmAction(
                    title: "Factory reset this miner?",
                    buttonTitle: "Factory reset",
                    symbol: "exclamationmark.triangle",
                    detail: "Erases all saved settings, including Wi-Fi, pools, tuning and fans. The miner restarts with ASIC power off. Set it up again on its HARLO-SETUP Wi-Fi."
                ) { try await client.factoryReset() }
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
            .accessibilityIdentifier("harlo.factoryReset")
        }
    }

    // MARK: Helpers

    private var scheduleAction: HarloOSClient.ScheduleAction {
        switch schedKind {
        case 0: .stop
        case 1: .start
        case 2: .reboot
        case 3: .tuning(frequencyMHz: schedFreq, coreMV: schedMV)
        case 4: .fanPercent(channel: 1, percent: schedFan)
        case 5: .display(on: true)
        default: .display(on: false)
        }
    }

    private func toolGroup(_ title: String, tools: [Tool]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
            if usesColumns, let expandedTool, let index = tools.firstIndex(of: expandedTool) {
                toolGrid(Array(tools.prefix(upTo: index)))
                toolPanel(expandedTool)
                toolGrid(Array(tools.dropFirst(index + 1)))
            } else {
                toolGrid(tools)
            }
        }
    }

    @ViewBuilder private func toolGrid(_ tools: [Tool]) -> some View {
        if !tools.isEmpty {
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 280, spacing: 10) {
                ForEach(tools, id: \.self) { tool in toolPanel(tool) }
            }
        }
    }

    @ViewBuilder private func toolPanel(_ tool: Tool) -> some View {
        switch tool {
        case .name: nameCard
        case .time: timeCard
        case .schedules: schedulesCard
        case .lighting: lightingCard
        case .network: networkCard
        case .wifi: wifiCard
        case .fleet: fleetCard
        case .alerts: alertsCard
        case .matter: matterCard
        case .maintenance: maintenanceCard
        }
    }

    private func toolCard<Content: View>(_ id: Tool, _ title: String, _ subtitle: String, _ symbol: String,
                                         @ViewBuilder content: @escaping () -> Content) -> some View {
        let expanded = expandedTool == id
        return MinerControlsCard(fillsHeight: usesColumns && expandedTool == nil) {
            Button {
                expandedTool = expanded ? nil : id
            } label: {
                HStack(spacing: 10) {
                    MinerControlsHeader(title: title, subtitle: subtitle, symbol: symbol)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("harlo.section.\(id.rawValue)")
            if expanded {
                Divider().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10, content: content)
                    .disabled(controlsDisabled)
            }
        }
    }

    private func actionRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8, content: content)
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8, content: content)
        }
    }

    private func row(_ label: String, _ value: String?) -> some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return layout {
            Text(label).fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(value ?? "Not reported").fleetFont(.caption, design: .monospaced).foregroundStyle(FleetTheme.ink)
        }
    }

    private func button(_ title: String, id: String, tone: FleetPrimaryButtonStyle.Tone = .accent,
                        _ run: @escaping () async throws -> Void) -> some View {
        Button(title) { perform(title, run) }
            .buttonStyle(FleetPrimaryButtonStyle(tone: tone, size: .compact))
            .accessibilityIdentifier(id)
    }

    private func performConfirmedAction() {
        guard let action = confirmedAction else { return }
        perform(action.buttonTitle, confirmed: true, action.run)
        confirmedAction = nil
    }

    private func perform(_ label: String, confirmed: Bool = false, _ run: @escaping () async throws -> Void) {
        guard !busy else { return }
        message = nil
        failure = nil
        guard !store.isDemo, MinerWriteAvailability.allows(
            store.snapshot(for: device.id), device: device, currentDevices: store.visibleDevices, isDemo: store.isDemo
        ) else {
            failure = "Miner offline or stale. Refresh first. Nothing was sent."
            return
        }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                try await run()
                FleetHaptics.success()
                message = confirmed ? "Request accepted · \(label)" : "\(label) · done"
                await load()
                _ = await store.refreshAfterWrite(for: device)
            } catch {
                FleetHaptics.error()
                failure = "Not applied: \(error.localizedDescription)"
            }
        }
    }

    private func load() async {
        guard !store.isDemo else { return }
        activeLoads += 1
        defer { activeLoads -= 1 }
        let c = client
        async let u = try? c.updates()
        async let t = try? c.time()
        async let s = try? c.schedules()
        async let l = try? c.lighting()
        async let d = try? c.discord()
        async let m = try? c.matter()
        async let n = try? c.network()
        async let f = try? c.fleet()
        updates = await u ?? [:]
        time = await t ?? [:]
        schedules = await s ?? []
        lighting = await l ?? [:]
        discord = await d ?? [:]
        matter = await m ?? [:]
        network = await n ?? [:]
        fleet = await f ?? [:]
        if ntpServer.isEmpty { ntpServer = time["server"]?.stringValue ?? "pool.ntp.org" }
        if timezone.isEmpty { timezone = time["timezone"]?.stringValue ?? TimeZone.current.identifier }
        alertsEnabled = discord["enabled"]?.boolValue ?? false
        cooldown = discord["cooldown_seconds"]?.intValue ?? cooldown
        if minerName.isEmpty { minerName = (try? await c.minerName()) ?? "" }
    }
}

private struct MinerHarloCommandReview: View {
    let device: MinerDevice
    let action: MinerHarloToolsPage.ConfirmAction
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    private var pairedLayout: AnyLayout {
        textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 530, height: 385, startsCompactOnPhone: true, compactPhoneHeight: 460)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("harlo.review")
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolMasthead(title: action.title, deviceName: device.name, symbol: action.symbol,
                              identifier: "harlo.review.title")
            details
            actions
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(device.address, systemImage: "cpu")
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("harlo.review.address")
            if action.showsVersions {
                pairedLayout {
                    versionTile("Installed version", value: action.installedVersion, isUpdate: false)
                    versionTile("Update version", value: action.updateVersion, isUpdate: true)
                }
            }
            Text(action.detail)
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.warning)
                .accessibilityIdentifier("harlo.review.detail")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }

    private func versionTile(_ title: String, value: String?, isUpdate: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fleetFont(.caption, weight: .medium).foregroundStyle(FleetTheme.secondary)
            Text(value ?? "Not reported")
                .fleetFont(.headline, design: .monospaced)
                .foregroundStyle(isUpdate ? FleetTheme.accent : FleetTheme.ink)
                .accessibilityIdentifier(isUpdate ? "harlo.review.update" : "harlo.review.installed")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(isUpdate ? FleetTheme.accent.opacity(0.09) : FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
    }

    private var actions: some View {
        pairedLayout {
            Button("Cancel", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("harlo.review.cancel")
            Button(action.buttonTitle, role: .destructive) {
                onConfirm()
                dismiss()
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .accessibilityIdentifier("harlo.review.apply")
        }
    }
}

#if DEBUG
/// Already-loaded Harlo data so tests render the populated cards without contacting a miner.
struct HarloPreview {
    var updates: [String: JSONValue] = [:]
    var time: [String: JSONValue] = [:]
    var schedules: [[String: JSONValue]] = []
    var lighting: [String: JSONValue] = [:]
    var discord: [String: JSONValue] = [:]
    var matter: [String: JSONValue] = [:]
    var network: [String: JSONValue] = [:]
    var fleet: [String: JSONValue] = [:]
    var wifiNetworks: [String] = []
    var message: String?
    var failure: String?
    var minerName = ""
    var ntpServer = ""
    var timezone = ""
    var webhook = ""
    var plugCode = ""
    var plugAddress = ""
    var wifiSSID = ""
}
#endif

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

private func harloScheduleAction(_ schedule: [String: JSONValue]) -> String {
    let path = schedule["path"]?.stringValue ?? ""
    switch path {
    case "/api/asic/stop": return "Stop mining"
    case "/api/asic/start": return "Start mining"
    case "/api/reboot": return "Reboot"
    case "/api/tuning": return "Tuning"
    case "/api/display/mode":
        switch schedule["body"]?.objectValue?["mode"]?.stringValue {
        case "off": return "Display off"
        case "dashboard": return "Display on"
        default: return "Display mode"
        }
    case "": return "Scheduled action"
    default: return path.hasPrefix("/api/fans/") ? "Fan speed" : path
    }
}

private func harloScheduleTiming(_ schedule: [String: JSONValue]) -> String {
    let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    let days = (schedule["days"]?.arrayValue ?? []).compactMap(\.intValue)
        .compactMap { names[safe: $0] }.joined(separator: ", ")
    let slot = schedule["id"]?.intValue.map { "Slot \($0)" }
    let state = schedule["enabled"]?.boolValue == true ? nil : "Off"
    return [slot, schedule["time"]?.stringValue, days, state]
        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
}
