@echo off
rem Starts Slampipe. Add --bots to watch six bots, --quick to skip the join screen, --sandbox to practise alone.
start "" "%USERPROFILE%\OneDrive\Documents\Godot\Godot_v4.7.1-stable_win64.exe" --path "%~dp0." %*
