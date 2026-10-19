# Commands actually executed
Godot4.7.2, Linux Mesa24.2.6 llvmpipe, Xvfb:99; LP_NUM_THREADS=2, XDG_RUNTIME_DIR=/data/xdg, TMPDIR=/data/tmp.

Headless13-scene/Python runner: run_final_regression.py. All tests use existing original suites, no softened assertions.
`Godot --headless --fixed-fps 60 --max-fps 120 --path /data/cqb res://tests/<suite>.tscn` (actual command has separate flags/arguments as runner).
`python3 -m unittest discover -s tests/<group> -p test_*.py`.
Standalone: `Godot --headless --path /data/cqb --script res://tests/villa_upper/verify_furniture_mesh.gd`; analogous villa_round1/verify_finish_mesh.gd.
Formal: `timeout 60 Godot --headless --path /data/cqb --quit-after 120` (separate numeric arguments in executed shell); exit0.
Final photography command/config provenance is in logs/postrepair-final.log and logs/door-inspection-final.log and capture metadata. Actual tools accept user args; inspect current source for exact options. Capture normal and inspection lighting are separate by design. Complete raw logs retained, including failed prototype and teardown warnings.
Matrix final write command was safety-blocked before execution; no matrix pass/gate result exists for this final phase.

## Reproducible final photography commands
Use the downloaded official Godot binary as `$GODOT`; output directory must be distinct to preserve prior originals.
```sh
DISPLAY=:99 XDG_RUNTIME_DIR=/data/xdg TMPDIR=/data/tmp LP_NUM_THREADS=2 \
ROUND1_COMMIT=ce8429c49f4a50bcf334dcd1b2cf84514bdac49d \
ROUND1_DETAIL_CONFIG=res://data/qa/villa_round1_postrepair_views.json \
ROUND1_ART_OUTPUT=/data/round1/reproduce-normal \
"$GODOT" --path /data/cqb --rendering-method forward_plus res://scenes/dev/capture_villa_audit.tscn
```
The explicit-light diagnostic uses `villa_round1_door_inspection_views.json`, a separate output, and `res://scenes/dev/capture_villa_door_inspection.tscn`. Both must retain metadata; diagnostic camera light is not normal-light acceptance.
