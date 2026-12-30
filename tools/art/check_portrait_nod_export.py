"""Independently check the true exported skinned surfaces, not just skeleton angles."""

from pathlib import Path
import argparse
import numpy as np
from check_portrait_glance_export import Face

def check(folder):
    neutral, low, returned = (folder / f"{name}.glb" for name in ("neutral", "low", "returned"))
    a, b = Face(neutral), Face(low)
    count = 0
    def expect(condition, detail):
        nonlocal count
        count += 1
        if not condition:
            raise ValueError(detail)

    expect(neutral.read_bytes() == returned.read_bytes(), "exact restoration of the original textured GLB")
    expect(a.parts.keys() == b.parts.keys() == {"Skin_PBR", "Lip", "Eyebrow", "Eye_Sclera", "Eye_Iris", "Eye_Pupil"}, "six native materials")
    expect(a.pics() == b.pics(), "original embedded images")
    expect(a.data["nodes"] == b.data["nodes"] and a.data["materials"] == b.data["materials"], "module transforms and material values")
    # In these shipped modules +Y is up; explicitly check the actual native
    # transforms rather than assuming an unrotated mesh coordinate system.
    for node in a.data["nodes"]:
        if "mesh" in node:
            quat = node.get("rotation", [0, 0, 0, 1])
            expect(abs(quat[0]) + abs(quat[2]) < 1e-6 and "matrix" not in node and node.get("scale", [1, 1, 1]) == [1, 1, 1], "module preserves vertical distances")
    for name in sorted(a.parts):
        for attr in ("TEXCOORD_0",):
            expect(np.array_equal(a.v(name, attr), b.v(name, attr)), f"{name}: same native UV coordinates")
        expect(np.array_equal(a.arr(a.parts[name]["indices"]), b.arr(b.parts[name]["indices"])), f"{name}: unchanged triangles")
        p, q = a.v(name, "POSITION"), b.v(name, "POSITION")
        shift = (q-p).mean(0)
        expect(abs(shift[0]) < .000002 and -.032 < shift[1] < -.012, f"{name}: downward centroid, no sideways slide")
        p, q = p-p.mean(0), q-q.mean(0)
        u, _, vt = np.linalg.svd(p.T @ q)
        rot = u @ vt
        angle = np.degrees(np.arccos(np.clip((np.trace(rot)-1)/2, -1., 1.)))
        residual = np.linalg.norm(p @ rot-q, axis=1).max()
        if name == "Skin_PBR":
            # The neck surface is deliberately weighted across the three pivots.
            expect(10. < angle < 13. and .002 < residual < .03, "head/neck skin bends, rather than all vertices pivoting rigidly")
        else:
            expect(abs(angle - 13.) < .003 and residual < .000002 and np.linalg.det(rot) > .9999, f"{name}: rigid actor pitch")
            expect(np.linalg.norm(a.v(name, "NORMAL") @ rot-b.v(name, "NORMAL"), axis=1).max() < .0004, f"{name}: normals rotate with original geometry")
        if name in ("Lip", "Eye_Pupil"):
            print(f"{name}: vertical displacement = {shift[1]*1000:.3f} mm; fitted rotation = {angle:.4f} degrees.")
    print(f"[NOD-SKIN] checks={count} failed=0")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    check(parser.parse_args().folder)
