from pathlib import Path
import json,base64,hashlib
root=Path(__file__).resolve().parent
j=json.loads((root/'recording.json').read_text(encoding="utf-8"));data=base64.b64decode(j['data_base64'],validate=True)
assert hashlib.sha256(data).hexdigest()==j['sha256']
(root/j['filename']).write_bytes(data)
print('Restored movie; SHA256 verified.')
