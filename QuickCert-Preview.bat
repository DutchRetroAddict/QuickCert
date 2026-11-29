@echo off
rem QuickCert v1.0 - Copyright (c) 2026 DutchRetroAddict
rem Opens the QuickCert window without administrator rights. Nothing is changed.
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0QuickCert.ps1" -Preview
