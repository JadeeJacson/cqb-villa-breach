# Audio lifecycle cleanup — candidate under final integration verification

Shadow effects now user-approved; seeSHADOW-APPROVAL.md. First-round full-villa visual acceptance is not implied.

## Reproduction and cause

Old quick probe12 cycles reproduced exit warnings3/3:22,16,13 ObjectDB instances, all reported types AudioStreamWAV / AudioStreamPlaybackWAV. A separate original exterior507/0 run had no warning: this race is timing-dependent, so one clean run was not proof.

Stopping a player did not detach its stream; stop_ambient queued a playing node for deletion; stop_all left a non-null stopped wind player preventing restart. Fixing just those owner references passed14 structural checks but still leaked2/3 stress runs. This intermediate failed candidate is retained, not called a fix.

Godot4.7.2 source: servers/audio/audio_server.cpp stop_playback_stream transitions playback to FADE_OUT_TO_DELETION; mix thread and AudioServer.update cleanup retire native playback asynchronously. Quitting after one process frame can finish before retirement. Sources were inspected, not patched or bundled.

## Fix

Detach stream after stop, explicitly stop/detach ambient before queue_free, clear wind owner for restart. Weak references track actual native playback without retaining it. drain_playbacks stops new playback during cleanup, yields until all observed playback objects retire, bounds timeout at1000ms and returnsfalse if still held. It is not an arbitrary sleep, a fake success, disabled audio, muted warning or an engine binary modification. A deliberately held external playback reference is a negative timeout control; release then drains successfully. Normal synthesis cache, sample generation, variants, volumes and attenuation preserved.

Menu quit and window-close notification route through request_quit while scene/audio thread are alive. Pause supported via ALWAYS autoload, exit code preserved. Direct unrelated SceneTree.quit calls are NOT magically intercepted; callers needing guaranteed clean shutdown must await drain_playbacks/request_quit.

## Verification scope

Lifecycle18/0 (includes14 original assertions and4 native-drain/timeout/paused controls);10 repeated quick exit runs clean; menu/window notification/paused/explicit7 exit-code cases clean; actual instantiated production main/menu quit clean. Final frozen physical exterior/upper integration still running at this checkpoint; publish final exact results separately. Dummy audio/Linux headless does not certify listening, Windows driver behavior, GPU performance or the entire game's mission loops.

Two exploratory physical after runs accidentally shared a log filename. Their combined logs are NOT final evidence. A unique tempfile directory plus exclusive log creation is used by verify_frozen.py; per-case return code/marker/no-error/no-leak and frozen source SHA256 are required.

Reproduce with Godot4.7.2: tests/audio_lifecycle/{verify_audio_cleanup,probe_quick_exit,verify_quit_paths,verify_main_menu_quit}.tscn. AUDIO_QUIT_MODE selects menu/window/paused/exit-code (expected7). Original whole-villa assertions retained and one native-drain assertion ADDED; expected exterior508 and upper256, same92/28 Player route traversals.
