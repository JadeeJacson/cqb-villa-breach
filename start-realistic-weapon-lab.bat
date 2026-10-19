@echo off
cd /d "%~dp0"
if not defined GODOT_EXE set "GODOT_EXE=godot"
"%GODOT_EXE%" --path . --resolution 1600x900 res://scenes/labs/realistic_weapon_lab.tscn
