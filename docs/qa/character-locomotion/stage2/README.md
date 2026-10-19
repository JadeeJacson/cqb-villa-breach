# Stage 2 — restored preview / eight-way movement

The task chat includes the full-size animated GIF. The repository contains a compact
copy of that actual Godot Movie Maker capture, in text-safe base64 chunks because
the current GitHub connection only writes text. Restore and verify it with:

```bash
python docs/qa/character-locomotion/stage2/restore_preview.py
```

- `recovery.json`: character-only recovery from PR #33, with file hashes; no signed URLs.
- `baseline-smoke.log`: original eight-state preview passed after reset recovery.
- `smoke.log`: current 22-state / 66-pose check, including direction/stance inputs.
- `record.log`: actual Godot recording completion and frame count.
- `bootstrap-smoke.log`: copied standalone project created by the new recovery helper.

The source's stage-two sequence is selected with `M3_MOVE_RECORD=1 M3_MOVE_STAGE=2`.
See `docs/CHARACTER-LOCOMOTION-M3.md` for setup, controls and prototype limitations.
This is not an assertion that a full game checkout or production AI was restored.

Compact archive: 320×180 / 6 fps. Chat copy: 800×450 / 12 fps.
The final capture uses simplified studio materials (normal maps, anisotropy and
shadows disabled) to work around software-driver stalls. Pose data is unchanged.
The stalled-attempt logs are retained; they are not claimed as successful runs.
