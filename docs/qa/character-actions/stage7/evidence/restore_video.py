from pathlib import Path
import json,base64,hashlib
p=Path(__file__).with_name("pickup-video.base64.json")
j=json.loads(p.read_text(encoding="utf-8"));b=base64.b64decode(j["data"],validate=True)
assert len(b)==j["bytes"] and hashlib.sha256(b).hexdigest()==j["sha256"]
out=p.with_name(j["filename"]);out.write_bytes(b);print(out.name)
