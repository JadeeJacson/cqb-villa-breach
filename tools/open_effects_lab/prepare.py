#!/usr/bin/env python3
"""Prepare pinned public assets and isolated Godot projects. No credentials or game files."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
MANIFEST = ROOT / "sources.json"

def invoke(args, *, binary=False, env=None):
    result = subprocess.run([str(arg) for arg in args], capture_output=True, env=env, timeout=300)
    if result.returncode:
        raise RuntimeError(f"Command failed ({result.returncode}): {args[0]}\n{result.stderr.decode('utf-8', 'replace')}\n{result.stdout.decode('utf-8', 'replace')}")
    return result.stdout if binary else result.stdout.decode("utf-8", "replace").strip()

def prepare_sources(stage: Path, cache: Path | None, git: list[str]) -> None:
    sources = json.loads(MANIFEST.read_text(encoding="utf-8"))
    with tempfile.TemporaryDirectory(prefix="vb-effects-git-") as temp:
        for key, data in sources.items():
            commit = data["commit"]
            if cache is None:
                directory = Path(temp) / key
                url = f"https://github.com/{data['repository']}.git"
                invoke([*git, "clone", "--filter=blob:none", "--no-checkout", "--depth=1", url, directory])
                # No external code is run here. Pin the revision even if default HEAD has moved.
                invoke([*git, "-C", directory, "fetch", "--filter=blob:none", "--depth=1", "origin", commit])
                # Prime selected blobs in one checkout instead of repeated lazy fetches.
                invoke([*git, "-C", directory, "checkout", commit, "--", *[row["path"] for row in data["files"]]])
            else:
                directory = cache / key
            if invoke([*git, "-C", directory, "rev-parse", commit + "^{commit}"]) != commit:
                raise RuntimeError(f"Unverified revision: {key}")
            print(f"Preparing {key} @ {commit[:10]} ({len(data['files'])} files)", flush=True)
            for row in data["files"]:
                content = invoke([*git, "-C", directory, "show", f"{commit}:{row['path']}"], binary=True)
                digest = hashlib.sha1(f"blob {len(content)}\0".encode("ascii") + content).hexdigest()
                if digest != row["blob"] or content.startswith(b"version https://git-lfs.github.com/spec/v1"):
                    raise RuntimeError(f"Unexpected blob / LFS pointer: {key}/{row['path']}")
                target = stage / row["destination"]
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(content)

def run_godot(godot: str, project: Path, label: str, args: list[str], env: dict) -> str:
    result = subprocess.run([godot, "--headless", "--path", str(project), *args],
                            capture_output=True, timeout=180, env=env)
    log = (result.stdout + b"\n" + result.stderr).decode("utf-8", "replace").replace("\r\n", "\n")
    (project / f"{label}.log").write_text(log, encoding="utf-8")
    if result.returncode or any(line.lstrip().startswith(("ERROR:", "SCRIPT ERROR:", "Parse Error:", "Error:")) for line in log.splitlines()):
        raise RuntimeError(f"{label} failed in {project.name}:\n{log[-5000:]}")
    return log

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, help="Godot 4.7.2 executable")
    parser.add_argument("--git", default="git")
    parser.add_argument("--git-proxy", help="Optional HTTP proxy for these temporary public clones only")
    parser.add_argument("--source-cache", type=Path, help="Optional existing directory of the pinned upstream Git checkouts (ragdoll, motion, arms, subway)")
    args = parser.parse_args()
    godot = shutil.which(args.godot) or str(Path(args.godot).resolve())
    version = invoke([godot, "--version"])
    if "4.7.2.stable" not in version:
        raise SystemExit(f"Expected Godot 4.7.2-stable, got {version}")
    runtime = ROOT / "runtime"
    if runtime.exists():
        raise SystemExit("runtime already exists. Keep it, or move it out of the project before preparing a fresh copy.")
    with tempfile.TemporaryDirectory(prefix=".stage-", dir=ROOT) as temp:
        stage = Path(temp) / "runtime"
        stage.mkdir()
        (Path(temp) / ".gdignore").touch()
        (stage / ".gdignore").touch()
        git_command = [args.git, "-c", "http.version=HTTP/2"]
        if args.git_proxy:
            git_command += ["-c", f"http.proxy={args.git_proxy}"]
        prepare_sources(stage, args.source_cache, git_command)
        # Dedicated child projects never share the CQB game's user data.
        env = dict(os.environ)
        profile = Path(temp) / "profile"
        for name in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
            folder = profile / name
            folder.mkdir(parents=True, exist_ok=True)
            env[name] = str(folder)
        ragdoll = stage / "ragdoll"
        motion = stage / "motion"
        arms = stage / "arms"
        dest = motion / "demo/assets/character.glb"
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ragdoll / "demo/mannequin/mannequin.glb", dest)
        shutil.copyfile(ragdoll / "demo/mannequin/LICENSE.txt", dest.parent / "LICENSE.txt")
        # Upstream imports its generated demo before it exists. Defer the main scene assignment
        # until after the asset import/bake. Also avoid allocating an unattached debug MeshInstance.
        config = motion / "project.godot"
        original = config.read_text(encoding="utf-8")
        config.write_text(original.replace('run/main_scene="res://demo/demo.tscn"\n', ''), encoding="utf-8")
        debug = motion / "addons/motion_matching/nodes/mm_debug_draw.gd"
        code = debug.read_text(encoding="utf-8")
        if "var _mi := MeshInstance3D.new()" not in code or "top_level = true" not in code:
            raise RuntimeError("Expected pinned motion debug source not found")
        debug.write_text(code.replace("var _mi := MeshInstance3D.new()", "var _mi: MeshInstance3D").replace("top_level = true", "_mi = MeshInstance3D.new()\n\ttop_level = true", 1), encoding="utf-8")
        for name in ("project.godot", "viewer.gd", "viewer.tscn"):
            shutil.copyfile(ROOT / "arms" / (name + ".template"), arms / name)
        for project in (ragdoll, motion, arms):
            print(f"Importing {project.name}", flush=True)
            run_godot(godot, project, "import", ["--editor", "--import", "--quit"], env)
        bake = run_godot(godot, motion, "bake", ["-s", "demo/build_demo.gd"], env)
        if "pack 0 save 0" not in bake or not (motion / "demo/demo_mm_database.res").is_file():
            raise RuntimeError("Motion Matching bake did not produce a database")
        print(bake.strip(), flush=True)
        config.write_text(original, encoding="utf-8")
        for project in (ragdoll, motion, arms):
            log = run_godot(godot, project, "smoke", ["--fixed-fps", "60", "--quit-after", "120"], env)
            if project == arms and "ARMS_VIEWER_READY" not in log:
                raise RuntimeError("Arm viewer readiness marker missing")
            print(f"{project.name}: 120-frame headless smoke passed", flush=True)
        (stage / "PREPARED.json").write_text(json.dumps({"engine": version, "manifest_sha256": hashlib.sha256(MANIFEST.read_bytes()).hexdigest()}, indent=2), encoding="utf-8")
        # Publish only after all resources, imports and checks succeeded; no overwrite.
        stage.rename(runtime)
    print("OPEN EFFECTS PREPARED: restart the lab to load scan textures and child demos.")

if __name__ == "__main__":
    main()
