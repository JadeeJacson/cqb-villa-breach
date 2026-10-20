# Phase 1 — frozen baseline / regression profiles (in progress)

Frozen production baseline: `ae3ce4ab1eb54f69bf864b6e2e6639eef8dd68cc`.
Accepted Stage 6 motion remains unchanged while the independent snapshot runs.

- Regression runner defaults to explicit per-suite profiles: `verify`, `ops`,
  `buddy`, `intimidation` use their historical geometry fixture; current-map
  gates use the shipped runtime villa. No production map selection changed.
- `--villa-mode auto|legacy|runtime` makes overrides visible in reports;
  `--legacy-villa` remains a compatible explicit override.
- Five profile/report unit tests pass. Assertion thresholds are not relaxed.
- Full default 18-suite regression is still running. Initial local checkout
  lacked `assets/environment/m0/room_stair.gltf` and the furnished preview
  scene/script. Restored exact files from the frozen commit; preserve initial
  failure logs and rerun affected suites after asset import.
- The formal current-map 11-gate test sources were also restored locally from
  the same commit, not replaced with legacy fixtures.

This is a progress checkpoint, **not** a full-green claim, human gameplay
acceptance, or target-hardware performance sign-off. PR stays Draft.
