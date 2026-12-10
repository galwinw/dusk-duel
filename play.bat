@echo off
cd /d "%~dp0"
rem opens the hub (the walkable home court); any flag written for the duel sends the run straight on to the fight (see hub/hub.gd)
"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --path . -- %*
if errorlevel 1 pause
