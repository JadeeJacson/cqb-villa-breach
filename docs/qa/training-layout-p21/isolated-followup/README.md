# Explicit UI fixture signature follow-up

P21 production native UI passed, but a supplementary run found its deliberately minimal isolated Ui factory lacked PANEL_BG/PANEL_EDGE/panel_style. Original adapter failed compiling (16 error matches); the already-failing child was explicitly stopped with SIGTERM, exit-15, not called a timeout or valid gameplay counterexample. Progress78 still passed.

Added only the missing native style signature to the explicitly test-only UI seam. No production font/render acceptance is inferred. Final official4.7.2 import/progress78/adapter23 all exit0,0 errors/warnings. Full production P21 UI112 and native screenshots are separate evidence. .gdignore boundary remains, so no fixture class may pollute the real game.
