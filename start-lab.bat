@echo off
rem 素材实验场启动器 —— 只开 props 库的检视地图，不动正式游戏的主场景。
rem 用法：双击，或在命令行里带参数跑（例：start-lab.bat res://tests/verify_props.tscn）
cd /d "%~dp0"
set "ENGINE=%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%ENGINE%" (
  echo [ERR] 没找到 Godot： "%ENGINE%"
  pause
  exit /b 1
)
if "%~1"=="" (
  start "" "%ENGINE%" --path "%~dp0." res://scenes/prop_lab.tscn
) else (
  start "" "%ENGINE%" --path "%~dp0." %*
)
