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
rem New or changed scripts since the last refresh (an update, a merge): refresh Godot's list of script classes first,
rem or the game can't find them and stays on a grey window. About 5 s, only then.
set "M=%~dp0.godot\play_refresh.stamp"
powershell -NoProfile -Command "$m = Get-Item -LiteralPath '%M%' -ErrorAction SilentlyContinue; $n = Get-ChildItem -LiteralPath '%~dp0.' -Recurse -Include *.gd,*.tscn,*.tres,project.godot -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notlike '*\.godot\*' } | Sort-Object LastWriteTime | Select-Object -Last 1; if (-not $m -or ($n -and $n.LastWriteTime -gt $m.LastWriteTime)) { exit 1 }"
if errorlevel 1 (
  echo Refreshing Slampipe's scripts after an update...
  "%G%" --headless --path "%~dp0." --import -- --refresh >nul 2>&1
  if not exist "%~dp0.godot" mkdir "%~dp0.godot"
  type nul > "%M%"
)
start "" "%G%" --path "%~dp0." %*
