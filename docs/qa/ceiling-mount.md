# Ceiling bulb seating

![Native GLB comparison, fixed studio lighting](ceiling-mount-preview.jpg)

The bare ceiling bulb and pendant used the upright orientation intended for a table lamp. Their glowing coils sat up inside the sockets; the pendant's ceiling cap was above the ceiling. Both hanging products now seat the screw end inside the socket and turn the envelope, filament and existing lamp together. The pendant cap sits below the ceiling. The shared bulb mesh has its glass neck meeting the metal base and consistent outward winding instead of an extra offset, redundant seam strip and collapsed pole faces. No change to lamp count, material ownership, startup effects, shadows or per-frame code.

Godot 4.7.2 headless: the real two factories at three cord lengths pass all 63 mount, orientation, light-center and mesh budget checks (27 failed on the parent). Bare/pendant totals are 689/953 triangles, down from 776/1078 and below their 900/1240 limits. The 20 lamp-startup checks still pass. These are isolated decorative fixture tests, not a Windows playtest. Side-by-side CPU render uses exported, switched-off GLBs and the same two fixtures, studio and camera in both panels.
