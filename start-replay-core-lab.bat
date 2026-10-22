@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT_EXE set "GODOT_EXE=godot"
"%GODOT_EXE%" --version
if errorlevel 1 (
  echo Set GODOT_EXE to the official Godot 4.7.2 executable path.
  pause
  exit /b 1
)
"%GODOT_EXE%" --version 2>nul | findstr /b /c:"4.7.2.stable.official." >nul
if errorlevel 1 (
  echo This lab requires official Godot 4.7.2 stable.
  pause
  exit /b 1
)
"%GODOT_EXE%" --path "%CD%" res://scenes/labs/replay_core_lab.tscn
endlocal
