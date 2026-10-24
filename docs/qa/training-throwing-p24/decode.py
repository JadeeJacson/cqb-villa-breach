from pathlib import Path
import json,base64,hashlib
root=Path(__file__).resolve().parent
for name,row in json.loads((root/'images.json').read_text()).items():
    if not row['archived_losslessly']:continue
    data=base64.b64decode((root/(name+'.base64')).read_text())
    assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256']
    (root/name).write_bytes(data)
    print(name,'verified')
