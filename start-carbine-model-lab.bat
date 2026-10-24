@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT_EXE if exist "%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe" set "GODOT_EXE=%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not defined GODOT_EXE set "GODOT_EXE=godot"
"%GODOT_EXE%" --editor --headless --path . --import
if errorlevel 1 exit /b %errorlevel%
"%GODOT_EXE%" --path . res://scenes/labs/carbine_model_lab.tscn
