#!/usr/bin/env python3
"""Independent triangle SAT after actual Godot skinning, not AABB acceptance."""
import json
import sys
from pathlib import Path
import numpy as np

def triangles(row):
    return np.asarray(row["vertices"], dtype=float)[np.asarray(row["indices"], dtype=int).reshape(-1, 3)]

def sat_one_many(a, b):
    """Triangle/triangle SAT, including coplanar in-plane edge normals."""
    ea = np.roll(a, -1, axis=0) - a
    eb = np.roll(b, -1, axis=1) - b
    na = np.cross(ea[0], ea[1])
    nb = np.cross(eb[:, 0], eb[:, 1])
    axes = [np.broadcast_to(na, (len(b), 3)), nb]
    for e in ea:
        for j in range(3):
            axes.append(np.cross(e, eb[:, j]))
        axes.append(np.broadcast_to(np.cross(na, e), (len(b), 3)))
    for j in range(3):
        axes.append(np.cross(nb, eb[:, j]))
    intersects = np.ones(len(b), dtype=bool)
    for axis in axes:
        length = np.linalg.norm(axis, axis=1)
        valid = length > 1e-12
        axis = axis / np.maximum(length[:, None], 1e-30)
        pa = a @ axis.T
        pb = np.einsum("nij,nj->ni", b, axis)
        separated = (pa.max(axis=0) < pb.min(axis=1) - 1e-7) | (pb.max(axis=1) < pa.min(axis=0) - 1e-7)
        intersects &= ~(valid & separated)
    return intersects

def selftest():
    a = np.array([[0., 0., 0.], [1., 0., 0.], [0., 1., 0.]])
    tests = np.array([
        [[.2,.2,-1],[.2,.2,1],[.8,.2,0]],
        [[2,2,0],[3,2,0],[2,3,0]],
        [[.2,.2,0],[.4,.2,0],[.2,.4,0]],
        [[.2,.2,1],[.4,.2,1],[.2,.4,1]],
    ])
    assert sat_one_many(a, tests).tolist() == [True, False, True, False]

def main():
    selftest()
    frames = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    rows = []
    for frame in frames:
        stock = np.concatenate([triangles(s) for s in frame["stock"]])
        hits = {}
        for row in frame["body"]:
            body = triangles(row)
            lo, hi = body.min(axis=1), body.max(axis=1)
            count = 0
            for a in stock:
                ids = np.flatnonzero(((hi >= a.min(axis=0) - 1e-7) & (lo <= a.max(axis=0) + 1e-7)).all(axis=1))
                if len(ids):
                    count += int(sat_one_many(a, body[ids]).sum())
            if count:
                hits[row["name"] + "/" + str(row["surface"])] = count
        rows.append({"label":frame["label"], "intersection_pairs":hits, "passed":not hits})
        print("CONTACT", frame["label"], hits)
    output = {"frames":rows,"failures":sum(not r["passed"] for r in rows),"checker_selftests":4,
              "scope":"stock surface vs body surface; not full self-collision or production hitboxes"}
    Path(sys.argv[2]).write_text(json.dumps(output, indent=2) + "\n")
    print("HOLD_CONTACT_CHECK_DONE frames=%d failures=%d" % (len(rows), output["failures"]))
    return bool(output["failures"])
if __name__ == "__main__":
    sys.exit(main())