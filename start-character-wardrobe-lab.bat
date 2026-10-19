@echo off
cd /d "%~dp0"
if not defined GODOT_EXE set GODOT_EXE=godot
"%GODOT_EXE%" --path . res://tests/character_wardrobe/capture.tscn
