# Stage 7 — phase 1/2 staged results

## Source and scope

Production source frozen at **83f0e8e92a94336fe6f131bb87806e35427a1f7c**. Later commits contain reports, evidence and test-runner fixes only. `frozen-source.json` lists every production GDScript SHA-256. All hashes were checked again at archive time and match. Draft PR #37 remains stacked on PR #36; no merge or rebase.

## Stage 2 implemented and targeted gates passed

Real surrender rifle → observe → supported rise → native navigation/body approach → settle → kneel/hinge → actual wrist contact → claim/freeze original rigidbody → lift → support grip → stand → ready → native combat handoff. No body teleport or gun duplication. Protected/unarmed throughout the pickup; firing only after completion. Cuff, damage, death, claim loss, missing/moved/recycled prop, unreachable path and blocked ray abort safely.

The reproducible 12-suite character runner passes **853 checks**, including 631 established character checks, 47 physical pickup checks, 109 foundation checks and 66 compile probes. Its real randomized-toss sample also completes with state 3 and empty abort reason; that sample has no synthetic assertion total. Original parser attempt is retained as red: a completion-line anchor accidentally required the marker to be the last log line and rejected the following ObjectDB warning. The parser-only fix has five unit cases, followed by a fresh end-to-end 12/12 passing run. No production source changed; no assertion threshold relaxed. Warning counts remain recorded: stage6_feedback, foundation and real_toss each report one ObjectDB warning line. NOT warning-free.

Actual GL movie completes all phases, grabs at 10.567s and reaches final combat handoff at 13.467s. Wrist contact residual in that sample is under 0.001mm; this numerical wrist/prop-frame distance is NOT a visual-quality score. Source and contact checks do not replace artistic review. Actual continuous 18.083s MP4 plus verified restoration script are in `../evidence/`.

## Stage 1 formal/runtime gates passed, legacy full gate not yet closed

Formal furnished-villa runner: **11/11 suites, 626 checks, zero failures/engine errors/warnings**. Includes all 462 bidirectional route checks and three real Player/AI mission cycles, each won with 3 evidence items. No player-root teleports during operation; positive route fixture allows ordinary F-key door interactions. The separate blind wrong-leaf blocked counterexample still passes. This is offline fixed-step controlled-input acceptance, NOT target-hardware performance and not the same scene as the pickup movie.

Actual legacy mall nav-commit gate: **17/17**, same geometry/stairs/original strict tolerances. The full default runner earlier passed 17/18 suites, including Buddy 72/0 and intimidation 10/0 without recycled-reference engine errors; main legacy verify remained **737 checks / 3 failures** and missed coverage. Raw full failure and independent diagnostic are retained in `../frozen-83f0e8/`. This does not become green because the formal and character gates passed.

The diagnostic established an actual invalid grenade-timer precondition: first non-rusher was only 2.05m from Player, outside the throw band. A minimal fixture repair chooses a real in-range candidate, asserts that precondition and snapshots/restores the windup timer. It does not change product logic, timer thresholds, routes or actor positions. The original-harness verify-only rerun completed **804 checks / 3 failures**, exit 3, zero engine errors/warnings. The new throw-range precondition and original 0.30–0.40s timer check both pass. Arrest/HESITATE also passes in this run, so the earlier deadline failure is not reproduced, NOT proven root-caused/fixed. The remaining three failures are actual ray misses in the damage-platform fixture: aim-pose torso damage is 0 instead of 27, IR-40 reports no surrender event, and the ordinary AR control also deals 0. The aim ray first hits level geometry at 10.48m rather than the actor. These are NOT accepted as successful less-lethal shots, and no tests were disabled or loosened. Investigate native pose/hitbox/physics-server synchronization and fixture action-state reuse before declaring phase 1 closed. This rerun is not an all-18 second run and does not erase the earlier 737/3 or diagnostic 803/7 failures.

## Reproduce (new output directories outside project)

```sh
python tests/run_regression.py --godot /path/to/godot --output /outside/project/full
python tests/run_character_pickup.py --godot /path/to/godot --output /outside/project/character
python tests/run_villa_round2.py --godot /path/to/godot --output /outside/project/formal
python -m unittest discover -s tests -p 'test_*profiles.py'
python -m unittest discover -s tests -p 'test_character_pickup_report.py'
```

Godot 4.7.2 stable required. All results retain exit code, completion markers, engine errors, warnings, timing and SHA-256. Do not sum overlapping assertion suites as unique product coverage. Residual work: original legacy gate closure, exit ObjectDB cleanup, user review of the functional pickup animation, and target-hardware/long-session performance. No phase-3 expansion or autonomous betrayal balance change is included.
