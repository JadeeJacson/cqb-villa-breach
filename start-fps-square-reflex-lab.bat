@echo off
cd /d "%~dp0"
if not defined GODOT if exist "%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe" set "GODOT=%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not defined GODOT set "GODOT=godot"
if not exist "%GODOT%" where "%GODOT%" >nul 2>nul
if errorlevel 1 (
  echo [ERR] Godot not found: "%GODOT%"
  echo Set GODOT to the full engine path, or install Godot 4.7.2 into ..\engines\godot\4.7.2\.
  pause
  exit /b 1
)
"%GODOT%" --path . res://scenes/labs/fps_ak_reddot_lab.tscn
