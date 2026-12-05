@echo off
chcp 932 >nul
title PxHlpa64.sys ‚ðŽ~‚ß‚é
net session >nul 2>&1
if %errorLevel% neq 0 (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0PxHlpaRename.ps1"
