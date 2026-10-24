from pathlib import Path
import json,base64,hashlib
root=Path(__file__).resolve().parent
parts=[json.loads(p.read_text(encoding="utf-8")) for p in sorted(root.glob('recording-part-*.json'))]
assert len(parts)==2 and [p['part'] for p in parts]==[1,2]
data=b''.join(base64.b64decode(p['data_base64'],validate=True) for p in parts)
assert hashlib.sha256(data).hexdigest()==parts[0]['complete_sha256']
out=root/'comparison-final.mp4';out.write_bytes(data)
print(f'Restored {out.name}: {len(data)} bytes; SHA256 verified. Visual review still required.')
