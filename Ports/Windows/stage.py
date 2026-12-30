"""Stage pinned, unmodified main inputs alongside port-owned SwiftPM targets."""
import hashlib
from pathlib import Path
import shutil
import sys


port = Path(__file__).resolve().parent
root = port.parents[1]
output = Path(sys.argv[1]).resolve()
inputs = {}
for row in (port / 'inputs.sha256').read_text().splitlines():
    expected, path = row.split('  ')
    source = (root / path).resolve()
    if source != root / 'App/Design/MiningDifficultyFormat.swift' and source.parent not in (
            root / 'Sources/HashFleetCore', root / 'App/Features/Reports', root / 'App/Features/Miner'):
        raise SystemExit('Not a portable source: ' + path)
    data = source.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise SystemExit('Unreviewed source change: ' + path)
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
    if source.parent.name == 'HashFleetCore':
        target = 'HashFleetCore'
    elif source.name.startswith('MinerDiagnosticsModel'):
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
