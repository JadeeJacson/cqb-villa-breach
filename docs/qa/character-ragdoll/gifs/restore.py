from pathlib import Path
import json,gzip,base64,hashlib
p=Path(__file__).resolve().parent
for r in json.loads((p/'index.json').read_text(encoding="utf-8")):
 d=gzip.decompress(base64.b64decode((p/(r['name']+'.gz.b64')).read_text(encoding="utf-8")))
 assert len(d)==r['bytes'] and hashlib.sha256(d).hexdigest()==r['sha256']
 (p/r['name']).write_bytes(d)
 print(r['name'])
