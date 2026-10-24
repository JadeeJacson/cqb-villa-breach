from pathlib import Path
import base64,json,hashlib
p=Path(__file__).resolve().parent
b=base64.b64decode((p/"formal-paused.png.base64").read_text(encoding="utf-8"))
r=json.loads((p/"images.json").read_text(encoding="utf-8"))["formal-paused.png"]
assert len(b)==r["bytes"] and hashlib.sha256(b).hexdigest()==r["sha256"]
(p/"formal-paused.png").write_bytes(b)
print("verified")