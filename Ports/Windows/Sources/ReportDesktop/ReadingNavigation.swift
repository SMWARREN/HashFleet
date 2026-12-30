import SwiftUI
import UWP
import WinUI

extension MinerDiagnosticsView {
    // WinUI hosts three sections from the original extension and two pinned declarations.
    func readings(controls retained: inout [FrameworkElement]) -> Grid {
        let sidebar = StackPanel()
        sidebar.spacing = 8
        sidebar.children.append(Text("Readings").fleetFont(.subheadline, weight: .semibold)
            .accessibilityAddTraits(.isHeader).native)
        let detail = card()
        let entries = [
            ("electrical", "Electrical & clocks", clocksAndElectricalSection.native),
            ("thermal", "Thermal & cooling", thermalAndCoolingSection.native),
            ("performance", "Hashrate & performance", hashrateAndPerformanceSection.native),
            ("pool", "Pool & connection", poolReadings.native),
            ("system", "System & firmware", systemReadings.native)
        ]
        let buttons = entries.map { entry in
            let button = WinUI.Button()
            button.minHeight = 44
            button.horizontalAlignment = .stretch
            button.horizontalContentAlignment = .left
            button.cornerRadius = .init(topLeft: 9, topRight: 9, bottomRight: 9, bottomLeft: 9)
            AutomationProperties.setAutomationId(button, "diagnostics.category." + entry.0)
            sidebar.children.append(button)
            return button
        }
        // Keep Swift projections alive for this page, not in the button handler itself.
        retained.append(contentsOf: buttons)
        // Event handlers must not retain the buttons that own them.
        let controls = buttons.map { button in { [weak button] in button } }
        func select(_ index: Int) {
            detail.child = entries[index].2
            for (offset, control) in controls.enumerated() {
                guard let button = control() else { continue }
                let selected = offset == index
                let title = entries[offset].1
                AutomationProperties.setName(button, selected ? title + ", selected" : title)
                let label = Text(title).fleetFont(.subheadline, weight: .semibold)
                button.content = selected ? label.foregroundStyle(.warning).native : label.native
                button.background = SolidColorBrush(selected ? UWP.Color(a: 255, r: 245, g: 232, b: 211)
                    : UWP.Color(a: 0, r: 0, g: 0, b: 0))
            }
        }
        select(0)
        let panel = card()
        panel.child = sidebar
        let column = StackPanel()
        column.spacing = 14
        column.children.append(panel)
        for note in model.attentionNotes {
            column.children.append(Text(note).fleetFont(.caption).foregroundStyle(.secondary)
                .padding(12).background(.surface, in: RoundedRectangle(cornerRadius: 14)).native)
        }
        let container = readingLayout(column, detail, sidebar: true)
        for (index, button) in buttons.enumerated() {
            _ = button.click.addHandler { _, _ in select(index) }
        }
        return container
    }

    private func card() -> Border {
        let panel = Border()
        panel.padding = .init(left: 14, top: 14, right: 14, bottom: 14)
        panel.background = SolidColorBrush(UWP.Color(a: 255, r: 246, g: 246, b: 248))
        panel.cornerRadius = .init(topLeft: 15, topRight: 15, bottomRight: 15, bottomLeft: 15)
        return panel
    }
}
