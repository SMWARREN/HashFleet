import HashFleetCore

/// The pool actually in use, rather than the legacy `stratumURL` field.
///
/// Audited ESP-Miner master system_api_json.c, 2026-09-06: `stratumURL` is emitted for backwards
/// compatibility from the *primary* pool slot even while `isUsingFallbackStratum` is 1, so showing
/// it unconditionally can name a pool the miner is not connected to. When the fallback flag is set
/// this reads the fallback fields instead and labels the row accordingly. If the fallback flag is set
/// but fallbackStratumURL is absent, it never falls back to stratumURL (which is primary). Firmware that
/// reports neither flag nor URL simply shows "Not reported"; nothing is guessed.
struct MinerActivePool: Equatable, Sendable {
    let title: String
    let value: String
    let isUsingFallback: Bool

    init(info: MinerInfo) {
        let fallbackFlag = info.raw["isUsingFallbackStratum"]?.boolValue
        let usingFallback = fallbackFlag == true
        let reportsFlag = fallbackFlag != nil
        isUsingFallback = usingFallback

        // Rotation firmware reports the actual connection separately from configured primary/fallback.
        // Do not use legacy URLs when the explicit active slot is invalid or missing from the table.
        if info.raw["activePoolIndex"] != nil {
            let selected = ConfiguredMiningPool.resolve(info: info).first(where: { $0.isActive == true })
            if let selected, let slot = ConfiguredMiningPool.reportedActiveSlotID(info: info) {
                title = "Pool · active slot \(slot)"
                value = selected.host
            } else {
                title = "Pool · active not reported"
                value = MinerCapabilityPresentation.notReported
            }
            return
        }

        let poolsArray = info.raw["pools"]?.arrayValue?.compactMap(\.objectValue)
        let primarySlotId = info.raw["primaryPoolIndex"]?.intValue
        let secondarySlotId = info.raw["secondaryPoolIndex"]?.intValue

        func slotUrl(for slotId: Int?) -> String? {
            guard let slotId, let pools = poolsArray else { return nil }
            guard let match = pools.first(where: { $0["id"]?.intValue == slotId }) else { return nil }
            return MinerCapabilityPresentation.text(match["url"])
                ?? MinerCapabilityPresentation.text(match["stratumURL"])
        }

        if usingFallback {
            title = "Pool · fallback in use"
            // Missing fallback URL must never fall back to primary stratumURL.
            let fallbackUrl = slotUrl(for: secondarySlotId)
                ?? MinerCapabilityPresentation.text(info.raw["fallbackStratumURL"])
            value = fallbackUrl ?? MinerCapabilityPresentation.notReported
        } else if reportsFlag {
            // Fallback flag is explicitly false: primary pool is in use.
            title = "Pool · primary"
            let primaryUrl = slotUrl(for: primarySlotId)
                ?? MinerCapabilityPresentation.text(info.raw["stratumURL"])
                ?? MinerCapabilityPresentation.text(info.raw["poolURL"])
            value = primaryUrl ?? MinerCapabilityPresentation.notReported
        } else {
            // Flag is absent: we cannot claim primary is connected.
            title = "Pool · configured primary"
            let primaryUrl = slotUrl(for: primarySlotId)
                ?? MinerCapabilityPresentation.text(info.raw["stratumURL"])
                ?? MinerCapabilityPresentation.text(info.raw["poolURL"])
            value = primaryUrl ?? MinerCapabilityPresentation.notReported
        }
    }
}
