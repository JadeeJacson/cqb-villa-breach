"""Reconcile native A/B capture logs, including every measured sample."""
from pathlib import Path
import csv
import hashlib
import json
import math
import statistics
import argparse
import pandas as pd

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--raw", type=Path, default=Path("/data/raw/replay-polish-bench"))
parser.add_argument("--output", type=Path, default=Path("/data/analysis/replay-polish"))
args = parser.parse_args()
RAW, OUT = args.raw, args.output
manifest = json.loads((RAW / "manifest.json").read_text(encoding="utf-8"))
assert len(manifest["runs"]) == 10 and all(r["passed"] for r in manifest["runs"])
parts, independent, hashes, snapshots = [], {}, {}, {}
for file in sorted(RAW.glob("*/samples.csv")):
    table = pd.read_csv(file)
    assert len(table) == 3600 and not table.isna().any().any()
    assert (table.duration_us >= 0).all()
    for case, group in table.groupby("case"):
        assert len(group) == 1800 and set(group["sample"]) == set(range(1800))
    parts.append(table)
    hashes[str(file.relative_to(RAW))] = hashlib.sha256(file.read_bytes()).hexdigest()
    # Independent numeric path: Python's CSV reader and sorted order statistics.
    with file.open(newline="") as stream:
        for row in csv.DictReader(stream):
            independent.setdefault((row["case"], row["variant"]), []).append(int(row["duration_us"]))
    case_report = json.loads((file.parent / "capture.json").read_text(encoding="utf-8"))
    for entry in case_report["cases"]:
        snapshots.setdefault(entry["case"], set()).add(entry["snapshot_sha256"])
    text = (file.parent / "engine.log").read_text(encoding="utf-8")
    assert "Unicode parsing error" not in text and "[FAIL]" not in text
assert all(len(digests) == 1 for digests in snapshots.values())
data = pd.concat(parts, ignore_index=True)
assert len(data) == 36000 and not data.duplicated(["variant", "repeat", "case", "sample"]).any()
rows = []
for (case, variant), group in data.groupby(["case", "variant"], sort=True):
    values = group.duration_us
    row = dict(case=case, variant=variant, measured_calls=len(values),
               mean_us=float(values.mean()), median_us=float(values.median()),
               p95_us=int(values.quantile(.95, interpolation="higher")),
               p99_us=int(values.quantile(.99, interpolation="higher")),
               max_us=int(values.max()))
    check = sorted(independent[(case, variant)])
    assert row["measured_calls"] == len(check) == 9000
    assert row["median_us"] == statistics.median(check)
    assert row["p95_us"] == check[math.ceil((len(check) - 1) * .95)]
    assert row["p99_us"] == check[math.ceil((len(check) - 1) * .99)]
    assert row["max_us"] == check[-1]
    assert abs(row["mean_us"] - sum(check) / len(check)) < 1e-9
    rows.append(row)
comparisons = []
for case in sorted(data["case"].unique()):
    before = next(r for r in rows if r["case"] == case and r["variant"] == "before")
    after = next(r for r in rows if r["case"] == case and r["variant"] == "after")
    comparisons.append(dict(case=case,
        p95_reduction_percent=(before["p95_us"] - after["p95_us"]) / before["p95_us"] * 100,
        median_reduction_percent=(before["median_us"] - after["median_us"]) / before["median_us"] * 100,
        peak_under_300us=after["max_us"] < 300,
        disposition="table",
        reason="Engineering latency distribution QA: quantiles and peak retained, not an FPS chart or hardware claim."))
per_run = (data.groupby(["repeat", "case", "variant"]).duration_us
           .agg(measured_calls="count", median_us="median", max_us="max")
           .reset_index())
evidence = dict(
    scope="synthetic capture call only; no actor collection, rendering or real game",
    grain="one accepted record_frame call after 600 warmup samples per case/process",
    measured_calls=len(data), paired_repeats=5,
    method="alternating AB/BA fresh Godot processes; all runs and all measured samples included",
    warnings="Cloud CPU scheduling/noise uncontrolled; 2KiB opaque pose bytes are not real bone collection.",
    source_manifest=manifest, raw_sha256=hashes, summary=rows, comparisons=comparisons,
    snapshot_digests={key: next(iter(digests)) for key, digests in snapshots.items()},
    independent_check="all counts, means, medians, p95, p99 and maxima match independent CSV/order-statistic path",
    chart_plan="No user-facing analytic chart: coding deliverable; latency distributions retained as compact QA quantile table.",
)
OUT.mkdir(parents=True, exist_ok=True)
(OUT / "evidence.json").write_text(json.dumps(evidence, indent=2) + "\n")
pd.DataFrame(rows).to_csv(OUT / "summary.csv", index=False)
per_run.to_csv(OUT / "per-run.csv", index=False)
print(pd.DataFrame(rows).to_string(index=False))
print("All 36000 samples retained; independent numbers and per-case snapshot equivalence verified.")