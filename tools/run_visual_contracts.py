#!/usr/bin/env python3
"""Run only the environment-visual headless contracts, never the native FPS bench.

The checked-in scenes/scripts contain the assertions. One import, separate
process and temporary user profile per case, fail closed on missing evidence.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
WINDOWS_GODOT = Path(r"F:\Dev\Projects\game-lab\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe")


@dataclass(frozen=True)
class Case:
    name: str
    path: str
    marker: str
    day: bool = False


CASES = (
    Case("mall-pbr", "tests/mall_reset/pbr_material_contract.gd", "MALL_PBR_CONTRACT"),
    Case("mall-lighting", "tests/mall_reset/fixture_lighting_contract.gd", "MALL_FIXTURE_CONTRACT"),
    Case("mall-finish", "tests/mall_reset/finish_v2_contract.gd", "MALL_FINISH_V2_CONTRACT"),
    Case("mall-foliage", "tests/mall_reset/rooted_foliage_contract.gd", "MALL_FOLIAGE_CONTRACT"),
    Case("mall-wall", "tests/mall_reset/commercial_walls_contract.gd", "MALL_COMMERCIAL_WALL_CONTRACT"),
    Case("mall-batching", "tests/mall_reset/unit_box_batch_contract.gd", "MALL_UNIT_BOX_CONTRACT"),
    Case("mall-view-plan", "tests/mall_reset/visual_bench_view_contract.gd", "MALL_VISUAL_PLAN_CONTRACT"),
    Case("site-materials", "tests/site_scan_profile_contract.tscn", "SITE_SCAN_CONTRACT"),
    Case("prop-cache", "tests/prop_visual_cache_contract.tscn", "PROP_VISUAL_CACHE_CONTRACT"),
    Case("site-curtains", "tests/site_folded_curtain_contract.tscn", "SITE_CURTAIN_CONTRACT"),
    Case("p1-depot", "tests/depot_scan_structure_contract.tscn", "DEPOT_SCAN_CONTRACT", True),
    Case("p2-motel-finish", "tests/motel_ring_scan_finish_contract.tscn", "MOTEL_SCAN_CONTRACT", True),
    Case("p3-motel-fixtures", "tests/motel_ring_ceiling_fixture_contract.tscn", "MOTEL_FIXTURE_CONTRACT", True),
    Case("p4-villa-rosette", "tests/villa_rosette_contract.tscn", "VILLA_ROSETTE_CONTRACT", True),
    Case("p5-villa-indices", "tests/villa_indexed_detail_contract.tscn", "VILLA_INDEX_CONTRACT", True),
    Case("p6-motel-planters", "tests/motel_rooted_planters_contract.tscn", "MOTEL_PLANTER_CONTRACT", True),
    Case("q2-foliage-motion", "tests/foliage_motion_contract.gd", "FOLIAGE_MOTION_CONTRACT"),
    Case("q3-foliage-lod", "tests/foliage_lod_contract.gd", "FOLIAGE_LOD_CONTRACT"),
    Case("q3-planter-mesh", "tests/motel_planter_mesh_sharing_contract.tscn", "MOTEL_PLANTER_MESH_CONTRACT"),
    Case("q1-reflection", "tests/reflection_calibration_contract.gd", "REFLECTION_CALIBRATION_CONTRACT"),
    Case("q1-calibration", "tests/material_calibration_contract.gd", "MATERIAL_CALIBRATION_CONTRACT"),
    Case("p8-motel-furniture", "tests/motel_furniture_scan_contract.tscn", "MOTEL_FURNITURE_CONTRACT", True),
)
FLAGS = (
    "CQB_MALL_LEGACY_LOOK", "CQB_MALL_M1_LIGHTING", "CQB_MALL_FINISH_V2",
    "CQB_MALL_ROOTED_FOLIAGE", "CQB_MALL_COMMERCIAL_WALLS", "CQB_MALL_UNIT_BOX_BATCHES",
    "CQB_SITE_SCAN_LOOK", "CQB_PROP_WEAK_VISUAL_CACHE", "CQB_SITE_FOLDED_CURTAINS",
    "CQB_DEPOT_SCAN_STRUCTURE", "CQB_MOTEL_SCAN_FINISH", "CQB_MOTEL_MOUNTED_FIXTURES",
    "CQB_VILLA_ROOTED_ROSETTES", "CQB_VILLA_INDEXED_DETAILS", "CQB_MOTEL_ROOTED_PLANTERS",
    "CQB_MOTEL_FURNITURE_SCAN", "CQB_MOTEL_SHARED_PLANTER_MESH",
)
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
ERROR = re.compile(r"^\s*(?:SCRIPT ERROR|ERROR):", re.MULTILINE)
WARNING = re.compile(r"^\s*WARNING:", re.MULTILINE)


def child_env(profile: Path) -> dict[str, str]:
    env = os.environ.copy()
    for key in FLAGS:
        env.pop(key, None)
    for key, name in (
        ("XDG_DATA_HOME", "data"), ("XDG_CACHE_HOME", "cache"),
        ("XDG_CONFIG_HOME", "config"), ("APPDATA", "appdata"),
        ("LOCALAPPDATA", "localappdata"),
    ):
        destination = profile / name
        destination.mkdir(parents=True, exist_ok=True)
        env[key] = str(destination)
    return env


def as_text(value: bytes | str | None) -> str:
    return value.decode("utf-8", errors="replace") if isinstance(value, bytes) else (value or "")


def run_logged(command: list[str], env: dict[str, str], log: Path, timeout: int) -> dict:
    started = time.monotonic()
    result = {"exit_code": None, "process_error": None}
    try:
        process = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                 timeout=timeout, check=False)
        result["exit_code"] = process.returncode
        output = as_text(process.stdout)
    except subprocess.TimeoutExpired as error:
        result["process_error"] = f"timeout after {timeout}s"
        output = as_text(error.stdout)
    except OSError as error:
        result["process_error"] = str(error)
        output = ""
    if result["process_error"]:
        output += "\nRUNNER: " + result["process_error"] + "\n"
    log.write_text(output, encoding="utf-8")
    result["elapsed_s"] = round(time.monotonic() - started, 3)
    result["errors"] = len(ERROR.findall(ANSI.sub("", output)))
    result["warnings"] = len(WARNING.findall(ANSI.sub("", output)))
    return result


def verify_marker(case: Case, output: str, process: dict) -> dict:
    clean = ANSI.sub("", output)
    pattern = re.compile(r"^" + re.escape(case.marker) + r" checks=(\d+) failures=(\d+)(?:[ \r\t]|$)", re.MULTILINE)
    matches = pattern.findall(clean)
    checks, failures = map(int, matches[0]) if len(matches) == 1 else (None, None)
    reasons = []
    if process.get("process_error"):
        reasons.append(process["process_error"])
    if process.get("exit_code") != 0:
        reasons.append(f"exit code {process.get('exit_code')}")
    if ERROR.search(clean):
        reasons.append("engine/script ERROR lines (see log)")
    if len(matches) != 1:
        reasons.append(f"expected exactly one {case.marker}; found {len(matches)}")
    elif not checks or failures:
        reasons.append(f"invalid assertion result: checks={checks}, failures={failures}")
    return {"status": "failed" if reasons else "passed", "checks": checks,
            "failures": failures, "reasons": reasons}


def run_case(case: Case, godot: str, root: Path, output: Path, timeout: int) -> dict:
    log = output / f"{case.name}.log"
    command = [godot, "--headless", "--path", str(root)]
    command += ["--script", "res://" + case.path] if case.path.endswith(".gd") else ["res://" + case.path]
    with tempfile.TemporaryDirectory(prefix="cqb-visual-user-") as profile:
        process = run_logged(command, child_env(Path(profile)), log, timeout)
    evidence = verify_marker(case, log.read_text(encoding="utf-8"), process)
    return {"name": case.name, "path": case.path, "marker": case.marker,
            "log": log.name, **process, **evidence}


def locate_godot(explicit: str | None) -> str | None:
    if explicit:
        return shutil.which(explicit) or (str(Path(explicit).resolve()) if Path(explicit).is_file() else None)
    if os.environ.get("GODOT"):
        return locate_godot(os.environ["GODOT"])
    if WINDOWS_GODOT.is_file():
        return str(WINDOWS_GODOT)
    return shutil.which("godot") or shutil.which("godot4")


def save_summary(output: Path, summary: dict) -> None:
    (output / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Godot console executable path (or GODOT environment variable)")
    parser.add_argument("--suite", choices=("all", "day"), default="all", help="all 22 environment contracts or seven current day contracts")
    parser.add_argument("--case", action="append", choices=[case.name for case in CASES], help="select one or more specific cases instead of suite")
    parser.add_argument("--list", action="store_true", help="list test entry points without executing anything")
    parser.add_argument("--out", type=Path, help="new, non-existing log folder")
    parser.add_argument("--timeout", type=int, default=180, help="seconds per contract")
    parser.add_argument("--skip-import", action="store_true", help="skip the one-time editor resource import (already imported checkout only)")
    parser.add_argument("--allow-other-version", action="store_true", help="allow a non-4.7.2 Godot engine, explicitly recorded")
    args = parser.parse_args(argv)
    selected = [case for case in CASES if (case.name in args.case if args.case else args.suite=="all" or case.day)]
    if args.list:
        for case in selected:
            print(f"{case.name}: {case.path}")
        return 0
    if args.timeout < 1:
        parser.error("--timeout must be positive")
    godot = locate_godot(args.godot)
    if godot is None:
        parser.error("Godot executable not found; use --godot")
    absent = [case.path for case in selected if not (ROOT / case.path).is_file()]
    if not (ROOT / "project.godot").is_file() or absent:
        parser.error("missing project or contract files: " + ", ".join(absent))
    output = args.out.resolve() if args.out else Path(tempfile.mkdtemp(prefix="cqb-visual-contracts-"))
    if args.out:
        output.mkdir(parents=True, exist_ok=False)
    print(f"Output: {output}", flush=True)
    summary = {"schema": 1, "kind": "headless_visual_contracts", "started_utc": datetime.now(timezone.utc).isoformat(),
               "gpu_or_fps_measured": False, "status": "incomplete", "selected": [c.name for c in selected],
               "version": None, "import": None, "cases": []}
    save_summary(output, summary)
    with tempfile.TemporaryDirectory(prefix="cqb-visual-user-") as profile:
        version = run_logged([godot, "--version"], child_env(Path(profile)), output / "version.log", 30)
    summary["version"] = (output / "version.log").read_text(encoding="utf-8").strip()
    if version["exit_code"] != 0 or version["process_error"] or version["errors"]:
        summary["status"] = "version_failed"
        save_summary(output, summary)
        return 1
    if not re.search(r"\b4\.7\.2(?:\.|\b)", summary["version"]) and not args.allow_other_version:
        summary["status"] = "version_mismatch"
        save_summary(output, summary)
        print("Expected Godot 4.7.2; use --allow-other-version for an explicit comparison.")
        return 1
    if not args.skip_import:
        with tempfile.TemporaryDirectory(prefix="cqb-visual-import-") as profile:
            summary["import"] = run_logged([godot, "--headless", "--path", str(ROOT), "--editor", "--import", "--quit"],
                                           child_env(Path(profile)), output / "import.log", 900)
        if summary["import"]["exit_code"] != 0 or summary["import"]["process_error"] or summary["import"]["errors"]:
            summary["status"] = "import_failed"
            save_summary(output, summary)
            print("Import failed; see import.log. No contract scores claimed.")
            return 1
    for case in selected:
        result = run_case(case, godot, ROOT, output, args.timeout)
        summary["cases"].append(result)
        save_summary(output, summary)
        print(f"{case.name}: {result['status']} ({result['checks']} checks, {result['failures']} failures)", flush=True)
    passed = sum(row["status"]=="passed" for row in summary["cases"])
    summary["status"] = "passed" if passed == len(selected) else "failed"
    summary["passed_cases"] = passed
    summary["finished_utc"] = datetime.now(timezone.utc).isoformat()
    save_summary(output, summary)
    print(f"{passed}/{len(selected)} contracts passed. See {output / 'summary.json'}")
    return 0 if summary["status"]=="passed" else 1


if __name__ == "__main__":
    raise SystemExit(main())
