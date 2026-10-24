@echo off
setlocal
if not defined GODOT_EXE if exist "%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe" set "GODOT_EXE=%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not defined GODOT_EXE set "GODOT_EXE=godot"
"%GODOT_EXE%" --path "%~dp0" res://scenes/labs/character_v2_authoring_lab.tscn
endlocal
