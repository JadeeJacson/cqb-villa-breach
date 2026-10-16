# Skeleton V3 · Stage 1 results (items 1 + 2)

Branch `feat/character-skeleton-v3-stage1-20261016` · candidate `assets/characters/v2_twist_channels` · gates frozen in `stage1-gates.json` (not relaxed).

## Verdict
- **Animation gates: 3 open failures** — `wrist.R` 40–41° in aim_idle / crouch_ready / crouch_walk (limit 25°). Kept on purpose: any lowerarm02 roll there pushes the right cuff/sleeve into the shouldered stock (runs 2–4 below). Needs a stance/stock change in a later stage, not a relaxed gate.
- Everything else passes: left wrist 152–174° → 3–16°; segments ≤ 90°; hand world delta ≤ 0.0045 mm / 0°; all 21 required channels present in all 9 clips; spine max share 0.30; head share 0.35; kneel clavicle 16.5°; metacarpal3/4 arch 5–9° in grip clips.
- Weapon clearance (448 samples): baseline 0 failures, **candidate 0 failures**, min stock–cloth clearance 35.3 mm (baseline 34.8 mm).
- Godot 4.7.2 clean project (candidate copied over a scratch `assets/characters/v2`): **59 checks, 0 failures, 0 engine errors, 0 warnings**; negative fixtures missing_module / missing_clip / mismatched_bind all rejected (`godot-candidate/`).
- Delivery cap: primary module 878 042 B ≤ 880 000 B (had to keep breathing/scan variation off — see below).

## Twist table (max |axial twist| per clip, degrees)
| clip | wrist.L base → new | lowerarm01.L / 02.L | wrist.R base → new | lowerarm01.R / 02.R | hand delta |
|---|---|---|---|---|---|
| aim_idle | 160 → **9** | 49 / 78 | 39 → **40** | 64 / 4 | 0.0009 mm / 0.00° |
| crouch_ready | 174 → **9** | 52 / 82 | 38 → **41** | 75 / 4 | 0.0005 mm / 0.00° |
| crouch_walk | 174 → **9** | 52 / 82 | 38 → **41** | 75 / 4 | 0.0005 mm / 0.00° |
| cuffed_idle | 146 → **11** | 32 / 50 | 146 → **11** | 32 / 50 | 0.0008 mm / 0.00° |
| finger_articulation | 43 → **2** | 8 / 13 | 43 → **2** | 8 / 13 | 0.0039 mm / 0.00° |
| kneel_hands_up | 28 → **2** | 4 / 7 | 28 → **2** | 4 / 7 | 0.0010 mm / 0.00° |
| look_scan | 152 → **10** | 46 / 73 | 56 → **18** | 22 / 38 | 0.0006 mm / 0.00° |
| ready_idle | 152 → **10** | 46 / 73 | 56 → **18** | 22 / 38 | 0.0006 mm / 0.00° |
| walk_ready | 152 → **10** | 46 / 73 | 56 → **18** | 22 / 38 | 0.0007 mm / 0.00° |

## Run history (failures kept, not hidden)
1. Unsigned 35/55/10 split of wrist twist only → lowerarm02.L 95–102°, lowerarm01.R 101° (`stage1-analysis-run1.json`). Fixed by splitting the **signed forearm total** (lowerarm01+lowerarm02+wrist).
2. Lean spread over spine05–01 + right clavicle protraction 6° → 205/448 clearance failures (`weapon-clearance-run2-failed.json`). Diagnosis: right lowerarm02/wrist sleeve + cuff faces hit the stock.
3. Lean on spine03–01 only + right clavicle slight retraction → 448/448 failures (`weapon-clearance-run3-failed.json`); again the right forearm roll.
4. Right arm: only excess above 22° moved, ready/walk/look pass, aim still 3–4 overlapping faces with 17° roll → right aim/crouch keep V2 wrist twist. Final: 0/448.

## Size-cap trade-offs
The 880 KB text-module cap (unchanged) forced: no breathing on spine/girdle, look_scan stays on neck02 only, metacarpal arch static in finger_articulation, kneel lean 3° (shares tracks with finger_articulation), clavicle/neck targets in local space so identical values share glTF accessors.

## Visual review (preliminary)
Workbench 4-view close-ups of both forearms for aim_idle / ready_idle / kneel_hands_up / cuffed_idle were rendered (baseline vs candidate) in the sandbox. Left forearm: the V2 "candy-wrapper" pinch at the sleeve cuff in aim/cuffed is visibly reduced. Camera framing was partly occluded by the rifle/carrier, so this is **not** a full visual acceptance; a proper turntable review is still open. (PNG sheets are not committed: the MCP push path is text-only.)

## Not done in this stage
Full visual acceptance; plan items 3–6 untouched; production loaders still use `assets/characters/v2`.
