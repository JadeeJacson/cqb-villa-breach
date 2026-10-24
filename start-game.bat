@echo off
rem Villa Breach launcher - double-click to play.
cd /d "%~dp0"
set "ENGINE=%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%ENGINE%" (
  echo [ERR] Godot not found at: "%ENGINE%"
  echo Install Godot 4.7.2 into engines\godot\4.7.2\ or edit ENGINE above.
  pause
  exit /b 1
)
start "" "%ENGINE%" --path "%~dp0." %*
