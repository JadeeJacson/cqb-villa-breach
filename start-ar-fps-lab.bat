@echo off
setlocal
pushd "%~dp0"
if not defined GODOT set "GODOT=godot.exe"
"%GODOT%" --path . res://scenes/labs/ar_fps_actions_lab.tscn
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
