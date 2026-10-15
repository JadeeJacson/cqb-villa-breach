@echo off
cd /d "%~dp0"
where godot >nul 2>nul
if errorlevel 1 (echo Add Godot 4.7.2 to PATH first. & pause & exit /b 1)
godot --path . res://scenes/labs/fps_ak_reddot_lab.tscn
