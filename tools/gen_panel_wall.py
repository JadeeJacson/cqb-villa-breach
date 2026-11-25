#!/usr/bin/env python3
"""Generate only the controlled panel fixture; runtime never imports the spike."""
import json
import sys
from pathlib import Path

# Source: destruction-spike/tools/gen_cqb_building.py::gen_panel (zero shrink).
sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT.parent / "destruction-spike" / "tools"))
import gen_cqb_building as source  # noqa: E402


def main() -> None:
    # Explicit Voronoi sites make the fixture analytically reproducible as well as
    # deterministic. The source clipping, zero shrink, mass and bonds are unchanged.
    sites = [(x, y) for y in (0.5, 1.5, 2.5) for x in (0.5, 2.0, 3.5)]
    sampler = source.gf.sample_seeds
    source.gf.sample_seeds = lambda _rect, _spacing, _rng: sites
    try:
        data = source.gen_panel(4.0, 3.0, 0.2, 1800.0, "ground")
        perimeter = source.gen_panel(4.0, 3.0, 0.2, 1800.0, "perimeter")
    finally:
        source.gf.sample_seeds = sampler
    # Keep both anchor sets so the same local XY panel can be rotated into a slab.
    for wall, slab in zip(data["fragments"], perimeter["fragments"], strict=True):
        assert wall["poly"] == slab["poly"]
        wall["anchors"].update(slab["anchors"])
    data["meta"].update({"shrink": 0.0, "material_role": "plaster"})
    output = ROOT / "data" / "destruction" / "panel_wall.json"
    output.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"panel={output} fragments={len(data['fragments'])} bonds={len(data['bonds'])}")


if __name__ == "__main__":
    main()
