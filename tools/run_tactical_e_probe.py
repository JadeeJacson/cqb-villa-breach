#!/usr/bin/env python3
"""Isolated REAL Godot physics probe. Not a full-game/actor integration test."""
import argparse
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
FILES = ["scripts/tactics/effect_occlusion.gd", "tests/tactics/effect_occlusion_probe.gd", "tests/tactics/effect_occlusion_probe.tscn"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    output = pathlib.Path(args.output).resolve()
    if output == ROOT or ROOT in output.parents:
        parser.error("output must be outside project")
    output.mkdir(parents=True, exist_ok=True)
    engine = str(pathlib.Path(args.godot).resolve())
    version = subprocess.check_output([engine, "--version"], text=True, encoding="utf-8").strip()
    if version != "4.7.2.stable.official.ed1daf0bf":
        raise SystemExit("Expected pinned official 4.7.2; got " + version)
    # Require all files before invocation; never fill missing game code with stubs.
    hashes = {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in FILES}
    with tempfile.TemporaryDirectory(prefix="isolated-", dir=output) as temp:
        project = pathlib.Path(temp)
        for rel in FILES:
            dest = project / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / rel, dest)
        (project / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Tactical E isolated physics probe"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        commands = [
            [engine, "--headless", "--path", temp, "--editor", "--import"],
            [engine, "--headless", "--path", temp, "res://tests/tactics/effect_occlusion_probe.tscn"],
        ]
        results = []
        for name, command in zip(["import", "physics"], commands):
            try:
                env = dict(os.environ, XDG_DATA_HOME=str(output / "user"), XDG_CONFIG_HOME=str(output / "config"))
                run = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", timeout=90)
                text, code = run.stdout, run.returncode
            except subprocess.TimeoutExpired as exc:
                text = (exc.stdout or b"").decode(errors="replace") if isinstance(exc.stdout, bytes) else (exc.stdout or "")
                text += "\nEXTERNAL TIMEOUT\n"
                code = 124
            (output / (name + ".log")).write_text(text)
            errors = len(re.findall(r"(?m)^(?:SCRIPT ERROR|ERROR):", text))
            warnings = len(re.findall(r"(?m)^WARNING:", text))
            results.append({"phase": name, "exit_code": code, "errors": errors, "warnings": warnings})
            if code or errors:
                break
    text = (output / "physics.log").read_text(encoding="utf-8") if len(results) == 2 else ""
    markers = re.findall(r"\[TACTICAL-E-OCCLUSION-DONE\] checks=(\d+) failures=(\d+)", text)
    passed = (len(results) == 2 and all(r["exit_code"] == 0 and r["errors"] == 0 and r["warnings"] == 0 for r in results)
              and len(markers) == 1 and markers[0] == ("47", "0"))
    summary = {"scope": "isolated physics helper only; NOT production actors or full game", "engine": version,
               "results": results, "completion": markers, "sha256": hashes, "passed": passed}
    (output / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(summary, ensure_ascii=False))
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
