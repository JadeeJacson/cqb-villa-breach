#!/usr/bin/env python3
import argparse,base64,hashlib,io,json,zipfile
from pathlib import Path
parser=argparse.ArgumentParser(description="Restore exact original formal Godot PNGs")
parser.add_argument("--output",type=Path,required=True)
args=parser.parse_args();root=Path(__file__).resolve().parent
index=json.loads((root/"index.json").read_text(encoding="utf-8"))
raw=base64.b64decode("".join((root/p).read_text(encoding="utf-8").strip() for p in index["parts"]),validate=True)
assert hashlib.sha256(raw).hexdigest()==index["archive_sha256"],"archive SHA256 mismatch"
args.output.mkdir(parents=True,exist_ok=True)
with zipfile.ZipFile(io.BytesIO(raw)) as archive:
    assert set(archive.namelist())==set(index["images"]),"unexpected archive entry"
    for name,expected in index["images"].items():
        data=archive.read(name)
        assert len(data)==expected["bytes"] and hashlib.sha256(data).hexdigest()==expected["sha256"],name
        (args.output/name).write_bytes(data)
        print("verified",name,expected["sha256"])
