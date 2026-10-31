@echo off
echo ========================================
echo   AU Reader V2 - Starting Backend (Go)
echo ========================================
echo.

cd /d "%~dp0backend_golang"
if not exist .env (
    echo .env belum ada. Menyalin .env.example ke .env...
    copy /Y .env.example .env >nul
    echo.
    echo Sesuaikan kredensial database/Redis di backend_golang\.env,
    echo lalu jalankan script ini lagi.
    pause
    exit /b 1
)

echo Backend akan tersedia di http://localhost:8080
echo Tekan Ctrl+C untuk berhenti.
echo.

go run ./cmd/main.go
pause
