@echo off
setlocal
pushd "%~dp0"
if not defined GODOT set "GODOT=godot.exe"
"%GODOT%" --path . res://scenes/labs/fps_ak_reddot_lab.tscn
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
