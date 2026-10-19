# Villa takeover — recovery checkpoint 01

2026-10-18. Scope: continue full villa production on PR #23 branch `feat/villa-round1-closeout-20261016`. Do not auto-merge WIP into main or alter the safety-blocked Round1 matrix. Old stair/platform/hardware fixes are already present; do not redo them.

## Recovered execution

- Source snapshot: `ff27a3021c80fe4e0a04a15f550d10702a8aaa5f`. File-by-file recovery, **not a full clone**; recovered files checked against Git blob hashes. Relevant villa assets, production scripts, scenes, level data and test dependencies restored under `/data/cqb-villa-breach`.
- Official Linux binary reports `4.7.2.stable.official.ed1daf0bf`. Download ZIP SHA256: `cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4` (local fingerprint, not an independently checked vendor signature).
- Actual Forward+ Vulkan execution on Xvfb with llvmpipe LLVM15. **Software rendering, not Windows RTX4060 performance acceptance**. Dummy audio means no listening acceptance.
- Existing `capture_villa_detail.tscn`, `villa_round1_postrepair_views.json`, view `final--region--villa.upper_gallery--stand`: 1 capture, 0 failures. PNG genuinely opened and inspected. Scene includes console, books/vase, framed prints, tiled floor and warm wall lights. This is recovery evidence, not whole-villa art signoff.
- Normal environment: ambient .32, SSAO/glow enabled, atlas4096; no inspection torch. No production source changed at this checkpoint.

## Next production slice

Reproduce and correct any practical-light state mismatch in the full-villa preview (real light, emissive lens and ambient state), with an explicit failing regression before the fix. Preserve moon sources, authored intensity/shadow settings, geometry, doors, nav and official main entry. Do not infer any untested behavior as passed.

## Durability

Keep tools, sources, payloads and logs in `/data`. Push small recoverable commits during execution; the sandbox may reset around 90 minutes. No force-push or rewritten history. Previous Notion evidence-recovery links were inaccessible; do not claim their archives were recovered. Current checkpoint is independent of those archives.
