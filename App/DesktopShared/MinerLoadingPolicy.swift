import HashFleetCore

/// Shared first-load policy. Existing and cached data always win over placeholders.
enum MinerLoadingPolicy {
    static func shouldShowSkeleton(info: MinerInfo?, error: String?, isDemo: Bool) -> Bool {
        !isDemo && info == nil && error == nil
    }
}
