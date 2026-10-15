#!/usr/bin/env python3
"""Losslessly export/import the four embedded RGBA PNGs; Python standard library only."""
import argparse, base64, json, re, struct
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'assets/vfx/blood/blood_textures.gd'
NAMES = ['spatter_0.png', 'spatter_1.png', 'pool_0.png', 'pool_1.png']
p = argparse.ArgumentParser(description=__doc__)
p.add_argument('mode', choices=['export', 'import'])
p.add_argument('directory', type=Path)
a = p.parse_args()
text = SOURCE.read_text(encoding='utf-8')
match = re.search(r'const PNG_BASE64 := (\[.*?\])\n', text)
if match is None:
    raise SystemExit('Cannot locate PNG_BASE64')
if a.mode == 'export':
    a.directory.mkdir(parents=True, exist_ok=True)
    for name, data in zip(NAMES, json.loads(match[1]), strict=True):
        (a.directory / name).write_bytes(base64.b64decode(data, validate=True))
else:
    values = []
    for name in NAMES:
        data = (a.directory / name).read_bytes()
        if data[:8] != b'\x89PNG\r\n\x1a\n' or struct.unpack('>IIBB', data[16:26]) != (256, 256, 8, 6):
            raise SystemExit(f'{name}: require 256x256 8-bit RGBA PNG')
        values.append(base64.b64encode(data).decode('ascii'))
    updated = text[:match.start(1)] + json.dumps(values) + text[match.end(1):]
    SOURCE.write_text(updated, encoding='utf-8')
print(a.mode + ': ' + ', '.join(NAMES))
