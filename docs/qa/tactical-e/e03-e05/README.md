# E-03..E-05 logic checkpoint (visual acceptance still WIP)

Godot official 4.7.2 real production components: effects 19/0, buddy lifecycle 18/0, vision contracts 25/0; no engine errors/warnings.

Buddy test bakes a real floor navmesh, waits for actual server synchronization, then measures physical movement and actual door opening. It does not certify cross-floor/full-villa traversal. Request IDs separate rejected requests from the currently executing command. New commands cancel old tasks; invalid/empty commands preserve old valid tasks; timeouts, missing door, unsafe hostage throw and downed/dead states explain failures. Follow/hold/sector are continuous orders, intentionally executing until superseded, not falsely marked completed. Cuff travel failures are remembered within one sweep.

Lamp evidence uses actual SpotLight origin/angle/range/energy, with solid-cover rays and registered optical glass. Passive NVG is not a world light. NVG settings and I binding persist/rebind; finite values are validated. PostFX adapts from a 16x16 world-only meter at 4Hz, excludes HUD/FP weapon from metering, and applies amplification to the already-composited world+weapon beneath legible HUD. Bright-light protection and flash recovery have bounded temporal gain.

The earlier attempt had instrumentation-only nav-voxel warnings, fixed by choosing whole voxel height/radius in the TEST mesh; no body collider was shrunk. A fixed five-frame readiness wait was also replaced with a bounded predicate wait.

UI regression 21/0 no warnings. Full-villa attempts were blocked by incomplete local restoration of data/levels JSON, not labeled gameplay regressions or passes; dependency restoration is underway. Graphical driver dependencies were installed, but rendered sensor/visual acceptance and throw actions are still pending. No Windows, 4060 or human-feel claims.
