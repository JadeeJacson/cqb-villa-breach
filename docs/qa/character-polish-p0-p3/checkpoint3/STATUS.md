# Checkpoint 3 — dedicated environment and role matrix green

Corrected native rig crouched bool type after the intermediate checkpoint. Production compile probe 66/0, zero engine errors/warnings.

P2 support validation now uses the actual oriented collider center, extents and support-plane separation. Valid rolled weapons whose authored wrist/barrel NODE origin lies below the floor are not falsely rejected. Same 41 environment assertions now 41/0: all eight real PhysicsServer landings recovered through original rifle contact, airborne/high/buried rejected without ownership, slope normal rotates support boot, low step and wall sides complete, narrow obstruction safely rejects. No tolerance relaxation or root teleport.

P3 27/0: real Enemy, Buddy, furnished-villa Enemy/Buddy subclasses and rescued Hostage. Hostage worst switch displacement falls from 0.3546 to 0.0740m/frame; four armed roles <=0.0882m/frame. Standing-bound uses continuous native idle/locomotion and bound hands, blocks inappropriate aim/crouch/lean. Rule state remains authoritative; protected surrender/cuff and death interrupt checked.

The former near-pickup integration fixture lacked a world floor and placed an arbitrarily rolled gun origin at 0.1m. It now has actual collision ground and waits for actual rigid-body settling; all original 36 assertions preserved, 36/0. Original source red/progress logs remain archived.

Full affected suites, formal mission cycles, fresh final visual review and remaining legacy avoidance failure are still required. Draft only, no auto merge.
