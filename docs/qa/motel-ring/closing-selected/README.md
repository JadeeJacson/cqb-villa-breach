# Closing selected gates

Final run: official Godot 4.7.2.stable.official.ed1daf0bf, original project + five autoloads, isolated XDG_DATA_HOME per suite. `summary.json` records 108 new-map assertions and embeds the original runner's 436 assertions. Import and all selected suites passed; 0 engine errors/leaks/warnings. This is **not all repository suites** and not human balance/art/Windows approval.

Reproduce with `python tools/check_motel_mission.py --godot /path/to/pinned-godot --output /outside/project/motel-qa --with-regression`.

Top-level logs and motel JSON files are the final new-map run. `official-regression/` contains the unmodified repository runner's compile/foundation/ops/ui output. Log SHA256 values are in summaries. `source-sha256.json` fingerprints the exact delivered changed code/data/tools/tests and additional original runtime dependencies used, not every upstream asset.

For failure history and fixture limits read `docs/maps/MOTEL-RING-CLOSING.md` and `MOTEL-RING-MISSION-WIP.md`. Earlier 71-assertion reports remain historical. No failure has been relabelled as a pass.
