import Foundation
import HashFleetCore
import ReportCore
import SwiftUI
import WinUI

final class EstimateInputs {
    var rate: Double?
    var difficulty: Double?

    init(rate: Double? = nil, difficulty: Double? = nil) {
        self.rate = rate
        self.difficulty = difficulty
    }
}

extension MinerDashboard {
    private var inputs: EstimateInputs { saved == nil ? demoInputs : localInputs }
    private var estimateScope: String {
        saved == nil ? "Demo fleet · Illustrative inputs" : "My miners · Requires fresh readings from all miners (2 min)"
    }

    var estimate: FleetEstimate {
        FleetEstimate(insightRows(fresh: true).map { $0.1 })
    }

    private func estimateField(_ label: String, id: String, value: Double?, range: ClosedRange<Double>,
                               apply: @escaping (MinerDashboard, Double?) -> Void) {
        let box = field(label, id, initial: value.map { String($0) } ?? "")
        navigationControls.append(box)
        action("Apply for this session", id + ".apply", primary: true) { [weak box] owner in
            guard let box else { return }
            let text = box.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { return apply(owner, nil) }
            guard let input = Double(text.replacingOccurrences(of: ",", with: ".")), input.isFinite,
                  range.contains(input) else {
                box.header = label + " · Invalid value"
                return
            }
            apply(owner, input)
        }
    }

    func energy() {
        start("Energy & efficiency", estimateScope, route: .energy)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        let totals = estimate
        let readings = [("Power", totals.watts, "W"), ("Efficiency", totals.efficiency, "J/TH"),
                        ("Est. daily energy", totals.dailyEnergy, "kWh/day")]
        for (title, value, unit) in readings {
            add(Text(title + ": " + FleetFormat.measurement(value, unit: unit, decimals: 2))
                .fleetFont(.headline).monospacedDigit().padding(14).background(.surface, in: RoundedRectangle(cornerRadius: 14)))
        }
        estimateField("Price per kWh (USD, 0 to 100000)", id: "energy.price", value: inputs.rate, range: 0...100_000) { owner, rate in
            owner.inputs.rate = rate
            owner.energy()
        }
        if let rate = inputs.rate {
            for days in [1, 30, 365] {
                guard let cost = totals.cost(rate: rate, days: days) else { continue }
                let period = days == 1 ? "Daily cost" : "\(days) days"
                add(Text(period + ": " + FleetFormat.measurement(cost, unit: "USD", decimals: 2)).monospacedDigit())
            }
        }
        energyComparison()
        add(Text("Constant miner-reported DC power. Not a wall meter, utility bill or electrical safety assessment.")
            .fleetFont(.caption).foregroundStyle(.secondary))
    }

    private func energyComparison() {
        let rows = insightRows(fresh: true)
        add(Text("Efficiency by miner").fleetFont(.headline, weight: .semibold))
        insightCards(rows.map { $0.0 }, FleetInsights(rows.map { $0.1 })) { row in
            let item = row.estimate
            var fields = [("Power", FleetFormat.measurement(item.watts, unit: "W", decimals: 1)),
                          ("Efficiency", FleetFormat.measurement(item.efficiency, unit: "J/TH", decimals: 2)),
                          ("Daily estimate", FleetFormat.measurement(item.dailyEnergy, unit: "kWh", decimals: 3))]
            if let rate = inputs.rate {
                fields.append(("Daily cost", FleetFormat.measurement(item.cost(rate: rate, days: 1), unit: "USD", decimals: 2)))
            }
            return fields
        }
        guard let saved else {
            add(Text("One sample power snapshot. No recorded energy is inferred.").fleetFont(.caption))
            return
        }
        let histories = saved.roster.entries.map { saved.histories[$0.id] ?? SimulatorHistory() }
        let observed = ObservedEnergy(histories: histories, now: Date())
        add(Text("Today · Observed this session").fleetFont(.headline, weight: .semibold))
        add(Text("\(observed.covered) of \(observed.expected) completed miner-minutes · Missing minutes excluded"))
        if let energy = observed.kWh {
            add(Text("Recorded energy: " + FleetFormat.measurement(energy, unit: "kWh", decimals: 5)))
            if let rate = inputs.rate { add(Text("Recorded cost: " + FleetFormat.measurement(energy * rate, unit: "USD", decimals: 4))) }
        } else {
            add(Text("No completed minutes with power readings yet."))
        }
    }

    func odds(days: Int = 30) {
        start("Solo odds", estimateScope + " · \(days) days", route: .odds)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        let totals = estimate
        add(Text("Hashrate: " + FleetReportSnapshot.formattedHashrate(totals.hashrate)).fleetFont(.headline))
        estimateField("Network difficulty (1 to 1e30)", id: "odds.difficulty", value: inputs.difficulty, range: 1...1e30) { owner, value in
            owner.inputs.difficulty = value
            owner.odds(days: days)
        }
        if let difficulty = inputs.difficulty, let probability = totals.probability(difficulty: difficulty, days: days) {
            add(Text(FleetFormat.number(probability * 100, decimals: 8) + "% chance of at least one block")
                .fleetFont(.headline).monospacedDigit().padding(14).background(.surface, in: RoundedRectangle(cornerRadius: 14)))
        } else {
            add(Text("Enter difficulty and refresh the fleet to calculate solo odds."))
        }
        if let difficulty = inputs.difficulty {
            let rows = insightRows(fresh: true)
            add(Text("Odds by miner").fleetFont(.headline, weight: .semibold))
            insightCards(rows.map { $0.0 }, FleetInsights(rows.map { $0.1 })) { row in
                let chance = row.estimate.probability(difficulty: difficulty, days: days)
                return [("Hashrate", FleetReportSnapshot.formattedHashrate(row.estimate.hashrate)),
                        ("At least one block", chance.map { FleetFormat.number($0 * 100, decimals: 8) + "%" } ?? "Not reported")]
            }
        }
        add(Text("Constant difficulty and hashrate. No live chain data, pool rewards or payout prediction.")
            .fleetFont(.caption).foregroundStyle(.secondary))
        for span in [1, 30, 365] {
            action(span == 1 ? "1 day" : "\(span) days", "odds.\(span)", primary: span == days) { $0.odds(days: span) }
        }
    }
}
