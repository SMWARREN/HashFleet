/// The existing sidebar pulse arms on its first observed change. Idle telemetry never retriggers it.
struct FleetStatusTransition {
    static let duration = 0.6
    static let scale = 2.4
    static let peakOpacity = 0.7

    private var isArmed = false

    mutating func recordChange(from previousOnline: Bool, to isOnline: Bool, animationsEnabled: Bool) -> Bool {
        guard previousOnline != isOnline else { return false }
        defer { isArmed = true }
        return isArmed && animationsEnabled
    }
}
