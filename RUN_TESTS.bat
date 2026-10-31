@echo off
setlocal
echo ========================================
echo   AU Reader V2 - Running Tests
echo ========================================
echo.
echo   1. Backend (go build + go test)
echo   2. Flutter (analyze + test)
echo   3. Admin (lint + build)
echo   4. Semua
echo.
set /p choice="Pilih (1-4): "

if "%choice%"=="1" goto backend
if "%choice%"=="2" goto flutter
if "%choice%"=="3" goto admin
if "%choice%"=="4" goto all
echo Pilihan tidak valid.
goto end

:backend
echo.
cd /d "%~dp0backend_golang"
go build ./...
go test ./...
goto end

:flutter
echo.
cd /d "%~dp0frontend"
call flutter analyze
call flutter test
goto end

:admin
echo.
cd /d "%~dp0web_admin"
call npm run lint
call npm run build
goto end

:all
echo.
cd /d "%~dp0backend_golang"
go build ./...
go test ./...
cd /d "%~dp0frontend"
call flutter analyze
call flutter test
cd /d "%~dp0web_admin"
call npm run lint
call npm run build
goto end

:end
echo.
pause
