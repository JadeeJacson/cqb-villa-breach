"""Restore exact binary authoring source from lossless text transport chunks.
GitHub text-only MCP cannot write binary blobs. This is not a rebuilt substitute.
"""
from pathlib import Path
import base64,json,hashlib
root=Path(__file__).resolve().parents[3]
folder=root/'art_sources/villa_rooms/batch1'
manifest=json.loads((folder/'source_transport.json').read_text(encoding="utf-8"))
data=base64.b64decode(''.join((folder/p).read_text(encoding="utf-8") for p in manifest['chunks']),validate=True)
assert hashlib.sha256(data).hexdigest()==manifest['sha256']
assert len(data)==manifest['bytes']
path=folder/manifest['filename']
if path.exists() and path.read_bytes()!=data:raise SystemExit('Refusing to overwrite a different editable source: '+str(path))
path.write_bytes(data)
print('RESTORED_EXACT_EDITABLE_SOURCE',path,manifest['sha256'])
