#!/usr/bin/env python3
"""Convert a self-contained GLB 2.0 into a text glTF with an embedded buffer.

No network access, external buffer lookup, or lossy mesh conversion. The text-only
publishing channel can version this engineering sample; this is not Git LFS.
"""
from __future__ import annotations
import argparse
import base64
import json
import struct
from pathlib import Path


def convert(payload: bytes) -> dict:
    if len(payload) < 20:
        raise ValueError('truncated GLB header')
    magic, version, length = struct.unpack_from('<4sII', payload)
    if magic != b'glTF' or version != 2 or length != len(payload):
        raise ValueError('invalid GLB magic, version or total length')
    chunks = []
    offset = 12
    while offset < length:
        if offset + 8 > length:
            raise ValueError('truncated chunk header')
        size, kind = struct.unpack_from('<I4s', payload, offset)
        offset += 8
        if size % 4 or offset + size > length:
            raise ValueError('invalid chunk length/alignment')
        chunks.append((kind, payload[offset:offset+size]))
        offset += size
    if len(chunks) != 2 or chunks[0][0] != b'JSON' or chunks[1][0] != b'BIN\0':
        raise ValueError('expected one JSON chunk followed by one BIN chunk')
    doc = json.loads(chunks[0][1].decode('utf-8'))
    if not isinstance(doc, dict) or doc.get('asset', {}).get('version') != '2.0':
        raise ValueError('invalid glTF version/root')
    buffers = doc.get('buffers', [])
    if len(buffers) != 1 or not isinstance(buffers[0], dict) or 'uri' in buffers[0]:
        raise ValueError('GLB must have one internal buffer')
    needed = buffers[0].get('byteLength')
    binary = chunks[1][1]
    if type(needed) is not int or needed <= 0 or needed > len(binary) or len(binary) - needed > 3:
        raise ValueError('invalid BIN byteLength/padding')
    for image in doc.get('images', []):
        if 'uri' in image:
            raise ValueError('external images must be embedded before publishing')
    buffers[0]['uri'] = 'data:application/octet-stream;base64,' + base64.b64encode(binary[:needed]).decode('ascii')
    return doc


def write(input_path: Path, output_path: Path) -> dict:
    doc = convert(input_path.read_bytes())
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(doc, ensure_ascii=True, sort_keys=True, separators=(',', ':')) + '\n', encoding='utf-8')
    return doc


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('input', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    result = write(args.input, args.output)
    print(f'embedded glTF: {len(result.get("meshes", []))} meshes / {len(result.get("nodes", []))} nodes')
