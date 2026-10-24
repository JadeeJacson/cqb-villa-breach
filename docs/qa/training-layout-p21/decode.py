from pathlib import Path
import base64,hashlib,json
root=Path(__file__).resolve().parent
for name,row in json.loads((root/'image-manifest.json').read_text(encoding="utf-8")).items():
    if not row['original_included']:continue
    path=root/'images'/name
    data=base64.b64decode(Path(str(path)+'.base64').read_text(encoding="utf-8"))
    assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256']
    path.write_bytes(data)
    print(name,'verified')