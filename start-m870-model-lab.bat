@echo off
cd /d "%~dp0"
if not defined GODOT_EXE set "GODOT_EXE=godot"
"%GODOT_EXE%" --path . --resolution 1600x900 res://scenes/labs/m870_user_model_lab.tscn
