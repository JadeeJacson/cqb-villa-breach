# Frozen source 83f0e8 — NOT full acceptance

Production commit: 83f0e8e92a94336fe6f131bb87806e35427a1f7c. The `final` runner directory means the frozen-source attempt, NOT an all-green release.

## Full regression: 17/18 suites passed

All eighteen default suites ran to completion. Import also passed. No engine errors in any suite. Foundation reports one ObjectDB exit warning; do not describe this as warning-free.

The main legacy `verify` suite failed: **737 assertions, 3 failures, exit 3**, below the required 802 assertion coverage. The failures are (1) grenade opportunity timer 0.00 instead of 0.33 seconds, (2) arrest fixture still HESITATE at its 150-frame deadline, and (3) the resulting step-9 timeout. Later assertions did not run; no waiver, relaxed threshold, or all-green claim.

The same run passed Buddy **72/0**, intimidation **10/0 with zero engine errors**, Ops **230/0**, and the remaining fourteen suites. This specifically closes the previously reproduced recycled-prop errors in intimidation and obsolete instant-pickup Buddy fixture, but not the full legacy acceptance gate.

## Diagnostic attempt — not release evidence

`verify_diagnostic.gd/.tscn` are an independent instrumentation scene, archived here rather than shipped as tests. This diagnostic ran alongside the tail of the intimidation suite and used a different harness scene/node path, so it is NOT a performance or deterministic baseline comparison. It completed 803 assertions with 7 failures and did not reproduce the arrest deadline failure. It did reproduce the grenade timer failure: chosen probe and Player were only **2.05m** apart (state SURRENDER), outside the production grenade minimum range. This confirms that the timer fixture did not establish its stated in-range precondition. Other diagnostic failures remain raw evidence, not dismissed as fixed.

The arrest failure remains unresolved/non-reproduced here. Do not infer a product fix from this diagnostic, and do not disable either assertion. Continue with state/timer snapshots under the original harness before any repair.

Stage 2 character, physical navigation, formal-villa gates and movie have separate frozen-source results; they cannot make this failed full regression green.

Reproduce full gate with Godot 4.7.2 stable:

```sh
python tests/run_regression.py --godot /path/to/godot --output /outside/project/new-empty-output
```

`auto` selects legacy geometry only for the four geometry-dependent legacy fixtures; all other gates use formal/runtime. Source hashes and per-log hashes are preserved in JSON.
