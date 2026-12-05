@echo off
chcp 932 >nul
title PxHlpa64.sys åüç∏
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0PxHlpaCheck.ps1"
