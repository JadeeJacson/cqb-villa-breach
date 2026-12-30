#!/usr/bin/env python3
"""Fast offline integrity check for the authored villa textile."""
import hashlib
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
folder = ROOT / "assets/environment/villa_textile_finish"
manifest = json.loads((folder / "manifest.json").read_text())
assert manifest["source_license"] == "CC0-1.0"
assert hashlib.sha256((ROOT / manifest["source"]).read_bytes()).hexdigest() == manifest["source_sha256"]
for name, item in manifest["files"].items():
    data = (folder / name).read_bytes()
    assert hashlib.sha256(data).hexdigest() == item["sha256"], name
    assert len(data) == item["bytes"], name
    assert list(Image.open(folder / name).size) == item["size"], name
    metadata = (folder / (name + ".import")).read_text()
    assert "mipmaps/generate=true" in metadata, name
    assert "compress/mode=2" in metadata, name
    if "_normal" in name:
        assert "compress/normal_map=1" in metadata
        assert "process/normal_map_invert_y=false" in metadata
print("villa rug source, three maps, checksums and import contracts OK")
