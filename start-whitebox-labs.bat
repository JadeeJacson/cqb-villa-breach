@echo off
rem 实验室总入口 —— 双击打开。列出 接入中 / 白膜 / 归档 三档全部实验室，每个在独立窗口打开。
rem 引擎查找顺序：环境变量 GODOT_EXE -> ..\engines\godot\4.7.2\（与 start-game.bat 同一约定）-> PATH 里的 godot。
cd /d "%~dp0"
if not defined GODOT_EXE if exist "%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe" set "GODOT_EXE=%~dp0..\engines\godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not defined GODOT_EXE set "GODOT_EXE=godot"
if not exist "%GODOT_EXE%" where "%GODOT_EXE%" >nul 2>nul
if errorlevel 1 (
  echo [ERR] 没找到 Godot 4.7.2: "%GODOT_EXE%"
  echo 把 GODOT_EXE 设为引擎完整路径，或放到 ..\engines\godot\4.7.2\ 下。
  pause
  exit /b 1
)
if not exist ".godot\imported" (
  echo 首次运行：正在导入资源，可能需要几分钟...
  "%GODOT_EXE%" --headless --editor --path . --import
)
start "" "%GODOT_EXE%" --path . res://scenes/labs/lab_hub.tscn -- --standalone
