#!/usr/bin/env python3
"""Decode and SHA-verify raw logs/screenshots into an external directory."""
import argparse
import base64
import hashlib
import io
import json
from pathlib import Path
import zipfile

HERE = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--output", required=True, type=Path)
args = parser.parse_args()
out = args.output.resolve()
root = HERE.parents[2]
if out.is_relative_to(root):
    parser.error("Output must be outside the project")
index = json.loads((HERE / "evidence-index.json").read_text(encoding="utf-8"))
encoded = bytearray()
for part in index["parts"]:
    text = (HERE / part["path"]).read_bytes()
    if hashlib.sha256(text).hexdigest() != part["sha256"]:
        raise SystemExit("Part SHA mismatch: " + part["path"])
    encoded.extend(text)
raw = base64.b64decode(encoded, validate=True)
if len(raw) != index["zip_bytes"] or hashlib.sha256(raw).hexdigest() != index["zip_sha256"]:
    raise SystemExit("Archive SHA mismatch")
with zipfile.ZipFile(io.BytesIO(raw)) as archive:
    if sorted(archive.namelist()) != sorted(row["path"] for row in index["files"]):
        raise SystemExit("Unexpected archive entries")
    for row in index["files"]:
        target = (out / row["path"]).resolve()
        if not target.is_relative_to(out):
            raise SystemExit("Unsafe archive path")
        data = archive.read(row["path"])
        if len(data) != row["bytes"] or hashlib.sha256(data).hexdigest() != row["sha256"]:
            raise SystemExit("File SHA mismatch: " + row["path"])
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
print("VERIFIED", len(index["files"]), "files into", out)
