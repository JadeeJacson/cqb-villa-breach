# E-02 production effects

Official Godot 4.7.2, real Player/Enemy/HUD/Throwable scripts in a small physical fixture. No query or actor mocks.

- Baseline 16 checks / 10 failures: wall, door, floor flash/damage and covered near-miss suppression. Baseline log also exposed audio retirement warnings.
- Green 19 checks / 0 failures / 0 errors / 0 warnings. Three additional glass/low-cover checks were added after the original red run; these are not claimed as red-tested. Test shutdown now uses the existing AudioManager.request_quit protocol.
- Existing independent helper: 47 / 0, no errors/warnings.
- Preserved legacy radii, damage formulas, instigator scoring. Three body sample rays scale fragment damage; a single eye ray gates optical flash. Registered glass_fx is optical only, not a blanket exclusion of walls behind it.
- This is not full-villa, visual, performance, Windows or human-feel acceptance. Throw animation and full input chain are still pending.
