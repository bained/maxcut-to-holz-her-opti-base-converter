@echo off
setlocal
REM ===========================================================================
REM  Build MaxCut2OptiBase.exe
REM
REM  Set AUTOIT_HOME to your AutoIt v3 folder if it is not in the default
REM  location.  Example:
REM      set AUTOIT_HOME=C:\Program Files (x86)\AutoIt3
REM ===========================================================================

set "AUTOIT=V:\installed\autoit-v3"
if not "%AUTOIT_HOME%"=="" set "AUTOIT=%AUTOIT_HOME%"

set "SRC=%~dp0src\MaxCut2OptiBase.au3"
set "OUT=%~dp0build\MaxCut2OptiBase.exe"

if not exist "%AUTOIT%\Aut2Exe\Aut2exe.exe" (
	echo ERROR: AutoIt not found at "%AUTOIT%"
	echo Set the AUTOIT_HOME environment variable to your AutoIt v3 folder.
	exit /b 1
)

if not exist "%~dp0build" mkdir "%~dp0build"

echo Syntax check...
"%AUTOIT%\Au3Check.exe" -I "%AUTOIT%\Include" "%SRC%"
if errorlevel 1 (
	echo.
	echo BUILD FAILED: syntax errors.
	exit /b 1
)

echo.
echo Compiling...
"%AUTOIT%\Aut2Exe\Aut2exe.exe" /in "%SRC%" /out "%OUT%"
if errorlevel 1 (
	echo.
	echo BUILD FAILED: compiler error.
	exit /b 1
)

echo.
echo Built: %OUT%
exit /b 0
