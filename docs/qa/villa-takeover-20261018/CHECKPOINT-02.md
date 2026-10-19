# Villa takeover — practical-light synchronization

## Defect and fix

The actual exterior/full-villa preview F6 called the living-wing helper, which only switched `VL_Practical` from its original material map. B1, west, upper procedural fixture lenses, north-bedroom material copy and exterior diffusers were not all controlled. Light visibility could be OFF while lenses still emitted.

Added a preview-owned controller bound once to the constructed sample. It snapshots practical light visibility, clones recognized fixture materials locally (imported `VL_Practical` and initially emitting materials in the four authored fixture groups), preserves per-material sharing and controls all 23 unique current fixture emitters. Moon sources, non-fixture emissives, originally hidden/disabled fixtures, authored light strength/shadows and emission strength are preserved. Repeated OFF/ON cycles and concurrent scenes are covered. HUD now shows practical ON/OFF and current quality.

No builder dependency hashes, geometry, collider, route, door, main entry or global renderer settings changed. This is a full-villa preview fix, **not integration of the villa into the official gameplay entry**.

## Executed tests — Godot 4.7.2

- Before production fix: same switch regression 43 checks / 4 failures (expected red). See `practicals-red.log`.
- After fix, including seven additional focused negative/isolation contracts: 50 checks / 0 failures. See `practicals-green.log`.
- Existing real preview/input/navigation test: 11 / 0.
- Existing atlas/filter lifecycle and shadow test: 8 / 0.
- Test development caught a float32-versus-float64 exact `.4` comparison in a new assertion; corrected to `is_equal_approx`, with no production workaround.
- Render comparisons and full exterior route regression are in progress; not claimed passed at this checkpoint.

Headless results establish state/input contracts, not visual quality, sound, combat, mission loops or target GPU performance. The original safety-blocked Round1 matrix is unchanged. `production-slice-sha256.json` fingerprints the exact code and test files at this checkpoint.

## Resume

Use PR #23 branch, continue real before/after image review and targeted villa production. Keep all durable working data under `/data` and incrementally push; no force-push. Sandbox contains a verified partial source recovery, not a Git clone or the complete historical evidence archive. See checkpoint01 for environment and source snapshot.
