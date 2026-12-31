"""Stage pinned, unmodified main inputs alongside port-owned SwiftPM targets."""
import hashlib
from pathlib import Path
import shutil
import sys


port = Path(__file__).resolve().parent
root = port.parents[1]
output = Path(sys.argv[1]).resolve()
# Only complete model declarations are needed from files containing Apple UI,
# transport or storage. Hash the whole source first, then retain original bytes.
models = {
    'FleetHashrateShareCard.swift': (b'enum FleetHashrateShare {',),
    'FleetSidebarControls.swift': (b'enum FleetSidebarDestination:',),
    'FleetSidebarIconTile.swift': (b'enum FleetSidebarTileTint:', b'struct FleetSidebarIconStyle:',
                                   b'extension FleetSidebarDestination {'),
    'MinerAPIClient.swift': (b'public enum MinerAPIError:',),
    'FleetScheduledCheck.swift': (b'public struct FleetScheduledCheckTarget:',),
    'MinerTuningDraft.swift': (b'struct MinerTuningDraft:', b'enum MinerTuningError:'),
    'MinerTuningPoolDraft.swift': (b'struct MinerTuningPoolDraft:',),
    'MinerSnapshot.swift': (b'struct HashratePoint:', b'struct MinerSnapshot:'),
    'SoloPoolPreset.swift': (b'enum SoloPoolPreset:', b'struct SoloPoolPresetFields:'),
    'MinerUptimeHeatmap.swift': (b'enum MinerUptimeHeatmapModel {',),
    'FleetChartSelection.swift': (b'struct MinerHistorySeries:',),
    'FleetHistorySource.swift': (b'enum FleetRecentRange:',),
    'FleetStore+Totals.swift': (b'struct FleetMetricTotal:', b'struct FleetEfficiencyTotal:', b'struct FleetTotals:'),
}


def declarations(data, markers, shared):
    result = b'import Foundation\n' if shared else b'import Foundation\nimport HashFleetCore\n'
    for marker in markers:
        if data.count(b'\n' + marker) != 1:
            raise SystemExit('Unexpected declaration: ' + marker.decode())
        start = data.index(b'\n' + marker)
        end = data.index(b'\n}\n', start) + 3
        result += data[start:end]
    return result


cluster_art = root / 'App/Resources/Assets.xcassets/FleetClusterArt.imageset/FleetClusterArt.png'
inputs = {}
for row in (port / 'inputs.sha256').read_text().splitlines():
    expected, path = row.split('  ')
    source = (root / path).resolve()
    if source not in (cluster_art, root / 'App/Design/MiningDifficultyFormat.swift', root / 'App/Design/FleetAdaptiveLayout.swift',
                      root / 'App/Features/Tour/FleetGuidedDemoSteps.swift', root / 'App/Design/FleetSidebarIconTile.swift') and source.parent not in (
            root / 'Sources/HashFleetCore', root / 'App/Features/Reports', root / 'App/Features/Miner',
            root / 'App/Store', root / 'App/Features/Dashboard'):
        raise SystemExit('Not a portable source: ' + path)
    data = source.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise SystemExit('Unreviewed source change: ' + path)
    if source == cluster_art:
        inputs[Path('Sources/ReportDesktop/FleetClusterArt.png')] = data
        continue
    if source.name == 'FleetAdaptiveLayout.swift':
        # Keep complete Mac layout declarations, not the Apple UI/platform probes.
        # Pin the containing source above and retain each declaration verbatim.
        icon = data.index(b'    static var sidebarIconWidth:')
        members = [data[icon:data.index(b'\n', icon) + 1]]
        for marker in (b'static var sidebarMinimumWidth', b'static var sidebarIdealWidth',
                       b'static var sidebarMaximumWidth', b'static let macTwoColumnThreshold',
                       b'static let macThreeColumnThreshold', b'static let macDetailTwoColumnThreshold',
                       b'static let macDetailThreeColumnThreshold', b'static func macDashboardCardColumns(',
                       b'static func macDetailColumns(', b'private static func responsiveColumns('):
            start = data.index(b'\n    ' + marker) + 1
            end = data.index(b'\n', start) + 1 if marker.startswith(b'static let') else data.index(b'\n    }\n', start) + 7
            members.append(data[start:end])
        inputs[Path('Sources/ReportCore/FleetAdaptiveLayout.swift')] = (
            b'import Foundation\n\nenum FleetLayout {\n' + b''.join(members) + b'}\n')
        continue
    if source.name == 'MinerDiagnosticsView.swift':
        # The outer screen needs SwiftUI navigation. Compile its two complete private
        # property declarations verbatim in the same file as their Windows accessors.
        start = data.index(b'    private var poolAndConnectionSection: some View {')
        end = data.index(b'    // MARK: - Common Row Builders', start)
        members = data[start:end]
        if members.count(b'    private var ') != 2 or b'private var systemAndFirmwareSection:' not in members:
            raise SystemExit('Unexpected diagnostic section boundaries')
        wrapper = b'''import SwiftUI
import ReportCore

extension MinerDiagnosticsView {
    var poolReadings: some View { poolAndConnectionSection }
    var systemReadings: some View { systemAndFirmwareSection }

'''
        inputs[Path('Sources/ReportDesktop/PinnedSections.swift')] = wrapper + members + b'}\n'
        continue
    if source.name in models:
        data = declarations(data, models[source.name], source.parent.name == 'HashFleetCore')
    if source.parent.name == 'HashFleetCore':
        target = 'HashFleetCore'
    elif (source.name.startswith('MinerDiagnosticsModel') or source.name in models or
          source.parent.name in ('Dashboard', 'Store') or source.name == 'MinerShareSummary.swift'):
        target = 'ReportCore'
    else:
        target = 'ReportDesktop'
    inputs[Path('Sources', target, source.name)] = data

# Never reuse a directory with potentially stale sources or alter a checked-in file.
output.mkdir(parents=True, exist_ok=False)
shutil.copyfile(port / 'Package.swift', output / 'Package.swift')
for tree in ('Sources', 'Tests'):
    shutil.copytree(port / tree, output / tree)
(output / 'Sources/HashFleetCore').mkdir()
for destination, data in inputs.items():
    with (output / destination).open('xb') as staged:
        staged.write(data)
print('Verified and staged', len(inputs), 'unchanged inputs in', output)
