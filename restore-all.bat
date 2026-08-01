@echo off
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0localize.ps1" -Channel all -Restore -LogFile "%~dp0workspace\last-run.log"
set "EXITCODE=%ERRORLEVEL%"
if not "%EXITCODE%"=="0" (
  echo.
  echo FAILED. See the messages above.
  pause
  exit /b %EXITCODE%
)
echo.
echo RESTORED. Restart Claude and VS Code.
pause
