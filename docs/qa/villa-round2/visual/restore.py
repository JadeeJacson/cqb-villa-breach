from pathlib import Path
import base64, hashlib, json
root=Path(__file__).parent
for name, row in json.loads((root/'index.json').read_text(encoding="utf-8")).items():
    raw=base64.b64decode((root/row['storage']).read_text(encoding="utf-8"))
    assert len(raw)==row['bytes'] and hashlib.sha256(raw).hexdigest()==row['sha256']
    (root/name).write_bytes(raw)
    print(name, row['sha256'])
