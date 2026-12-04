@echo off
REM Runs the automated tests.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_tests.ps1"
exit /b %errorlevel%
