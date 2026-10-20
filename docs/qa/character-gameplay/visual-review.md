# Visual review · accepted code

Actual Godot 217-frame recording, 12fps. Ten keyframes opened individually at 1280×720; not a contact-sheet-only inspection. Checks: leg width, visible pose/state, hand/prop relationship, ground/body placement, clear silhouettes, readable non-overlapping HUD and no viewport overflow. This is an initial locomotion/art pass, not millimetre garment acceptance.

| Frame / time | State | Result / concrete observation |
|---|---|---|
| 0 / .8s | forward walk | PASS: narrow stance retained; hands and weapon remain together |
| 1 / 2.6s | run / stop | PASS: longer fore-aft stride, clear leg alternation |
| 2 / 4.4s | strafe left | PASS: visible lateral separation without body/ground offset |
| 3 / 6.2s | strafe right | PASS: mirrored side step, silhouettes clear |
| 4 / 8.0s | backward | PASS: reverse stepping frame, gun remains readable |
| 5 / 9.8s | diagonal | PASS: diagonal displacement with hips following bearing |
| 6 / 11.6s | crouch forward | PASS: lowered pelvis, bent knees and stable upper-body grip |
| 7 / 13.4s | crouch strafe | PASS: side step while maintaining crouched height |
| 8 / 15.2s | lean left | PASS: chest/gun lean while legs remain planted |
| 9 / 17.0s | crouch lean right | PASS: opposite torso lean at crouched height |

Desktop HTML 1440×900 and mobile390×844 were separately rendered and opened: no overlap or clipping, readable explanatory text, native video controls fit. Mobile video HUD is necessarily scaled; fullscreen control remains available. Deliberately no autoplay.

Earlier too-distant/dark captures and legacy glowing eye meshes were rejected and fixed, not selected as final evidence. Furnished-main graphic capture timed out and is explicitly not visually accepted here. Final movie is controlled production bodies, not autonomous main footage.
