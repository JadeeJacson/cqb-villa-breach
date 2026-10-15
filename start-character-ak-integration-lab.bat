@echo off
setlocal
cd /d "%~dp0"
if defined GODOT goto run
where godot.exe >nul 2>nul
if errorlevel 1 (
  echo Set GODOT to the full path of Godot 4.7.2 executable first.
  pause
  exit /b 1
)
set "GODOT=godot.exe"
:run
"%GODOT%" --path "%~dp0" res://scenes/labs/character_ak_integration_lab.tscn
exit /b %errorlevel%
