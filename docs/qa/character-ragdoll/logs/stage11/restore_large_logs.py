from pathlib import Path
import json,gzip,base64,hashlib
p=Path(__file__).resolve().parent
for row in json.loads((p/'large-index.json').read_text(encoding="utf-8")):
 data=gzip.decompress(base64.b64decode((p/row['archive']).read_text(encoding="utf-8")))
 assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256']
 (p/row['name']).write_bytes(data)
 print(row['name'])
