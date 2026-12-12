@echo off
rem Double-click to run the X2Win setup (installs what is missing, builds X2Win and its launcher,
rem updates it). The same as scripts\setup.ps1; the window stays open at the end.
title X2Win setup
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\setup.ps1" %*
echo.
pause
