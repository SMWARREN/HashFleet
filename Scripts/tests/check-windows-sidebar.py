#!/usr/bin/env python3
"""Check the fixed Support label across a Windows Full View demo capture run.

Use Pillow with 1280x912 client PNGs (100% text, default sidebar width).
Start with a visually confirmed Overview. Exclude modal scrims, hover over the
label, and Support itself. Run first paints separately from recovered frames.
"""

import argparse
from pathlib import Path

from PIL import Image, ImageChops


def glyphs(path: Path, theme: str) -> Image.Image:
    with Image.open(path) as image:
        if image.format != 'PNG' or image.size != (1280, 912):
            raise ValueError(f'{path}: expected a 1280x912 client PNG')
        # UIA sidebar.destination.support, excluding the tile and selection edge.
        label = image.crop((59, 828, 199, 865)).convert('L')
    return label.point(lambda p: 255 if (p > 140) == (theme == 'dark') else 0)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('theme', choices=('dark', 'light'))
    parser.add_argument('overview', type=Path)
    parser.add_argument('frames', type=Path, nargs='+')
    args = parser.parse_args()
    failures = 0
    try:
        reference = glyphs(args.overview, args.theme)
        ink = reference.histogram()[255]
        # The lab reference has about 300 foreground pixels in either theme.
        if not 150 <= ink <= 600:
            parser.error('check Overview, theme, scale and sidebar visibility')
        for path in args.frames:
            mask = glyphs(path, args.theme)
            # A different caption can have the same number of lit pixels.
            changed = ImageChops.difference(reference, mask).histogram()[255]
            if changed > ink * 0.10:
                failures += 1
                reason = 'missing' if not mask.getbbox() else 'mismatched'
                print(f'{path}: {reason} Support text ({changed} changed pixels)')
    except (ValueError, OSError) as error:
        parser.error(str(error))
    print(f'{args.theme}: {failures} of {len(args.frames)} sidebar checks failed')
    return int(failures != 0)


if __name__ == '__main__':
    raise SystemExit(main())
