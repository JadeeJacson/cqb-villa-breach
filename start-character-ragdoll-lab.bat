@echo off
setlocal
set "GODOT=..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe"
if not "%~1"=="" set "GODOT=%~1"
if not exist "%GODOT%" (
  echo Godot 4.7.2 not found. Pass its executable path as the first argument.
  exit /b 1
)
"%GODOT%" --path "%~dp0." res://scenes/labs/character_ragdoll_lab.tscn
