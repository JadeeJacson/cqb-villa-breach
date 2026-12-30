"""Restore original native PNGs from lossless text-only GitHub transport."""
from pathlib import Path
import base64,json,hashlib,io,zipfile
root=Path(__file__).resolve().parents[2];folder=root/'docs/qa/villa-rooms-batch1'
m=json.loads((folder/'evidence_transport.json').read_text(encoding="utf-8"))
raw=base64.b64decode(''.join((folder/p).read_text(encoding="utf-8") for p in m['chunks']),validate=True)
assert hashlib.sha256(raw).hexdigest()==m['sha256']
with zipfile.ZipFile(io.BytesIO(raw)) as z:
 for n in z.namelist():
  path=folder/n
  assert path.resolve().is_relative_to(folder.resolve())
  data=z.read(n)
  if path.exists() and path.read_bytes()!=data:raise SystemExit('Refusing to replace different evidence: '+n)
  path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data)
print('RESTORED_EXACT_NATIVE_EVIDENCE',m['files'], 'files')
