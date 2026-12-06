@echo off
setlocal
REM ===========================================================================
REM  Build MaxCut2OptiBase.exe
REM
REM  Set AUTOIT_HOME to your AutoIt v3 folder if it is not in the default
REM  location.  Example:
REM      set AUTOIT_HOME=C:\Program Files (x86)\AutoIt3
REM ===========================================================================

REM AutoIt location. Override with AUTOIT_HOME, otherwise use the newest
REM portable copy present, falling back to the older one.
set "AUTOIT=V:\installed\AutoIt_ v3.3.18.0"
if not exist "%AUTOIT%\Aut2Exe\Aut2exe.exe" set "AUTOIT=V:\installed\autoit-v3"
if not "%AUTOIT_HOME%"=="" set "AUTOIT=%AUTOIT_HOME%"

set "SRC=%~dp0src\MaxCut2OptiBase.au3"
set "OUT=%~dp0build\MaxCut2OptiBase.exe"

if not exist "%AUTOIT%\Aut2Exe\Aut2exe.exe" (
	echo ERROR: AutoIt not found at "%AUTOIT%"
	echo Set the AUTOIT_HOME environment variable to your AutoIt v3 folder.
	exit /b 1
)

REM ===========================================================================
REM  Note: no AutoIt version guard is needed.
REM  src\MaxCut2OptiBase.au3 writes the Windows-1251 output with
REM  Binary("0x..") instead of Chr(), so it is independent of both the
REM  AutoIt version and the system ANSI code page. Builds are byte-identical
REM  whether the machine uses ACP 1252 or the UTF-8 "Beta" option (ACP 65001).
REM ===========================================================================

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
