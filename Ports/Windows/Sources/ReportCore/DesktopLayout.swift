import Foundation

/// Widths are device-independent units from XAML, never physical pixels.
public enum DesktopLayout {
    public static func sidebar(width: Double) -> Double? {
        let minimum = Double(FleetLayout.sidebarMinimumWidth)
        guard width.isFinite, width >= minimum + 340 else { return nil }
        return min(Double(FleetLayout.sidebarIdealWidth), max(minimum, width - 440))
    }

    public static func columns(width: Double, detail: Bool = false, preferred: Int = 0, largeText: Bool = false) -> Int {
        guard !largeText else { return 1 }
        if detail { return FleetLayout.macDetailColumns(for: CGFloat(width), preferred: preferred) }
        return FleetLayout.macDashboardCardColumns(for: CGFloat(width), preferred: preferred)
    }
}
