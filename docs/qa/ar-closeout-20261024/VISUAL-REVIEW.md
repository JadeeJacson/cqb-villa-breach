# Native image review (not Windows art sign-off)

Godot 4.7.2 / Compatibility / Mesa llvmpipe / 1280×800 / review lights, Dummy audio. Real imported AR glTF, V4 hands, shared optic shader and production pose pipeline; gameplay is a fixture. No claim about mission lighting or player ballistics.

## SQ01 review

Nine delivered poses reviewed in a labelled contact sheet: hip, ADS, reach, mag_out, draw, seat, charge, sprint, inspect. Long rail and stock are retained; left hand moves from foreend to detachable magazine and then rear charging handle; no missing stock/rail or gross arm stretch was apparent. ADS has a visible lens dot; a native pixel check records 18 red pixels in the full-resolution ADS frame. Full-stock camera presentation deliberately uses 0.40m eye relief; the optic is relatively small on screen and the stock occupies much of the lower frame. This is a calibration choice, not a Windows/consumer visual approval. Triangle-based near-plane and rotation-only IK tests provide separate structural evidence; contact-sheet inspection is not finger/mesh collision proof.

## SQ02 review

The same nine poses reviewed after SQ01. Thin-frame shared optic remains attached across the action poses; ADS full-resolution view was inspected separately and has 18 actual red pixels. Stock and iron assemblies are not hidden as a workaround. No gross new composition or missing-module problem was visible versus SQ01. The hands and magazine keep the same body-space poses; this does not establish exact finger collision/contact or hardware performance.

## No optic review

Nine corresponding iron-sight poses reviewed last. The embedded cosmetic optic is actually absent, while front/rear sights and receiver/handguard rail remain visible. ADS uses the iron-sight datum rather than the optic aperture; stock is retained. No obvious missing part or gross stretch was visible. Zero red pixels is expected for this mode. None of these screenshots proves third-person carry/drop behavior or precise hand/glove penetration avoidance.

## Render attempts

First offscreen render used the system audio driver and emitted an audio-device open error; not accepted as a clean render. A temporary render harness swapped attachments after initial layer setup, making the newly created optics invisible to the view camera. Fixed by the production AR view's transactional `select_optic` method (layer reapplication), covered by a negative/success suite. Final render used Dummy audio and that method: 27 frames, no engine errors and no IK failures. V-Sync unsupported warning from llvmpipe remains. No shader or exposure change was used to hide a missing dot. PNG hashes are recorded; scripts reproduce images, binary PNGs are not pushed through a text-file API.
