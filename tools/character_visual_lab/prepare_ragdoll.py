#!/usr/bin/env python3
"""Build independent passive mannequin physics project from C1's neutral asset."""
import hashlib
from pathlib import Path
import tempfile

ROOT=Path(__file__).resolve().parents[2]
SOURCE=ROOT/"artifacts/character_visual_lab/mannequin.glb"
OUTPUT=ROOT/"artifacts/character_ragdoll_visual_lab"
TEMPLATES=Path(__file__).resolve().parent/"ragdoll_templates"
ASSET_SHA="08d3dcb5fba5f1c498cfb42e75b2b68af9c5d78d8c3715a6bea69ef84ba44b57"

def main():
    if OUTPUT.exists():
        raise SystemExit("Output already exists; move it aside before regenerating.")
    if not SOURCE.exists():
        raise SystemExit("Run prepare.py first.")
    data=SOURCE.read_bytes()
    if hashlib.sha256(data).hexdigest()!=ASSET_SHA:
        raise ValueError("C1 neutral source asset mismatch")
    OUTPUT.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT.parent,prefix=".ragdoll-stage-") as folder:
        stage=Path(folder)/"gallery"
        stage.mkdir()
        (stage/".gdignore").touch()
        project=stage/"project"
        project.mkdir()
        for file in sorted(TEMPLATES.glob("*.template")):
            (project/file.name.removesuffix(".template")).write_bytes(file.read_bytes())
        (project/"mannequin.glb").write_bytes(data)
        stage.rename(OUTPUT)
    print(f"Independent project: {OUTPUT/'project'}")

if __name__=="__main__":
    main()
