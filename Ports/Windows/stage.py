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
    if source.parent not in (root / 'Sources/HashFleetCore', root / 'App/Features/Reports'):
        raise SystemExit('Not a portable source: ' + path)
    data = source.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise SystemExit('Unreviewed source change: ' + path)
    target = 'ReportDesktop' if source.parent.name == 'Reports' else 'ReportCore'
    inputs[Path('Sources', target, source.name)] = data

# Never reuse a directory with potentially stale sources or alter a checked-in file.
output.mkdir(parents=True, exist_ok=False)
shutil.copyfile(port / 'Package.swift', output / 'Package.swift')
for tree in ('Sources', 'Tests'):
    shutil.copytree(port / tree, output / tree)
for destination, data in inputs.items():
    with (output / destination).open('xb') as staged:
        staged.write(data)
print('Verified and staged', len(inputs), 'unchanged inputs in', output)
