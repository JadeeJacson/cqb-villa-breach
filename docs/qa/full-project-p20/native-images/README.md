# P20 actual native-render evidence (before layout correction)

The PNG originals are losslessly encoded as base64 because this MCP write path accepts text. Run `python decode.py` in this folder to restore originals, validating byte length and SHA256; this does not re-render or alter the original pixels.

Three actual engine captures: intro, tactics, paused. Godot4.7.2, Xvfb/X11, Mesa llvmpipe, Compatibility/OpenGL3, Dummy audio. Exit0; one expected unsupported V-Sync warning. Viewport960x540, despite the requested960x640 window (project keep-aspect scaling).

Observed defect: tactics text overlaps the objective/light HUD. Modal panels also lack deliberate opaque styling. These are before images, NOT an all-green visual acceptance or human playtest. Full furnished-villa graphics attempt exited1 without a PNG; no proven cause or hardware claim.

Reproduce using the included SceneTree script with TRAINING_CAPTURE_DIR set to an existing absolute output directory and isolated XDG_DATA_HOME. On Linux with Xvfb:

```sh
LIBGL_ALWAYS_SOFTWARE=1 TRAINING_CAPTURE_DIR=/absolute/output XDG_DATA_HOME=/absolute/fresh-user xvfb-run -a -s '-screen 0 960x640x24' Godot --path /absolute/repo --display-driver x11 --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy --resolution 960x640 --script /absolute/repo/docs/qa/full-project-p20/native-images/capture_training.gd
```

This script changes tutorial modes for capture, not real input-based lesson completion. Actual input completion is covered separately by verify_training_tactics_live.
