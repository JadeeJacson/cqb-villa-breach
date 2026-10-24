@echo off
rem Prop lab launcher - opens the props inspection map, not the main game.
rem Usage: double-click, or pass a scene, e.g. start-lab.bat res://tests/verify_props.tscn
cd /d "%~dp0"
set "ENGINE=%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%ENGINE%" (
  echo [ERR] Godot not found at: "%ENGINE%"
  echo Install Godot 4.7.2 into engines\godot\4.7.2\ or edit ENGINE above.
  pause
  exit /b 1
)
if "%~1"=="" (
  start "" "%ENGINE%" --path "%~dp0." res://scenes/prop_lab.tscn
) else (
  start "" "%ENGINE%" --path "%~dp0." %*
)
