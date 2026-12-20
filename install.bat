@echo off
setlocal
echo [antigravity-zh] Applying Antigravity Chinese localization...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0apply-zh.ps1"
if errorlevel 1 (
    echo [antigravity-zh] Failed. Please close Antigravity completely and try again.
    pause
    exit /b 1
)
echo [antigravity-zh] Done! Please restart Antigravity completely.
pause
