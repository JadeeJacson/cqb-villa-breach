#!/usr/bin/env python3
"""Restore exact original captures from text-only GitHub MCP transport files."""
import base64
import hashlib
import json
from pathlib import Path
root = Path(__file__).resolve().parent
index = json.loads((root / 'index.json').read_text(encoding="utf-8"))
for item in index['images']:
    data = base64.b64decode((root / (item['name'] + '.base64')).read_bytes(), validate=True)
    if hashlib.sha256(data).hexdigest() != item['sha256']:
        raise ValueError('Image digest mismatch: ' + item['name'])
    (root / item['name']).write_bytes(data)
    print(item['name'], len(data), item['sha256'])
