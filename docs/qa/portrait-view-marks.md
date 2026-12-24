# Portrait gallery: remember a camera angle

To compare two poses or lighting choices from the same angle, press **F3** or **记住** in the camera panel. Orbit or zoom freely; **F4** or **返回** reapplies the saved yaw, elevation and distance. Save again to update it. Full figure and face close-up each have a slot; both start empty for each gallery visit. No configuration file, global state or animation is changed. Restore keeps the current framing, pose, facial pivot and light. The keyboard shortcuts work while the F2 overlay is hidden.

The two buttons use the existing compact and desktop layout and keyboard focus styling. The current slot controls whether recall is enabled. Both keys ignore autorepeat, releases and modifiers. The panel's readout updates on recall; there is no per-frame polling.

**Scoped validation:** run Godot 4.7.2 headless with `-s tests/visuals/test_portrait_view_marks.gd`. The actual exhibition overlay, viewport, and Godot key/pointer dispatch are exercised. A stand-in supplies the camera state and records placement callbacks; this is not a full-game rendering, assistive technology or Windows test. The suite covers separate framing slots, hidden panels, compact layout, fresh visits and desktop bounds. Existing visibility (28), responsive controls (83) and automatic blink (19) checks also pass.
