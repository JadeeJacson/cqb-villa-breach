@echo off
setlocal
pushd "%~dp0"
if not defined GODOT set "GODOT=godot.exe"
set "CQB_AR_FPS=1"
"%GODOT%" --path .
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
