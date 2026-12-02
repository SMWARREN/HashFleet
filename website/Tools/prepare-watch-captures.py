#!/usr/bin/env python3
"""Copy or verify original native PNGs. No generated/repainted app imagery."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import struct

ROOT = Path(__file__).resolve().parents[1]
CAPTURE_IDS = ('watch-fleet', 'watch-miner', 'watch-status', 'watch-discovery', 'watch-add')
REFRESHED_AT = '2026-12-01'
VERSION = REFRESHED_AT.replace('-', '')
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--source', required=True, type=Path)
parser.add_argument('--verify', action='store_true')
args = parser.parse_args()
rows = []
for capture_id in CAPTURE_IDS:
    source = args.source / f'{capture_id}.png'
    data = source.read_bytes()
    assert data[:8] == b'\x89PNG\r\n\x1a\n'
    width, height = struct.unpack('>II', data[16:24])
    assert (width, height) == (416, 496)
    target = ROOT / 'public/images/watch' / f'{capture_id}-{VERSION}.png'
    if not args.verify:
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists():
            assert target.read_bytes() == data, 'Refuse to replace different existing image'
        else:
            shutil.copyfile(source, target)
    assert target.read_bytes() == data, capture_id
    rows.append({'id': capture_id, 'src': '/' + str(target.relative_to(ROOT / 'public')), 'width': width, 'height': height, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest(), 'sourceSha256': hashlib.sha256(data).hexdigest()})
manifest = {
    'refreshedAt': REFRESHED_AT,
    'provenance': 'Unmodified PNG screenshots from the native Apple Watch demo and independent-setup fixtures. Fictional readings.',
    'captures': rows,
}
destination = ROOT / 'src/lib/watch-captures.json'
if args.verify:
    assert json.loads(destination.read_text()) == manifest
else:
    destination.write_text(json.dumps(manifest, indent=2) + '\n')
print(json.dumps({'native_captures': len(rows), 'all_source_and_public_png_bytes_identical': True, 'total_bytes': sum(row['bytes'] for row in rows)}))
