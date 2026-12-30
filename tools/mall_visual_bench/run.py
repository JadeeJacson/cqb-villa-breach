"""Run a multi-arm *native* mall environment benchmark; standard library only."""
from __future__ import annotations

import argparse
import csv
import json
import math
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
SCENE = "res://tests/mall_reset/visual_bench.tscn"
DEFAULT_GODOT = Path(r"F:\Dev\Projects\game-lab\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe")
ARMS = ("legacy", "m1", "m2", "m4", "m5", "m6", "m7")
VIEWS = ("1f.gallery_n", "1f.lobby", "1f.shop_es")
COLUMNS = ("frame_wall_ms", "process_monitor_ms", "physics_monitor_ms", "draw_calls", "primitives", "rendered_objects")
ERROR = re.compile(r"(?m)^\s*(?:SCRIPT ERROR:|ERROR:|Parse Error:|MALL_VISUAL_BENCH_FAILED)")


def percentile(values: list[float], q: float) -> float:
    """Linear interpolation on sorted samples, R-7; not reciprocal FPS."""
    if not values or not 0 <= q <= 1:
        raise ValueError("invalid percentile sample or quantile")
    ordered = sorted(values)
    position = (len(ordered) - 1) * q
    lower = math.floor(position)
    upper = math.ceil(position)
    fraction = position - lower
    return ordered[lower] + (ordered[upper] - ordered[lower]) * fraction


def valid_number(value: object) -> bool:
    return type(value) in (float, int) and math.isfinite(value)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def png_size(path: Path) -> tuple[int, int]:
    with path.open("rb") as stream:
        header = stream.read(24)
        require(len(header) == 24 and header[:8] == b"\x89PNG\r\n\x1a\n" and header[12:16] == b"IHDR",
                f"{path.name}: missing PNG header")
        stream.seek(-12, 2)
        require(stream.read(12) == b"\x00\x00\x00\x00IEND\xaeB\x60\x82", f"{path.name}: incomplete PNG")
    return struct.unpack(">II", header[16:24])


def validate_result(report: dict, arm: str, folder: Path, user_root: Path,
                    size: tuple[int, int], warmup: float, sample: float) -> None:
    require(report.get("schema") == "mall-visual-bench-v1" and report.get("arm") == arm, "wrong schema or arm")
    require(str(report.get("version", "")).startswith("4.7.2-stable"), "wrong engine version")
    require(report.get("renderer") == "forward_plus", "not Forward+")
    adapter = str(report.get("adapter", ""))
    require(bool(adapter) and not any(word in adapter.lower() for word in ("llvmpipe", "lavapipe", "swiftshader", "basic render driver")),
            f"missing or software GPU adapter: {adapter!r}")
    require(report.get("resolution") == list(size), "wrong resolution")
    require(report.get("viewport_scale") == 1.0 and report.get("engine_max_fps") == 0 and report.get("vsync") == 0,
            "resolution scale or frame cap differs")
    actual_user = Path(report["user_dir"]).resolve()
    require(actual_user.is_relative_to(user_root.resolve()), "user:// not isolated")
    require(report.get("visual_profile") == ("legacy" if arm == "legacy" else "mall-pbr-v2" if arm in ("m4", "m5", "m6", "m7") else "mall-pbr-v1"), "wrong runtime visual profile")
    require(report.get("lights", {}).get("omni") == (41 if arm in ("m2", "m4", "m5", "m6", "m7") else 44) and
            report.get("lights", {}).get("spot") == (7 if arm in ("m2", "m4", "m5", "m6", "m7") else 0), "wrong runtime light count")
    require(report.get("fittings", {}).get("rooms", 0) == (7 if arm in ("m2", "m4", "m5", "m6", "m7") else 0), "wrong runtime fitting count")
    require(report.get("foliage_profile") == ("mall-rooted-foliage-v1" if arm in ("m5", "m6", "m7") else "legacy-spheres") and (report.get("greenery", {}).get("pots", 0) > 0 if arm in ("m5", "m6", "m7") else not report.get("greenery")), "wrong foliage profile")
    commercial = report.get("commercial_walls", {})
    require((commercial.get("profile") == "mall-commercial-walls-v1" and commercial.get("walls", 0) > 0) if arm in ("m6", "m7") else not commercial, "wrong commercial wall profile")
    batches = report.get("unit_box_batches", {})
    require((batches.get("profile") == "mall-unit-box-batches-v1" and
             batches.get("exact_size_groups", 0) > batches.get("groups", 0) > 0 and
             batches.get("unit_instances", 0) > 0) if arm == "m7" else not batches, "wrong static box batching profile")
    require(report.get("columns") == list(COLUMNS) and report.get("gpu_frame_ms") is None, "wrong sample schema")
    require(report.get("warmup_s") == warmup and report.get("sample_s") == sample, "wrong timing settings")
    views = report.get("views", [])
    require([view.get("id") for view in views] == list(VIEWS), "wrong or missing camera views")
    for view in views:
        name = view["id"]
        for key in ("eye", "target"):
            require(len(view[key]) == 3 and all(valid_number(v) for v in view[key]), f"{name}: invalid camera {key}")
        expected_png = name.replace(".", "_") + ".png"
        require(view.get("screenshot") == expected_png and png_size(folder / expected_png) == size,
                f"{name}: screenshot missing or unexpected size")
        rows = view.get("frames", [])
        require(len(rows) >= 20, f"{name}: fewer than 20 frames")
        for row in rows:
            require(len(row) == len(COLUMNS) and all(valid_number(n) and n >= 0 for n in row) and row[0] > 0,
                    f"{name}: invalid sample")
            require(all(float(n).is_integer() for n in row[3:]), f"{name}: invalid render counts")
        elapsed = view.get("elapsed_s")
        require(valid_number(elapsed) and elapsed >= sample and abs(sum(r[0] for r in rows)/1000 - elapsed) < 0.01,
                f"{name}: sample duration inconsistent")
        require(any(r[3] > 0 and r[5] > 0 for r in rows), f"{name}: empty renderer counters")


def compare_context(reference: dict, other: dict) -> None:
    fields = ("version", "version_hash", "renderer", "adapter", "vendor", "resolution", "viewport_scale",
              "settings", "engine_max_fps", "vsync", "warmup_s", "sample_s")
    for key in fields:
        require(reference.get(key) == other.get(key), f"non-comparable arms: {key}")
    for a, b in zip(reference["views"], other["views"], strict=True):
        require((a["id"], a["eye"], a["target"]) == (b["id"], b["eye"], b["target"]),
                "non-comparable camera plan")


def summarize(report: dict) -> list[dict]:
    results = []
    for view in report["views"]:
        rows = view["frames"]
        frame_ms = [row[0] for row in rows]
        results.append({
            "arm": report["arm"], "view": view["id"], "samples": len(rows),
            "duration_s": view["elapsed_s"],
            "wall_p50_ms": percentile(frame_ms, .5),
            "wall_p95_ms": percentile(frame_ms, .95),
            "wall_p99_ms": percentile(frame_ms, .99),
            "mean_fps": 1000.0 / (sum(frame_ms) / len(frame_ms)),
            "process_monitor_p50_ms": percentile([r[1] for r in rows], .5),
            "physics_monitor_p50_ms": percentile([r[2] for r in rows], .5),
            "draws_p50": percentile([r[3] for r in rows], .5),
            "draws_peak": max(r[3] for r in rows),
            "primitives_p50": percentile([r[4] for r in rows], .5),
            "objects_p50": percentile([r[5] for r in rows], .5),
            "gpu_frame_ms": None,
            "screenshot": f'{report["arm"]}/{view["screenshot"]}',
        })
    return results


def child_env(user_root: Path, arm: str | None = None) -> dict[str, str]:
    env = os.environ.copy()
    for name, path in (("XDG_DATA_HOME", user_root / "data"), ("XDG_CACHE_HOME", user_root / "cache"),
                       ("XDG_CONFIG_HOME", user_root / "config"), ("APPDATA", user_root / "appdata")):
        path.mkdir(parents=True, exist_ok=True)
        env[name] = str(path)
    env["GODOT_SILENCE_ROOT_WARNING"] = "1"
    if arm is not None:
        env["CQB_MALL_LEGACY_LOOK"] = "1" if arm == "legacy" else "0"
        env["CQB_MALL_M1_LIGHTING"] = "1" if arm == "m1" else "0"
        env["CQB_MALL_FINISH_V2"] = "1" if arm in ("m4", "m5", "m6", "m7") else "0"
        env["CQB_MALL_ROOTED_FOLIAGE"] = "1" if arm in ("m5", "m6", "m7") else "0"
        env["CQB_MALL_COMMERCIAL_WALLS"] = "1" if arm in ("m6", "m7") else "0"
        env["CQB_MALL_UNIT_BOX_BATCHES"] = "1" if arm == "m7" else "0"
    return env


def run_logged(command: list[str], env: dict[str, str], log: Path, timeout: int) -> str:
    print("Running:", command[0], "→", log, flush=True)
    with log.open("wb") as out:
        result = subprocess.run(command, cwd=ROOT, env=env, stdout=out, stderr=subprocess.STDOUT,
                                timeout=timeout, check=False)
    text = log.read_text(encoding="utf-8", errors="replace")
    require(result.returncode == 0 and not ERROR.search(text), f"engine failed ({result.returncode}); inspect {log}")
    return text


def write_csv(path: Path, items: list[dict]) -> None:
    with path.open("w", encoding="utf-8-sig", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(items[0]))
        writer.writeheader()
        writer.writerows(items)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=str(DEFAULT_GODOT) if DEFAULT_GODOT.exists() else shutil.which("godot"))
    parser.add_argument("--out", type=Path, help="new empty output path; default is a timestamped temp folder")
    parser.add_argument("--width", type=int, default=1280)
    parser.add_argument("--height", type=int, default=720)
    parser.add_argument("--warmup", type=float, default=8.0)
    parser.add_argument("--sample", type=float, default=12.0)
    parser.add_argument("--order", default="legacy,m1,m2", help="two to seven distinct arms from legacy,m1,m2,m4,m5,m6,m7 (e.g. m2,m7; reverse to check order bias)")
    parser.add_argument("--gpu-index", type=int, default=None, help="optional Godot device index")
    parser.add_argument("--skip-import", action="store_true", help="only if this checkout was already imported with Godot 4.7.2")
    args = parser.parse_args()
    order = args.order.split(",")
    if not args.godot or not (2 <= len(order) <= len(ARMS) and len(set(order)) == len(order) and all(a in ARMS for a in order)) or not (640 <= args.width <= 3840 and 360 <= args.height <= 2160) or not (2 <= args.warmup <= 60 and 5 <= args.sample <= 120) or (args.gpu_index is not None and args.gpu_index < 0):
        parser.error("provide Godot 4.7.2 and valid resolution, order, warmup, sample and GPU index")
    godot = shutil.which(args.godot) or str(Path(args.godot).expanduser().resolve())
    version = subprocess.run([godot, "--version"], capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=30, check=True).stdout
    if not re.search(r"(?m)^4\.7\.2\.stable(?:\.|$)", version):
        parser.error(f"Godot 4.7.2-stable required; got {version.strip()}")
    output = (args.out or (Path(tempfile.gettempdir()) / "cqb-mall-visual-bench" / time.strftime("%Y%m%d-%H%M%S"))).resolve()
    output.mkdir(parents=True, exist_ok=False)
    print(f"Output: {output}", flush=True)
    reports: dict[str, dict] = {}
    try:
        if not args.skip_import:
            run_logged([godot, "--headless", "--path", str(ROOT), "--editor", "--import", "--quit"],
                       child_env(output / "import-user"), output / "import.log", 900)
        for arm in order:
            folder = output / arm
            folder.mkdir()
            user_root = folder / "isolated-user"
            command = [godot, "--path", str(ROOT), "--rendering-method", "forward_plus",
                       "--resolution", f"{args.width}x{args.height}", "--disable-vsync"]
            if args.gpu_index is not None:
                command += ["--gpu-index", str(args.gpu_index)]
            command += [SCENE, "--", f"--bench-arm={arm}", f"--bench-output={folder}",
                        f"--bench-user-root={user_root}", f"--bench-width={args.width}", f"--bench-height={args.height}",
                        f"--bench-warmup={args.warmup}", f"--bench-sample={args.sample}"]
            log = run_logged(command, child_env(user_root, arm), folder / "engine.log",
                             math.ceil(240 + 3*(args.warmup+args.sample)))
            require(f"MALL_VISUAL_BENCH_COMPLETE {arm} views=3" in log.splitlines(), f"{arm}: no completion marker")
            report = json.loads((folder / "result.json").read_text(encoding="utf-8"))
            validate_result(report, arm, folder, user_root, (args.width, args.height), args.warmup, args.sample)
            if reports:
                compare_context(next(iter(reports.values())), report)
            reports[arm] = report
        selected = [arm for arm in ARMS if arm in reports]
        summary = [row for arm in selected for row in summarize(reports[arm])]
        frames = [{"arm": arm, "view": view["id"], "frame": i+1, **dict(zip(COLUMNS, row, strict=True))}
                  for arm in selected for view in reports[arm]["views"] for i, row in enumerate(view["frames"])]
        write_csv(output / "summary.csv", summary)
        write_csv(output / "frames.csv", frames)
        meta = {key: reports[selected[0]][key] for key in ("version", "version_hash", "renderer", "adapter", "vendor", "resolution", "settings")}
        result = {"status": "measurement_complete_visual_review_pending", "order": order, "machine": meta,
                  "note": "Whole-frame wall intervals; GPU time unavailable; no automatic visual or performance pass.",
                  "summary": summary}
        (output / "summary.json").write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    except (ValueError, OSError, KeyError, TypeError, subprocess.SubprocessError) as exc:
        print(f"Benchmark incomplete: {exc}\nPartial artifacts preserved: {output}")
        return 2
    print(f"Complete; inspect actual PNGs and frame-time CSV: {output}")
    for row in summary:
        print(f'{row["arm"]:6} {row["view"]:14} p50={row["wall_p50_ms"]:.2f} p95={row["wall_p95_ms"]:.2f} p99={row["wall_p99_ms"]:.2f} ms')
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
