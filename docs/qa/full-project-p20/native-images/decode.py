from pathlib import Path
import base64,hashlib,json
root=Path(__file__).resolve().parent
for name,row in json.loads((root/'manifest.json').read_text(encoding="utf-8"))['images'].items():
    data=base64.b64decode((root/(name+'.base64')).read_text(encoding="utf-8"),validate=False)
    assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256']
    (root/name).write_bytes(data)
    print(name,'verified',row['sha256'])