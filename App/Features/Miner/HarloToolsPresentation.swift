import SwiftUI
import HashFleetCore

struct HarloToolsMasthead: View {
    let deviceName: String
    let isDemo: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Harlo OS tools")
                    .fleetFont(.title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("harlo.title")
                Text(deviceName)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                if isDemo {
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
}

struct HarloToolsFeedback: View {
    let busy: Bool
    let isLoading: Bool
    let message: String?
    let failure: String?

    @ViewBuilder var body: some View {
        if busy || isLoading {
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
}

struct HarloToolGroup<Tool: Hashable, Panel: View>: View {
    let title: String
    let tools: [Tool]
    let isWide: Bool
    let expanded: Tool?
    @ViewBuilder let panel: (Tool) -> Panel

    init(_ title: String, tools: [Tool], isWide: Bool, expanded: Tool?, @ViewBuilder panel: @escaping (Tool) -> Panel) {
        self.title = title
        self.tools = tools
        self.isWide = isWide
        self.expanded = expanded
        self.panel = panel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
            if isWide, let expanded, let index = tools.firstIndex(of: expanded) {
                toolGrid(Array(tools.prefix(upTo: index)))
                panel(expanded)
                toolGrid(Array(tools.dropFirst(index + 1)))
            } else {
                toolGrid(tools)
            }
        }
    }

    @ViewBuilder private func toolGrid(_ tools: [Tool]) -> some View {
        if !tools.isEmpty {
            FleetMinerDetailGrid(maximumColumns: isWide ? 2 : 1, minimumColumnWidth: 280, spacing: 10) {
                ForEach(tools, id: \.self) { tool in panel(tool) }
            }
        }
    }
}

struct HarloToolCard<Content: View>: View {
    let title: String
    let subtitle: String
    let symbol: String
    let identifier: String
    let expanded: Bool
    let fillsHeight: Bool
    let disabled: Bool
    let toggle: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        MinerControlsCard(fillsHeight: fillsHeight) {
            Button {
                toggle()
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
            .accessibilityIdentifier("harlo.section.\(identifier)")
            if expanded {
                Divider().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10, content: content)
                    .disabled(disabled)
            }
        }
    }
}

struct HarloToolActions<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8, content: content)
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8, content: content)
        }
    }
}

struct HarloToolReading: View {
    let label: String
    let value: String?
    @Environment(\.dynamicTypeSize) private var textSize

    init(_ label: String, _ value: String?) {
        self.label = label
        self.value = value
    }

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return layout {
            Text(label).fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(value ?? "Not reported").fleetFont(.caption, design: .monospaced).foregroundStyle(FleetTheme.ink)
        }
    }
}

struct HarloFactoryReset: View {
    let reset: () async throws -> Void
    let onConfirm: (MinerHarloToolsPage.ConfirmAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().accessibilityHidden(true)
            Text("Factory reset erases the miner’s saved settings.")
                .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            Button("Factory reset", role: .destructive) {
                onConfirm(MinerHarloToolsPage.ConfirmAction(
                    title: "Factory reset this miner?",
                    buttonTitle: "Factory reset",
                    symbol: "exclamationmark.triangle",
                    detail: "Erases all saved settings, including Wi-Fi, pools, tuning and fans. The miner restarts with ASIC power off. Set it up again on its HARLO-SETUP Wi-Fi."
                ) { try await reset() })
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
            .accessibilityIdentifier("harlo.factoryReset")
        }
    }
}

enum HarloScheduleSelection {
    static func action(kind: Int, frequency: Int, voltage: Int, fan: Int) -> HarloOSClient.ScheduleAction {
        switch kind {
        case 0: .stop
        case 1: .start
        case 2: .reboot
        case 3: .tuning(frequencyMHz: frequency, coreMV: voltage)
        case 4: .fanPercent(channel: 1, percent: fan)
        case 5: .display(on: true)
        default: .display(on: false)
        }
    }
}
