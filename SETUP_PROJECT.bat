@echo off
setlocal
echo ========================================
echo   AU Reader V2 - Project Setup
echo ========================================
echo.

echo [1/6] Checking Go...
where go >nul 2>nul
if errorlevel 1 (
    echo ERROR: Go tidak ditemukan. Install Go 1.25+ lalu coba lagi.
    pause
    exit /b 1
)
echo OK

echo.
echo [2/6] Checking Flutter...
where flutter >nul 2>nul
if errorlevel 1 (
    echo ERROR: Flutter tidak ditemukan. Install Flutter 3.41+ lalu coba lagi.
    pause
    exit /b 1
)
echo OK

echo.
echo [3/6] Checking Node.js/npm...
where npm >nul 2>nul
if errorlevel 1 (
    echo ERROR: npm tidak ditemukan. Install Node.js 20+ lalu coba lagi.
    pause
    exit /b 1
)
echo OK

echo.
echo [4/6] Backend dependencies + env...
cd /d "%~dp0backend_golang"
go mod download
if errorlevel 1 (
    echo ERROR: gagal mengunduh modul Go.
    pause
    exit /b 1
)
if not exist .env copy /Y .env.example .env >nul
echo OK (sesuaikan backend_golang\.env sebelum menjalankan server)

echo.
echo [5/6] Flutter dependencies...
cd /d "%~dp0frontend"
call flutter pub get
if errorlevel 1 (
    echo ERROR: flutter pub get gagal.
    pause
    exit /b 1
)
if not exist .env copy /Y .env.example .env >nul
echo OK

echo.
echo [6/6] Admin dependencies...
cd /d "%~dp0web_admin"
call npm install
if errorlevel 1 (
    echo ERROR: npm install gagal.
    pause
    exit /b 1
)
if not exist .env.local copy /Y .env.example .env.local >nul
echo OK

echo.
echo ========================================
echo   Setup selesai
echo ========================================
echo.
echo Langkah berikutnya:
echo   1. Sesuaikan backend_golang\.env (PostgreSQL, Redis, JWT, R2, Midtrans).
echo   2. Terapkan migrasi SQL di backend_golang\migrations secara berurutan
echo      dengan psql atau golang-migrate.
echo   3. Seed data: cd backend_golang ^&^& go run ./cmd/seed/main.go
echo   4. Jalankan backend: START_BACKEND.bat
echo   5. Jalankan app: START_FRONTEND.bat
echo   6. Jalankan admin: cd web_admin ^&^& npm run dev
echo.
pause
