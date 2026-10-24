"""Restore and checksum the compact GIF recorded from the actual Godot scene."""
import base64,hashlib,json,pathlib
root=pathlib.Path(__file__).resolve().parent
meta=json.loads((root/'preview-index.json').read_text(encoding="utf-8"))
raw=base64.b64decode(''.join((root/p).read_text(encoding="utf-8") for p in meta['parts']))
assert hashlib.sha256(raw).hexdigest()==meta['sha256'],'Preview checksum mismatch'
out=root/meta['filename'];out.write_bytes(raw);print(out)
