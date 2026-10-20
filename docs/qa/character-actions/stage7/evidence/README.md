# Actual engine pickup recording

Run `python restore_video.py` to restore the 18.083-second MP4 and verify its byte count and SHA-256. The JSON representation is used because the repository write connection accepts text files only.

Real production Enemy, skinned character, discarded physical rifle, NavigationAgent3D and CharacterBody3D motor. Controlled inputs, NOT an autonomous mission playthrough. Physics 60Hz; offline movie sampling 12fps at 960×640 with Godot 4.7.2 GL compatibility on software rendering. Do not treat the recording speed as target-hardware performance.

Production source is frozen at 83f0e8; later changes are reports/test harness only. `recording.log` records every phase and native wrist contact error. The action finishes at 13.467 seconds; the movie continues through stable ready/aim. Both fixed-step headless run and actual rendered movie complete at COMBAT state 3 with no abort reason.

The user-facing GIF is a continuous 15-second excerpt from this same recording (0.5–15.5s), with a fixed local crop enlarged and the original status strip retained. No splicing, synthesized motion, body/gun teleport, or speedup. The session-only contact sheet indexes original uncropped frames; it is not committed here and is not a replacement for the continuous movie.

Visual inspection covers ready, toss, surrender, observe, rise, physical walk, kneel/reach/contact, lift/support, stand and final aim. This is a functional animation build for user review, not a claim of final artistic sign-off or exhaustive animation/geometry coverage.
