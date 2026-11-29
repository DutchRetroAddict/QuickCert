@echo off
rem QuickCert v1.0 - Copyright (c) 2026 DutchRetroAddict
rem Builds out\QuickCert.exe from source with the latest stable Go and Caddy (see build.ps1).
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1" %*
echo.
pause
