# Character tactical actions P4 — execution plan

Base: `feat/character-polish-p0-p3-20261021` at `c751bf5eb0da5595dd9cafbe1927c985c1d7d29d`.
Branch: `feat/character-tactical-p4-20261021`.

This branch continues the character-action line after the frozen P0–P3 checkpoint. It is stacked on PR #44; it does not merge PR #29, character-remodel work, or unrelated FPS changes. No automatic merge.

## Recovered baseline

- Character regression: 12 suites / 854 assertions / 0 failures.
- Dedicated P0–P3 contact/transition gates: 5 suites / 108 assertions / 0 failures.
- Legacy verify: 804 / 0 twice after the same-frame native-hitbox synchronization and quiet-fixture timer correction.
- Formal villa independent run: 11 / 11 gates, 626 assertions, three won mission cycles.
- The earlier repeat that stuck at the basement entrance remains archived as a real red run; it is not overwritten or reclassified.
- Prior visual pickup and bound-movement captures still require a clean final media index; numerical gates are not a visual-quality substitute.

## P4 scope — tactical action expansion

### A. Door/threshold movement

- Character-side door approach, short threshold step, shoulder/rifle clearance, and exit from the doorway.
- Preserve existing physical door ownership, navigation, collision, side-lock and sweep behavior.
- No root teleport, collision-mask bypass, bone stretch, or animation-driven door rotation.

### B. Retreat/yield actions

- Supported back-step/side-step when another actor or a moving door occupies the path.
- Keep feet planted through the first transfer, preserve capsule authority, and return to the requested locomotion state without a pose snap.
- Do not rewrite tactical routing or use the action layer to hide path failures.

### C. Suppression/contact reaction

- Short bounded upper-body flinch and weapon compression for near impacts/contact pressure.
- Root motion and legs stay under the gameplay motor; reaction must decay and remain interruptible by death, surrender, cuff, pickup and role transitions.
- No random aim displacement that changes damage rules.

### D. Role coverage

- Enemy, Buddy, Hostage, and furnished-villa subclasses use the same transition contract.
- Armed/unarmed, standing/crouched/bound, aim/lean, door approach, pickup and interruption combinations.
- One skeleton writer at a time; rule state, weapon ownership and protection state remain authoritative.

## Acceptance gates

1. Add isolated failing fixtures before each production fix; preserve raw red and green logs.
2. Continuous frame checks: finite transforms, bounded pelvis/head/weapon displacement, planted-foot/support continuity, no duplicate weapon, no leaked claim or action token.
3. Real collision/navigation fixtures for doors, walls, stairs and nearby actors; no purely numeric pose-only substitutes.
4. Re-run frozen P0–P3 854 + 108 gates without threshold relaxation.
5. Run legacy verify twice and formal furnished-villa 11 gates with three actual mission cycles after source freeze.
6. Record front/profile/oblique continuous real-engine samples for every accepted action; archive rejected takes separately and never present them as delivery media.
7. Linux software rendering is not Windows/RTX performance certification. Target-hardware frame time remains a later gate.

## First slice

Start with door/threshold approach and supported retreat because they exercise the existing basement-door red point without changing the automated operator, map collision, or tactical routing. Freeze a reproducible real-collision fixture, then implement the smallest character-layer transition needed. P4 is not accepted until fresh evidence is committed.
