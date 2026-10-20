> Historical checkpoint. Current handoff and unresolved acceptance gate: [STATUS.md](STATUS.md).

# Phase 1 — regression checkpoint, not yet accepted

- Automatic legacy-vs-runtime profiles submitted in `f11e918` (5 unit tests pass).
- Frozen accepted character gates: **631 checks, 0 failures**; original thresholds.
- All default 18 suites have completed. Initial failures: two missing local
  dependencies restored exactly from baseline, plus one preaim classification.
- The preaim fixture now categorizes mobile patrol/rush before stationary loose
  sentries; fixed-yaw thresholds remain unchanged. The corrected preaim check
  passes, but the loaded rerun exposed **17 mall-navigation failures** (initial
  run had passed those checks). Isolation rerun is required; do not erase red.
- Preview return-to-menu exposed a genuine stale `Effects.level_root` reference.
  Three builder guards and explicit preview teardown repair it. Real menu /
  preview / return / reentry now **21/0**, compile **66/0**, engine errors 0.
- Restored m0 traversal **94/0** (6 actual Player and 12 actual AI traversals).
- Formal runtime-villa 11-gate run is in progress; full routes currently has a
  real Player `service.side_to_kitchen.reverse` failure. No route tolerance is
  weakened, no map geometry silently replaced by the legacy fixture.

Raw failing/passing logs, report hashes and source fingerprints are in `phase1/`.
This is a staged diagnostic checkpoint, not full-project green, human gameplay
acceptance, or hardware performance sign-off. PR remains Draft.
