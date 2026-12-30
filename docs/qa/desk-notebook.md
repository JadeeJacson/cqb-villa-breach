# Study desk: a legible, closed-power notebook

The desk's aluminum boxes previously shared no hinge frame; yawing them separately left the lid offset from the rear of the base. Both ends now meet the same local hinge line. The retained body and lid have a dark unlit display, 70 separated key shapes (including a wide spacebar), and an inset touchpad. These are passive details with no input handlers, render targets, lighting or video playback.

The key deck is one locally generated 256 × 176 mipmapped texture shared by all instances. One quad each for the deck and display adds four triangles: **196 instead of 192 for the entire desk**, within its 230-triangle catalog budget. Geometry and materials outside the original notebook assembly are unchanged.

![Original desk detail on the left, updated on the right](desk-notebook-preview.jpg)

**Validation:** Godot 4.7.2 actual desk factory in an isolated decoration fixture; two seeds, three hinge rotations, material/texture pixel and orientation checks, plate positioning, resource reuse and full-desk triangle count. 33 passes. Five existing factory suites (vase, frame, books, plates and bottle) add 223 checks. GLBs from the two factories were rendered with the same fixed camera and CPU studio lights. This is a geometry/material comparison, not an in-game or Windows screenshot.

Run `godot --headless --path . -s res://tests/props/test_desk_notebook.gd`.
