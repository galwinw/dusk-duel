@echo off
cd /d "%~dp0"
rem the test yard: one against two (yard/yard.gd). Flags: --enemies=1..3 --level=novice|adept|master --flank=0|1|2
"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --path . res://yard/yard.tscn -- %*
if errorlevel 1 pause
