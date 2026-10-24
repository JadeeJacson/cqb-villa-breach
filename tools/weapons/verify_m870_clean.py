#!/usr/bin/env python3
"""Copy only declared M870/optic inputs into an empty project and cold-import them.
Does not claim a clean full-game clone or Blender-source round-trip.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]
DIRS = ["assets/models/weapons/m870_user", "assets/models/optics/square_reflex_v1", "scripts/optics"]
FILES = ["scripts/weapons/m870_model.gd", "scripts/weapons/weapon_attachment_catalog.gd"]
SCRIPT = '''extends SceneTree
var checks := 0
var failed := 0
func check(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("  OK   " if value else "[FAIL] ", label)
func _initialize() -> void:
    _run.call_deferred()
func _run() -> void:
    var adapter = load("res://scripts/weapons/m870_model.gd").new()
    root.add_child(adapter)
    check(adapter.build(), "cold source build")
    if not adapter.failure.is_empty():
        print("[M870-CLEAN] checks=%d failed=%d" % [checks, failed])
        quit(1)
        return
    check(adapter.install_dot(), "cold shared optic build")
    check(adapter.source.find_children("*", "MeshInstance3D", true, false).size() == 45, "cold 45 mesh parts")
    var textures := {}
    for mesh in adapter.source.find_children("*", "MeshInstance3D", true, false):
        for surface in mesh.mesh.get_surface_count():
            var material: StandardMaterial3D = mesh.get_active_material(surface)
            check(material != null, "cold material " + String(mesh.name))
            for texture in [material.albedo_texture, material.normal_texture, material.roughness_texture, material.metallic_texture]:
                if texture != null:
                    check(texture.get_width() > 0 and texture.get_height() > 0, "cold texture decoded")
                    textures[texture.resource_path] = true
    check(textures.size() >= 4, "all four PBR texture resources survive cold import")
    check(adapter.anchor("WPN_Muzzle").position.is_equal_approx(Vector3(0, 0, -0.742)), "cold muzzle")
    adapter.queue_free()
    await process_frame
    print("[M870-CLEAN] checks=%d failed=%d" % [checks, failed])
    quit(failed)
'''

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--godot", required=True)
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    version = subprocess.check_output([args.godot, "--version"], text=True, encoding="utf-8").strip()
    if not version.startswith("4.7.2.stable"):
        p.error("Expected official project version 4.7.2 stable")
    output = args.output.resolve()
    project = output / "project"
    if project.exists():
        p.error("Output project already exists: refuse a cached repeat")
    project.mkdir(parents=True)
    manifest = {}
    for directory in DIRS:
        source = ROOT / directory
        shutil.copytree(source, project / directory)
    for filename in FILES:
        target = project / filename
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / filename, target)
    for file in sorted(project.rglob("*")):
        if file.is_file():
            manifest[str(file.relative_to(project))] = hashlib.sha256(file.read_bytes()).hexdigest()
    (output / "input-hashes.json").write_text(json.dumps(manifest, indent=2) + "\n")
    (project / "project.godot").write_text('config_version=5\n[application]\nconfig/name="M870 clean asset gate"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
    (project / "verify_clean.gd").write_text(SCRIPT)
    report = {"engine": version, "scope": "asset-only cold import, not full game", "stages": []}
    for name, extra in [("import", ["--editor", "--import", "--quit"]), ("verify", ["--script", "res://verify_clean.gd"])]:
        result = subprocess.run([args.godot, "--headless", "--path", str(project), *extra], capture_output=True, timeout=120)
        raw = result.stdout + result.stderr
        (output / (name + ".log")).write_bytes(raw)
        text = raw.decode(errors="replace")
        errors = len(re.findall(r"SCRIPT ERROR|Parse Error|Compile Error|(?:^|\n)ERROR:", text))
        match = re.search(r"\[M870-CLEAN\] checks=(\d+) failed=(\d+)", text)
        good = result.returncode == 0 and errors == 0 and (name == "import" or match and int(match[2]) == 0)
        stage = {"stage": name, "passed": bool(good), "exit_code": result.returncode, "engine_errors": errors,
                 "warnings": text.count("WARNING:"), "log_sha256": hashlib.sha256(raw).hexdigest()}
        if match: stage.update(checks=int(match[1]), failed=int(match[2]))
        report["stages"].append(stage)
        (output / "summary.json").write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps(stage), flush=True)
        if not good: return 1
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
