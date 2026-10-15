@echo off
setlocal
if not defined GODOT_EXE set "GODOT_EXE=godot"
"%GODOT_EXE%" --path "%~dp0" res://scenes/labs/character_v2_authoring_lab.tscn
endlocal
