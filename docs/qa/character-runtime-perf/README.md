# Character runtime QA evidence

- `red-solver-*`: unchanged original solver; geometry matches, 81 expected barrier-budget failures (240 full refreshes for 80 solves).
- `green-solver-*`, `components-first-*`: intermediate scalar implementation only; superseded. Do not treat these as the final solver measurement.
- `discarded-scalar-benchmark.log`: scalar implementation was slower despite passing geometry/barrier checks; rejected.
- `native-lazy-green-*`: corrected native dirty-chain implementation.
- `final-components-1-*`, `final-components-2-*`: intermediate final-component checks; their benchmark used barrier-counter increments and is superseded for timing.
- `final-pristine-1-*`, `final-pristine-2-*`: final two runs; each 1337 solver + 967 component checks, no failures. Benchmark runs pristine source, not counter-instrumented code, in a fresh process. SHA256 manifests include copied modules and test scripts. CPU-only synthetic, not FPS.
- `adapter-syntax-fixture-*`: dependency-stand-in parser fixture. Initial failure was the fixture missing `Effects.PROP_LIFE`, not hidden; later fixture corrected. No full production import or production actor test is claimed.
- `.gd.uid` files belong only to the eight new scripts; existing production UIDs were not replaced.

Run `tools/run_character_perf_checks.py --godot /path/to/4.7.2 --output /outside/project/qa --benchmark` to reproduce native isolated checks with exact source hashes. Its temporary project copies the source, instruments explicit barrier counts only, and rejects engine errors/missing markers/failing assertions.

Full-checkout integration/production/ragdoll/rendered Windows gameplay remains **NOT RUN**. See `docs/CHARACTER-RUNTIME-PERF-2026-10-23.md` for outstanding gates, flags, and rollback. Earlier failed/intermediate evidence is intentionally retained.
