"""Build a standalone character preview from a checkout, without game autoloads.

Usage: python tools/create_character_preview.py --output /tmp/m3-preview
Then import with Godot 4.7.2 and open the preview scene printed below.
Copies files so the preview survives a change to the original checkout path.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--output", required=True, type=Path)
args = parser.parse_args()
source = Path(__file__).resolve().parents[1]
output = args.output.resolve()
if output == source or source in output.parents:
    parser.error("Choose an output directory outside the source checkout.")
if output.exists() and any(output.iterdir()):
    parser.error("Output must be empty; existing work is never overwritten.")
required = ["scripts/characters", "assets/characters", "tests/character_locomotion"]
for path in required:
    if not (source / path).is_dir():
        parser.error(f"Missing checked-out directory: {path}")
for kind in ("v2", "wardrobe", "hold"):
    root = source / "assets/characters" / kind
    manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    for entry in manifest["modules"]:
        path = (root / entry["path"]).resolve()
        if not path.is_relative_to(source / "assets/characters"):
            parser.error(f"Module outside character assets: {path}")
        if not path.is_file():
            parser.error(f"Missing character module: {path}")
        if entry.get("sha256") and hashlib.sha256(path.read_bytes()).hexdigest() != entry["sha256"]:
            parser.error(f"Changed character module: {path}")
output.mkdir(parents=True, exist_ok=True)
for path in required:
    shutil.copytree(source / path, output / path,
                    ignore=shutil.ignore_patterns(".godot", "*.import", "__pycache__"))
(output / "project.godot").write_text('''config_version=5
[application]
config/name="M3 Character Preview"
[display]
window/size/viewport_width=960
window/size/viewport_height=540
[rendering]
renderer/rendering_method="gl_compatibility"
''')
print(f"Standalone preview created: {output}")
print(f'godot --headless --path "{output}" --editor --import --quit')
print(f'godot --path "{output}" res://tests/character_locomotion/preview.tscn')