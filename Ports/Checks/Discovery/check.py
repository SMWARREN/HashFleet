"""Offline gate: compile the exact Apple planner declaration, without the probe client."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[3]
core = (root / 'Sources/HashFleetCore/FleetNetworkDiscovery.swift').read_text()
start = core.index('public struct FleetDiscoveryScanPlan:')
end = core.index('\n}', start) + 2
with tempfile.TemporaryDirectory() as folder:
    test = Path(folder) / 'main.swift'
    test.write_text('import Foundation\n' + core[start:end] + '\n' + Path(__file__).with_name('fixtures.swift').read_text())
    subprocess.run(['swift', test], check=True)

# Source contract, not UI automation. Manual entry is a sibling after the scan/access branch.
views = root / 'App/Features/Dashboard'
layout = (views / 'AddMinerView+Layout.swift').read_text()
manual = (views / 'AddMinerView+ManualInput.swift').read_text()
service = (views / 'MinerDiscovery.swift').read_text()
if not all((
    'guard let plan = planProvider() else {\n            state = .unavailable(' in service,
    'case .unavailable(let message):' in (views / 'AddMinerView+Discovery.swift').read_text(),
    '\n                        }\n                        manualInputSection(' in layout,
    'discovery.state' not in layout.split('manualInputSection(')[0],
    'discovery.state' not in manual,
    'addMiner.manualCard' in manual,
    '.disabled(!localNetwork.isGranted || !hasAddress || isValidating)' in manual
)):
    raise SystemExit('Check manual Add Miner fallback and local-network permission gating')
print('Manual Add Miner fallback source contract passed')
