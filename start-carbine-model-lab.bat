@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT_EXE set "GODOT_EXE=godot"
"%GODOT_EXE%" --editor --headless --path . --import
if errorlevel 1 exit /b %errorlevel%
"%GODOT_EXE%" --path . res://scenes/labs/carbine_model_lab.tscn
