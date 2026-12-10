@echo off
cd /d "%~dp0"
rem the duel directly, as play.bat opened it before the hub: NEAR blocking rule by default, press B to switch rules
"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --path . res://grid/grid_duel.tscn -- %*
if errorlevel 1 pause
