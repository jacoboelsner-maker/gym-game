@echo off
REM Double-click me. Finds Blender and builds every gym-game art asset into the "output" folder.
setlocal enabledelayedexpansion
set "BLENDER="
for /d %%D in ("C:\Program Files\Blender Foundation\Blender*") do (
  if exist "%%D\blender.exe" set "BLENDER=%%D\blender.exe"
)
if not defined BLENDER if exist "C:\Program Files (x86)\Steam\steamapps\common\Blender\blender.exe" set "BLENDER=C:\Program Files (x86)\Steam\steamapps\common\Blender\blender.exe"
if not defined BLENDER (
  where blender >nul 2>nul && set "BLENDER=blender"
)
if not defined BLENDER (
  echo Could not find Blender. Install it free from https://www.blender.org/download/ and run me again.
  pause
  exit /b 1
)
echo Using "!BLENDER!"
"!BLENDER!" --background --factory-startup --python "%~dp0scripts\build_all.py"
echo.
echo Finished. Your files are in "%~dp0output"
pause
