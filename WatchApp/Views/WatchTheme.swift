import SwiftUI

extension Color {
    /// Hash Fleet gold. Used as the accent on a black Watch background.
    static let hashGold = Color(red: 0.96, green: 0.77, blue: 0.27)
    static let hashPanel = Color(red: 0.09, green: 0.12, blue: 0.13)
    static let hashPositive = Color(red: 0.48, green: 0.83, blue: 0.64)
    /// Warm amber for stale or cautionary states. Always paired with text and a symbol.
    static let hashCaution = Color(red: 1.0, green: 0.62, blue: 0.25)
}

/// A subdued amber wash keeps the headline reading distinct from the miner rows.
struct WatchFleetCardBackground: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        shape
            .fill(Color.hashPanel)
            .overlay {
                shape.fill(
                    RadialGradient(colors: [.hashGold.opacity(0.18), .clear],
                                   center: .topTrailing, startRadius: 0, endRadius: 150)
                )
            }
            .overlay { shape.strokeBorder(Color.hashGold.opacity(0.28)) }
            .accessibilityHidden(true)
    }
}
