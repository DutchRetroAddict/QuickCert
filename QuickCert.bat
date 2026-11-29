@echo off
rem QuickCert v1.0 - Copyright (c) 2026 DutchRetroAddict
rem Runs QuickCert.ps1 straight from the source (asks for administrator rights).
rem The proxy engine comes from out\QuickCert.exe: run build.bat first. The finished program is out\QuickCert.exe.
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0QuickCert.ps1"
