import Foundation
import ReportCore

// This checkpoint deliberately has no address arguments, sockets or device controls.
switch Array(CommandLine.arguments.dropFirst()) {
case ["--demo"]:
    print(ReportFixture.summary(ReportFixture.sample))
case ["--stdin"]:
    let data = FileHandle.standardInput.readDataToEndOfFile()
    print(ReportFixture.summary(try JSONDecoder().decode(MinerInfo.self, from: data)))
default:
    print("Usage: hashfleet-report --demo | --stdin (one offline miner JSON object)")
    exit(2)
}
