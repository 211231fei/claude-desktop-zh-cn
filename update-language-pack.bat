@echo off
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\update-language-pack.ps1" -LogFile "%~dp0workspace\last-run.log"
set "EXITCODE=%ERRORLEVEL%"
if not "%EXITCODE%"=="0" (
  echo.
  echo FAILED. See the messages above.
  pause
  exit /b %EXITCODE%
)
echo.
echo DONE. Restart Claude.
pause
