import Foundation
import ReportCore

// This checkpoint deliberately has no address arguments, sockets or device controls.
switch Array(CommandLine.arguments.dropFirst()) {
case ["--demo"]:
    print(ReportFixture.summary(ReportFixture.sample))
case ["--fleet"]:
    let fleet = PreviewFleet()
    print("Offline demo · \(fleet.miners.count) miners")
    for miner in fleet.miners {
        print("\(miner.name): \(ReportFixture.summary(miner.info))")
    }
    if let history = fleet.history(for: nil, window: "24h") { print(history.activity) }
case ["--stdin"]:
    let data = FileHandle.standardInput.readDataToEndOfFile()
    print(ReportFixture.summary(try JSONDecoder().decode(MinerInfo.self, from: data)))
default:
    print("Usage: hashfleet-report --demo | --fleet | --stdin (one offline miner JSON object)")
    exit(2)
}
