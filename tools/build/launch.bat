@echo off
setlocal
rem First argument is the directory containing project.godot.
set "PROJECT_DIR=%~1"
if not exist "%PROJECT_DIR%\project.godot" (
    echo Cannot find project.godot in "%PROJECT_DIR%".
    exit /b 1
)
if not defined GODOT_DIR set "GODOT_DIR=C:\Users\USER\Downloads\Godot_v4.7.2-stable_win64.exe"
set "GODOT=%GODOT_DIR%\Godot_v4.7.2-stable_win64.exe"
set "CONSOLE=%GODOT_DIR%\Godot_v4.7.2-stable_win64_console.exe"
if not exist "%GODOT%" (
    echo Set GODOT_DIR to the folder containing Godot 4.7.2 for Windows.
    exit /b 1
)
if "%~2"=="--editor" (
    start "" "%GODOT%" --editor --path "%PROJECT_DIR%"
    exit /b
)
"%CONSOLE%" --headless --import --path "%PROJECT_DIR%"
if errorlevel 1 exit /b 1
if "%~2"=="" (
    start "" "%GODOT%" --path "%PROJECT_DIR%"
) else (
    start "" "%GODOT%" --path "%PROJECT_DIR%" "%~2"
)
