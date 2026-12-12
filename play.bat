@echo off
rem Starts Slampipe on its front menu. Add --bots to watch six bots, --quick to skip the menus, --sandbox to practise alone.
rem Godot 4.7.1: Documents\Godot (or OneDrive\Documents\Godot) in your user folder, else godot.exe on the PATH.
set "G=%USERPROFILE%\OneDrive\Documents\Godot\Godot_v4.7.1-stable_win64.exe"
if not exist "%G%" set "G=%USERPROFILE%\Documents\Godot\Godot_v4.7.1-stable_win64.exe"
if not exist "%G%" for %%p in (Godot_v4.7.1-stable_win64.exe godot.exe) do if exist "%%~$PATH:p" set "G=%%~$PATH:p"
if not exist "%G%" (
  echo Can't find Godot 4.7.1. Put Godot_v4.7.1-stable_win64.exe in Documents\Godot, or on the PATH.
  pause
  exit /b 1
)
start "" "%G%" --path "%~dp0." %*
