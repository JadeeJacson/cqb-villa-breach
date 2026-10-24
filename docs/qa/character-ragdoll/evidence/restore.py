from pathlib import Path
import json, base64, hashlib
root = Path(__file__).resolve().parent
for row in json.loads((root / "index.json").read_text(encoding="utf-8"))["images"]:
    data = base64.b64decode((root / (row["file"] + ".b64")).read_text(encoding="utf-8"), validate=False)
    assert len(data) == row["bytes"] and hashlib.sha256(data).hexdigest() == row["sha256"]
    (root / row["file"]).write_bytes(data)
    print(row["file"], row["sha256"])
