@echo off
setlocal
set "BIN_DIR=%LOCALAPPDATA%\Programs\Antigravity\resources\bin"
if exist "%BIN_DIR%\language_server_orig.exe" (
    move /Y "%BIN_DIR%\language_server_orig.exe" "%BIN_DIR%\language_server.exe" >nul
    echo [antigravity-zh] Restored original language_server.exe.
) else (
    echo [antigravity-zh] language_server_orig.exe not found, nothing to restore.
)
pause
