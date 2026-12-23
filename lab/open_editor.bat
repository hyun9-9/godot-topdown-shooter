@echo off
rem If you move Godot, change only the GODOT_DIR line below
set "GODOT_DIR=C:\Users\USER\Downloads\Godot_v4.7.2-stable_win64.exe"
start "" "%GODOT_DIR%\Godot_v4.7.2-stable_win64.exe" --editor --path "%~dp0."
