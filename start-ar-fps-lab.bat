@echo off
setlocal
pushd "%~dp0"
if not defined GODOT if exist "%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe" set "GODOT=%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not defined GODOT set "GODOT=godot.exe"
"%GODOT%" --path . res://scenes/labs/ar_fps_actions_lab.tscn
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
