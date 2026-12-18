@echo off
rem IRONCLASH toolchain setup: installs the tools pinned in rokit.toml (Rojo)
rem and the matching Rojo plugin for Roblox Studio.
rem Requires Rokit: https://github.com/rojo-rbx/rokit
setlocal
cd /d "%~dp0.."
set "BIN=%USERPROFILE%\.rokit\bin"
set "LOG=%~dp0setup-log.txt"
echo IRONCLASH setup %date% %time% > "%LOG%"
if not exist "%BIN%\rokit.exe" (
  echo Rokit is not installed. See https://github.com/rojo-rbx/rokit >> "%LOG%"
  goto done
)
echo --- rokit install >> "%LOG%"
"%BIN%\rokit.exe" install --no-trust-check >> "%LOG%" 2>&1
echo --- rojo --version >> "%LOG%"
"%BIN%\rojo.exe" --version >> "%LOG%" 2>&1
echo --- rojo plugin install >> "%LOG%"
"%BIN%\rojo.exe" plugin install >> "%LOG%" 2>&1
echo --- finished, exit code %errorlevel% >> "%LOG%"
:done
type "%LOG%"
pause
