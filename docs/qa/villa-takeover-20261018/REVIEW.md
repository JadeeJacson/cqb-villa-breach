# Villa takeover — executed first production slice

Production commit: `5caf18623dea2665bad85595b568f5a8d2a6f914`. Same PR #23 branch; no merge, no force-push. This record supplements, not replaces, the existing Round1 final review or safety-blocked matrix.

## Shipped

Full-villa preview F6 now synchronizes practical sources and 23 unique fixture-emission materials, including north bedroom, B1, west, upper and exterior. Moon visibility, originally disabled sources, non-fixture materials and authored light strength/shadows are retained. Copies are scene-local, shared fixture instances remain batched. HUD displays ON/OFF and Low/Balanced. No architecture, route, collision, dynamic-door geometry, official gameplay entry or renderer defaults changed.

## Fresh execution

| Gate | Result | Scope |
| --- | --- | --- |
| Before fix, headless | 43 checks / 4 expected failures | Actual preview F6 mismatch |
| After fix, headless | 50 / 0 failures | Input/state, repeated cycles, two scenes, negative controls |
| Before fix, Forward+ | 49 / 4 expected failures | Same failure plus six saved viewports |
| After fix, Forward+ | 56 / 0 failures | Same fixed contract plus six saved viewports |
| Existing preview | 11 / 0 failures | Real Player/nav, five inspection anchors, F6/F7 |
| Existing visual quality | 8 / 0 failures | Scene-owned atlas/filter lifecycle, shadows |
| Existing exterior production | 507 / 0 failures; 92 traversals | All 46 original routes in both directions, real Player |
| New repeatable runner | exit0 | Practicals50, preview11, quality8 independently repeated |

**Teardown is not clean:** full exterior route run still reports two ObjectDB instances leaked at exit. Retained verbatim in `exterior-routes.log`; not fixed or hidden by this slice. No general leak-free claim.

## Real image review

Individually opened all 12 before/after captures (two fixed cameras × initial/OFF/restored × baseline/fix), plus the separate recovered upper-gallery baseline. Before: upper ceiling and courtyard lens remain luminous with practical lights OFF. After: both lens surfaces are dark with OFF; initial/restored light appearance is retained. This is targeted confirmation, not whole-villa art acceptance.

The actual Player flashlight and viewmodel are retained on **both** sides. The courtyard wall's round bright patch is the Player flashlight, NOT a practical-light regression. Camera positions/FOV are fixed; idle weapon pose and soft-shadow sampling vary, so no pixel-identical claim. Camera captures are not capsule-clearance tests. No extra inspection light was added.

Known ceiling-fixture shadow roughness remains visible in ON pictures. Not repaired by suppressing a shadow/light or marked accepted. No manual combat, AI tactics, audible audio, three-mission/restart/exit loop or target Windows RTX4060 performance acceptance. Rendering is CPU llvmpipe; audio is Dummy.

## Reproduce after sandbox reset

Keep checkout, tools and outputs in `/data`. Use normal authenticated checkout of this branch when available; the session used hash-verified file recovery, not a full Git clone.

Engine must report `4.7.2.stable.*`. The Linux executable used here is under `/data/tools/godot-4.7.2/`. Official download URL and local ZIP SHA256 are recorded in checkpoint01. GUI setup used Xvfb, Mesa Vulkan/DRI and X11 cursor/randr/inerama/xi/render/ext/fixes libraries. Blender was not needed for this code/material-state correction and was not installed.

```bash
bash tools/villa_takeover/run_slice.sh
bash tools/villa_takeover/run_slice.sh --routes
DISPLAY=:99 XDG_RUNTIME_DIR=/data/xdg LP_NUM_THREADS=2 \
  bash tools/villa_takeover/run_slice.sh --render
```

The runner requires completion markers as well as exit0, surfaces warnings and rejects error/FAIL lines. It does not install dependencies, push automatically, or perform human image review. `GODOT_BIN` and `VILLA_QA_OUTPUT` are overridable.

## Evidence recovery

The raw ZIP is stored as six ordered base64 text parts because the available authenticated write tool accepts text only. `evidence-index.json` contains per-part, archive and per-content SHA256. From this directory:

```bash
cat evidence/villa-evidence.zip.b64.part* | base64 --decode > /data/villa-takeover-evidence.zip
sha256sum /data/villa-takeover-evidence.zip
unzip -t /data/villa-takeover-evidence.zip
```

Expected ZIP SHA256: `99a34dbad0492160e6b7553d0d1cfe3d8369158e3a406f7308dd0c419483ad16`.

ZIP preserves 13 raw PNGs, both graphical logs, route logs, runner output, pre-fix preview source and sanitized recovered-file hash manifest. No signed download URL, token, credential or engine binary is committed. The 12 lighting comparison PNGs are all genuinely reviewed; the original historical 709-image archive was NOT recovered here.

## Remaining full-villa work

1. Continue the scoped room/portal visual review against actual production Player viewpoints; do not mass-promote the authorization-gated 480-row matrix.
2. Audit dynamic doors/navigation and sound interactions, then task-driven gameplay integration. Existing route traversals do not establish AI decisions, combat or mission acceptance.
3. Validate three mission/restart/exit loops, sound on a real backend and target-device rendering/performance. Investigate the retained teardown warning separately.

Push small recoverable code/test/evidence commits during execution. Existing source fixes and review boundaries are preserved; this first production slice does not claim the villa is finished.
