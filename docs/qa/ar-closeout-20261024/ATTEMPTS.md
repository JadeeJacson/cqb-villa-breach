# Attempts and failure accounting

1. Original asset test: inferred Variant type parse error; explicitly typed Node3D. A subsequent atomic-swap failure exposed stale fixture loader blob 764ba173, not current main. Resynced unchanged main blob 64c100cb; asset 364/0.
2. First AR FPS 97/0 and stock 72/0 with initial timing; introduced own 2.15s tac / 2.60s empty profile, reran 97/0 and 72/0.
3. Multislot fixture erroneously used id `ar`; current production dispatch correctly did not recognize it. Changed fixture identity to actual `ar_longrail`; same assertions 15/0. No production fallback or assertion removal.
4. FPS hand suite initially failed 849/3 with missing AK interface in partial snapshot. Downloaded unchanged main AK dependency and cold-imported; same suite 849/0.
5. Optics test: explicitly typed dynamic Node3D; later detected uncompleted DRAW pose in test fixture. Complete draw then set view root identity for local-aperture unit test (whole pipeline ADS is separately tested by FPS suite). Retained same aperture/ray checks; optics 1332/0. Per-mesh layer checks account for many of these checks, not 1332 independent gameplay scenarios.
6. Initial native graphics capture had unavailable audio device. Repeated with Dummy audio. Harness-swapped optics needed view layer reapplication; introduced and tested AR select_optic API. Clean final render: 27 frames, no engine errors or IK failures; V-Sync warning remains.
7. First clean dependency repro failed import because manifest accidentally included generated intermediate whole.gltf without its .bin. Excluded non-checked-in intermediate, not a shipped module; fresh repro2 imported and completed all 12 suites with unchanged error scanner.
8. Complete repository compile/UI/verify/ops/buddy and Windows/GPU gates NOT run. None of the failures above counts as a complete-game baseline result.

Final raw logs and exact commands: result.json / *.log. Every suite requires exit 0, completion marker and no SCRIPT ERROR/ERROR; a timed-out or uncompleted run cannot pass.
