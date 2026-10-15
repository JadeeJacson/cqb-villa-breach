@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT_EXE set "GODOT_EXE=godot"
"%GODOT_EXE%" --path . res://scenes/labs/character_v2_foot_contact_lab.tscn
if errorlevel 1 pause
endlocal
