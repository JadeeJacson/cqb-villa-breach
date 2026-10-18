# Round1 long-run handoff — INCOMPLETE, not acceptance

## Durable result

Production commit `e87c51bbb58361750ac5978e341103b3ccec0d28`; stronger tests/coverage commit `1fb35281a5b50d81918d9c6ff6fc7db1998fb59e`. This final documentation/index commit does not change production geometry or lighting again. Work branch `feat/villa-round1-closeout-20261016`, PR23 remains unmerged; no main-entry change. Local recovery is file-by-file, not a complete git clone.

- Corrected distant estate terrain to upward normals and proper night PBR; continuous valley below B1, 32 distant silhouettes, 8274 triangles, no new collision/nav/light and no playable expansion.
- Opal/emissive diffuser meshes no longer act as opaque cards; metal casters and authored source shadows retained. 17 compact sources use a selected .04m radius after controls. Living-lamp .04m experiment was rejected, not applied.
- Real floor-light off/pendant off and triangle-ray controls isolate living ceiling ring to physical lamp metal. Dining bar projection is also real. This explains the projections; it does not approve their final appearance.
- Kitchen crouch, dining reverse and upper landing successful replacement views individually opened. Arrival reverse remains unresolved: original intersects stair; perimeter view hides door behind stair; 120-degree close supplementary view still crops header/threshold and was rejected. No staircase/collision was hidden or reduced to make a screenshot pass.

## Capture coverage is NOT visual acceptance

448 canonical actual PNGs: 388 original views +60 normal-light open-door supplements. All 448 PNG hashes/dimensions verified,11 recorded production fingerprints match working files, one production-source variant. Full-scene Forward+,960x540,ambient.32,SSAO/glow on,4096 atlas,no inspection torch,software llvmpipe.

**33 review records cover only28 canonical images:15 visual-pass candidates,13 blocked;420 canonical images remain not individually reviewed.** Candidate is not matrix-passed. One canonical arrival reverse camera has stair collision. The combined304-frame process correctly exited1 for this failure despite saving all304 PNGs. Rejected and superseded captures remain in archives.

`canonical-capture-index.json` selects the three successful replacements only; original arrival reverse is retained as failed evidence rather than silently substituted by an inadequate view. `capture-summary.json` explicitly sets visual_review_complete=false and round1_accepted=false.

All448 canonical PNG hashes found in saved archive contents. ZIP CRCs and local file SHA256 checked. Four Notion archive pages reloaded to confirm attachment persistence; this is not a claim of a second remote-download hash verification. Repository carries indexes, archive SHA256, source, tests, findings and resume instructions, not the engine/cache/credentials or expiring signed URLs.

## Actual regression results

- Exterior507 checks/0 failures with92 continuous real Player route traversals; upper255/0 with28 traversals.
- Stair51/0; surface49/0; platform76/0; quality8/0; hardware98/0; portal14/0; detail23/0; bedding31/0; shadow22/0; previews11/0 and8/0; practical50/0.
- Site12/0. Luminaire initial78/0; strengthened actual imported metal caster coverage83/0,27 emitter meshes and4 actual metal casters. Synthetic negative controls retained.
- Independent mesh cases8/0 and3/0. Four existing Python suites6/0,6/0,6/0,12/0. New read-only capture-plan validator4/0 including missing-open,duplicate,missing-original negative controls. The earlier unintended388-only WIP plan was caught and corrected to448; not hidden.
- **13 ObjectDB instances leaked at exit in the final exterior regression. Root cause NOT fixed.** Dummy audio is not listening acceptance. A separate no-warning run is not a fix.

## Formal gate remains failed; no bypass

Original480-row CSV unchanged:388 visual blocked/92 historical physical passed. `inspection_matrix.py check` exit1 currently first rejects `route/b1.route.arrival_store/forward`: historical retest_status is narrative text rather than exact `passed`. This is additional to388 unresolved visual rows, not evidence that physical traversal failed. No assertion, schema identity, threshold or CSV row was relaxed. Historical safety-blocked writeback is not bypassed through another tool or a second-round label.

## Remaining first-round work

1. Diagnose/refine courtyard under-bench grain and master-bath mirror shadow teeth with genuine controls; do not turn off opaque housings, whole-scene shadows, or remove physical guards to hide defects.
2. Resolve the arrival-side reverse door evidence in the constrained stair/door recess; retain failed/partial views honestly.
3. Individually inspect remaining420 canonical frames, retarget or repair genuine defects, recapture affected views with new source fingerprints. Existing candidates are not a shortcut to bulk acceptance.
4. Only after evidence is sufficient and the blocked writeback has explicit authorization: normalize historical physical retest bookkeeping without changing its scope; write back exact accepted visual rows; rerun original480-row gate. Do not mass-promote rows.
5. First round remains INCOMPLETE until these are done. Active AI/combat, dynamic navigation/doors/audio,3 complete game loops,Windows GPU/performance and actual listening remain unaccepted later work.

## Recovery

Use latest PR23 branch HEAD, not checkpoint01 (which contained rejected prototype material). All working data was under `/data`. Download immutable archive attachments via the owning user's Notion access and verify SHA256 against archive-index.json; never put expiring download URLs or tokens in Git. Restore raw paths described by canonical index (combined packs have flat filenames, original packs include capture paths). Do not overwrite newer source with an old recovery snapshot.

Re-run `python3 tools/villa_m1/verify_round1_capture_plan.py`; original matrix gate is intentionally not green. Run Godot4.7.2 scenes from `tests/villa_round1`, `tests/villa_exterior`, `tests/villa_upper` as recorded in regression logs. For new normal captures use `scenes/dev/capture_villa_round1_fast.tscn`, with `ROUND1_DETAIL_CONFIG`, `ROUND1_ART_OUTPUT`, `ROUND1_COMMIT`. Capture journal is flushed after each image; no capture tool writes acceptance status.
