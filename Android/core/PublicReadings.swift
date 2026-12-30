import Foundation

/// Adapter in the core module to access its internal parsers. It performs no network I/O.
public enum PublicReadings {
    public static func response(_ op: Int32, data: Data) throws -> Data? {
        var lines = [String]()
        func add<T>(_ label: String, _ value: T?) {
            if let value { lines.append("\(label): \(value)") }
        }
        func rate(_ label: String, _ value: Double?) {
            if let value { add(label, FleetFormat.hashrateWithUnit(value / 1e9)) }
        }
        switch op {
        case 13:
            guard let text = String(data: data, encoding: .utf8),
                  let address = MiningInsightsAddress.validated(text) else { return nil }
            return Data(address.utf8)
        case 14:
            let value = try MiningInsightsParser.pool(data).0
            rate("5 minutes", value.hashrate5MinutesHPS)
            rate("1 hour", value.hashrate1HourHPS)
            rate("24 hours", value.hashrate1DayHPS)
            add("Users", value.users)
            add("Workers", value.workers)
            add("Best share", value.bestShare)
        case 15:
            let value = try MiningInsightsParser.user(data).0
            rate("5 minutes", value.hashrate5MinutesHPS)
            rate("1 hour", value.hashrate1HourHPS)
            rate("24 hours", value.hashrate1DayHPS)
            add("Workers", value.workers)
            add("Shares", value.shares)
            add("Best share", value.bestShare)
            add("Last share", value.lastShareAt)
        case 16:
            let value = try SoloFuryClient.parsePoolStats(data).0
            rate("Hashrate", value.totalHashRateHPS)
            rate("1 hour", value.totalHashRate1hrHPS)
            add("Miners", value.totalMiners)
            add("Workers", value.totalWorkers)
            add("Round shares", value.roundShares)
        case 17:
            let value = try SoloFuryClient.parseAccountStats(data).0
            rate("Hashrate", value.hashRateHPS)
            rate("1 hour", value.hashRate1hrHPS)
            add("Workers", value.workersCount)
            add("Shares", value.shares)
            add("Best share", value.bestShare)
            add("Last share", value.lastShare)
        case 18:
            let fees = try MiningInsightsParser.fees(data).0
            add("Fastest (sat/vB)", fees.fastestFee)
            add("30 min (sat/vB)", fees.halfHourFee)
            add("1 hour (sat/vB)", fees.hourFee)
            add("Economy (sat/vB)", fees.economyFee)
        case 19:
            let backlog = try MiningInsightsParser.backlog(data).0
            add("Transactions", backlog.transactionCount)
            add("Virtual bytes", backlog.virtualSizeBytes)
            add("Fees (sat)", backlog.totalFeeSatoshis)
        case 20: add("Tip height", try MiningInsightsParser.height(data).0)
        case 21: add("USD per BTC", try MiningInsightsParser.price(data).0.usd)
        case 22...24:
            return try networkDifficulty(op, data: data)
        default: return nil
        }
        guard !lines.isEmpty else { return nil }
        return Data(lines.joined(separator: "\n").utf8)
    }

    private static func networkDifficulty(_ op: Int32, data: Data) throws -> Data? {
        let difficulty: Double?
        switch op {
        case 22: difficulty = try MiningInsightsParser.mining(data).0.difficulty
        case 23: difficulty = try MiningInsightsBitcoinCashParser.statistics(data).0.difficulty
        default: difficulty = try MiningInsightsDigiByteParser.statistics(data).0.difficulty
        }
        guard let difficulty, difficulty.isFinite, difficulty > 0 else { return nil }
        return Data(String(difficulty).utf8)
    }
}
