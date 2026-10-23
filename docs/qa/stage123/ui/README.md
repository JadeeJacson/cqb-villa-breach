# P12 — full-checkout UI audit repair

Official Godot 4.7.2 Linux, complete private repository and imported assets.
`tests/run_regression.py --suites ui --no-import` (external isolated profile).

- Before: 21 assertions / 0 failed, **1 SCRIPT ERROR**. Gate correctly failed.
- After: 22 assertions / 0 failed, **0 engine errors, 0 warnings**, exit 0.
- Root cause: audit traversed a Timer and read nonexistent `visible`.
- Fix: only CanvasItem/CanvasLayer/Node3D gate their subtree on visibility;
  ordinary Nodes remain traversable. Added a visible label through a plain Node,
  a Timer and hidden overflowing subtree to guard against regressions.
- Full authenticated Git checkout succeeded; the former missing-assets blocker
  is resolved. This does not by itself close verify/ops/buddy or all three phases.
- Logs are real engine output; no generated simulation substituted for execution.
