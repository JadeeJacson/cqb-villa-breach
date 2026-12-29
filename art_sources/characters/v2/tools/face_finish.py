"""Attach the original close-up face artwork to the fitted neutral face only.

No vertex positions, normals, indices, bone weights, actor state or animations
are changed. The package pipeline restricts this to the reviewed base source.
"""
from pathlib import Path
import hashlib
import json
import shutil

from fit_eyebrows import MARK as BROW_FIT, TextGltf
from skin_detail import signature

TARGET = "parts/08_Equipment_BoneBound.gltf"
BANK = Path(__file__).resolve().parents[4] / "assets/characters/v2/neutral_detail"
MARK = "cqb_neutral_face_finish"
ART = {"Eyebrow": "neutral_brow_fibres.png", "Eye_Iris": "neutral_iris_color.png",
       "Eye_Sclera": "neutral_sclera_color.png"}
# The approved POSITION/UV/indices of the fitted input, not just a material name.
STOCK = {
    "Eyebrow": ("148713a2e3a5caa1c8e354300bb4854ad8af066b5028b82c036714dffe61a24f", "e348debc95d2e29951a10888d4841f02cadfff76d97e6fa1a8100ceefa7cc78e", "f1f5db230bebcbc1d4dba9e735ebbce4672a792d5acce8a2ad02e24c32fbc143"),
    "Eye_Iris": ("40a9a4fd85758f6c51650456b5c412f47b284f26de49f1dc6f8902a3903d38da", "cf218d6e3683928ed355ae9de025728bfaaac25c9412751b9d6ceaf4eaae3aff", "e9206c2780e043d25bfeee0604917a4199ec1f21f0c5c8f9fa02176694964b8a"),
    "Eye_Sclera": ("69ee360d290c4cfbf6d660c99a91be49c9e2d4f165c105dd00b33a84d5ea7260", "cc6b63c8ed39ab5e10ea094eba094b7a31db435a6edb201a18105da37e34605a", "dd75a9556f6bf2a8f6dc4025b54756d0dda1604ccc0a71b1b0ab9a682090de40"),
}


def map_uv(name, positions):
    result = [None] * len(positions)
    for side in (-1, 1):
        ids = [i for i, p in enumerate(positions) if p[0] * side > 0]
        if name == "Eyebrow":
            # The original fitted strip has five cross-sections of six points
            # per side. Inner-to-outer UV direction mirrors the natural flow.
            if len(ids) != 30:
                raise ValueError("Unexpected brow topology")
            ids.sort(key=lambda i: abs(positions[i][0]))
            for k in range(5):
                ring = ids[k*6:k*6+6]
                ys = [positions[i][1] for i in ring]
                lo, hi = min(ys), max(ys)
                for i in ring:
                    result[i] = (k/4, 1-(positions[i][1]-lo)/(hi-lo))
        else:
            radius = .0065 if name == "Eye_Iris" else .0125
            center = [(min(positions[i][j] for i in ids) + max(positions[i][j] for i in ids))/2 for j in (0, 1)]
            for i in ids:
                x, y, _ = positions[i]
                result[i] = (.5 + (x-center[0])/(2*radius), .5 - (y-center[1])/(2*radius))
    if any(v is None for v in result):
        raise ValueError("Unmapped facial vertex")
    return result


def apply_package(dest, entries, bank=BANK):
    dest, bank = Path(dest), Path(bank)
    row = next((r for r in entries if r["path"] == TARGET), None)
    if row is None:
        return False
    path = dest / TARGET
    g = TextGltf(path)
    extras = g.doc.get("extras", {})
    if extras.get(BROW_FIT) != 1:
        return False
    installed = extras.get(MARK) == 1
    if not installed:
        for name in ART:
            p = g.primitive(name)
            pbr = g.doc["materials"][p["material"]]["pbrMetallicRoughness"]
            if "baseColorTexture" in pbr:
                return False  # never overwrite different authored artwork
            if signature(g, p) != STOCK[name]:
                raise ValueError("Neutral face topology/UV changed: review " + name)
    out = dest / "neutral_detail"
    out.mkdir(exist_ok=True)
    for filename in ART.values():
        src, tgt = bank / filename, out / filename
        if not src.is_file():
            raise FileNotFoundError(src)
        if src.resolve() == tgt.resolve():
            continue
        if tgt.exists() and tgt.read_bytes() != src.read_bytes():
            raise ValueError("Refusing to replace different facial texture: " + filename)
        if not tgt.exists():
            shutil.copyfile(src, tgt)
    if installed:
        return False
    for name, filename in ART.items():
        p = g.primitive(name)
        a = p["attributes"]
        g.write(a["TEXCOORD_0"], map_uv(name, g.read(a["POSITION"])))
        mat = g.doc["materials"][p["material"]]
        idx = len(g.doc.setdefault("images", []))
        g.doc["images"].append({"uri": "../neutral_detail/" + filename, "name": Path(filename).stem})
        tid = len(g.doc.setdefault("textures", []))
        g.doc["textures"].append({"source": idx})
        if name == "Eyebrow":
            mat.update(alphaMode="MASK", alphaCutoff=.32)
        rough = {"Eyebrow": .83, "Eye_Iris": .27, "Eye_Sclera": .26}[name]
        mat["pbrMetallicRoughness"].update(baseColorTexture={"index": tid}, baseColorFactor=[1,1,1,1], roughnessFactor=rough)
    g.doc.setdefault("extras", {})[MARK] = 1
    data = g.encoded()
    if len(data) > 880000:
        raise ValueError("Neutral detail module exceeds budget")
    path.write_bytes(data)
    row.update(bytes=len(data), sha256=hashlib.sha256(data).hexdigest())
    return True


if __name__ == "__main__":
    root = BANK.parent
    manifest = root / "manifest.json"
    data = json.loads(manifest.read_text(encoding="utf-8"))
    if apply_package(root, data["modules"]):
        manifest.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
