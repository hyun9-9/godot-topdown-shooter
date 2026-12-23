@echo off
setlocal
set "GODOT_DIR=C:\Users\USER\Downloads\Godot_v4.7.2-stable_win64.exe"
"%GODOT_DIR%\Godot_v4.7.2-stable_win64_console.exe" --headless --import --path "%~dp0."
if errorlevel 1 exit /b 1
start "" "%GODOT_DIR%\Godot_v4.7.2-stable_win64.exe" --path "%~dp0." res://scenes/character_workshop.tscn
