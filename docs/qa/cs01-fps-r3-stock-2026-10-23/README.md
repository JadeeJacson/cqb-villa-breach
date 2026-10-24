# CS01 Revision 3 — stock restoration

Full stock and hardware stay visible, no visibility switching, scaling or trimming.
CS01-only reload presentation moves farther forward/left with shoulder-node follow; original hip/ADS framing and FOV retained.

Actual Godot 4.7.2, Linux X11 Compatibility / llvmpipe; 1280x800, 75° camera, near .01m.
CS01 97/0; Stock 72/0 across V3/V4 × none/SQ01. Each stock pose case uses 61 samples but this is not 61 independent features.
Near-plane tests use actual stock triangles, ADS-centre ray tests actual triangles, stock assembly visibility and shoulder reset checked.
Old FPS State 218/0, Director 104/0, Pose 62/0, FX 76/0, HandAction 849/0, Hurt 54/0.

Visual QA: hip / ADS unchanged from inspected restore probe (PNG bytes identical); reach / magazine-out / draw / seat / charge individually inspected. Complete stock and buttpad now visible during reload, no naked receiver end.
11s 1280x800 30fps actual Director + V4 hands capture: 0 IK solver failures. Player/manager/ammo are fixtures, not full-level acceptance or a real-GPU benchmark.

Only CS01 view, dedicated test and documentation/evidence changed. No AK / shared hands / Director / PosePipeline / StateMachine / WeaponManager edits in this increment.
Main untouched; stacked Draft #70; full-level shooting/lifecycle/widescreen/GPU/hand-surface audit still pending.
