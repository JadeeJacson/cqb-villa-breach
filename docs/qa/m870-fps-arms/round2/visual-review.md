# Round 2 visual review

- skin-pinch/ads: actual shader compiles and sleeve renders, radial forearm profile fuller than LBS baseline. Dark elbow crease remains; DQ is not a complete fix for source topology/skin folds. Optical center unchanged. WIP.

- skin-pinch/shell-port: source red/brass hull remains visible at port; pad-based pinch closes thumb/index instead of floating shell between metacarpals. DQ removes largest collapsed cuff bulge, but cuff/receiver skin contact still requires surface audit and finger polish.

- skin-pinch/throw: FAIL held prop staging: shared flash silhouette now exists but lies across wrist, appears oversized/white and fingers do not grip it. Need palm-aligned socket and hold pose before accepting.

- prop2/throw: palm-aligned long axis now readable, but flash is too close/large and coating clips white under room lighting. Reject final staging; move throw hand forward and use a matte held-presentation coating without changing world materials.

- prop3/throw: forward hand trajectory reduces prop screen size; fingers partly wrap but prop still clips white and masks receiver. Not accepted as finished material/hold; need inspect exposure and actual material parameters, not keep darkening blindly.

- final/throw: right hand and shared flash silhouette remain in frame, now clear of optic/receiver. Casing loses coating detail in current near flashlight illumination; grip/prop skin contact and close-light response remain WIP, not final material acceptance.

- final/hip: complete gun and shoulder caps outside frame; source grip retained. Sleeve profile stable but right fingers/stock contact not skin-audited.

- final/ads: red dot remains centered and DQ sleeve is full-volume; elbow dark crease remains visible, final cloth art not accepted.

- final/shell-draw: compact thumb/index pinch now visibly supports red/brass shell rather than open claw. Other fingers and cuff remain source-quality/coarse; pad-center numerical gap is not a skin-surface clearance certificate.

- final/shell-port: left hand follows rolled receiver with visible shell, volume-preserving cuff avoids former severe collapse. Precise shell/port and glove intersections remain to be surface-audited.

- final/inspect: support hand now retains its grip instead of deliberately opening; receiver/stock presentation readable. Source fingertips still protrude above forend, so this is not a final hand-surface fit certificate.

- final/pump-rear: ADS held during recoil/pump, support follows forend and sleeve volume stays stable. Elbow crease persists; screenshot is not full event-timing proof (covered by runtime tests).

- final/interact: open palm clear, DQ forearm removes prior severe pinched ribbon silhouette. Generic push only; target-specific door/cuff/rescue choreography still not implemented.

- final/melee: sampled during the new windup/strike ramp before 0.30s hit, arms stay attached and source projectile remains in background. Actual damage timing/cancel verified using collision target; this frame is not a peak-hit contact pose.

- final/sprint: low-ready yaw/lower preserved, partial hands at bottom, no shoulder cut caps in frame. All ten final canonical keyframes inspected individually; this does not mean all 330 sequence frames or hardware performance were visually accepted.

Visual QA scope / 1024×768 ADS: WIP — actual scope ring centered over target, both arms/gun remain in frame with caps outside. Left elbow dark crease remains visible; this is one inspected scope state, not all scope actions.

Visual QA evidence desktop1120/full-page: pass layout — video and two-column eleven-frame gallery fit page, captions separated, no clipping/overlap. Actual media, clear WIP and failed-regression disclosure; initial native video loading indicator observed, playback still to verify separately.

Visual QA evidence mobile390 first attempt: fail — lazy scope image absent in full-page capture although text fits. Removed lazy loading so all eleven screenshots render deterministically; recapture required.

Visual QA evidence mobile390 v2: pass layout — all eleven actual screenshots now visible including final scope, readable wrapped captions and disclosures, no overlap/horizontal overflow. Single-column spacing retained.

Visual QA evidence desktop1120 v2: pass layout — all eleven frames and native22s video controls visible, no loading spinner, no overlap/overflow. Responsive HTML QA is separate from game art acceptance; no full interactive video-playback claim.
