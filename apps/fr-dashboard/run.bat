@echo off
setlocal
cd /d "%~dp0"

where python >nul 2>nul
if errorlevel 1 goto nopython

if defined MB_API_KEY goto haskey
if exist "mb_api_key.txt" goto haskey
echo [!] MB_API_KEY belum diisi.
echo     Buat file mb_api_key.txt di folder ini, isi cuma API key Metabase-nya (mb_xxx...).
echo     Tanpa ini dashboard tetap terbuka tapi datanya gagal termuat (401/403).
echo.

:haskey
echo Menjalankan Fuel Monitoring Dashboard di http://localhost:8765
echo Jangan tutup jendela server ini selagi memakai dashboard.
echo.

start "Fuel Dashboard Server" cmd /k python serve.py
timeout /t 2 /nobreak >nul
start "" http://localhost:8765
goto end

:nopython
echo Python tidak ditemukan. Install Python 3.8+ dari https://www.python.org/downloads/
echo lalu jalankan run.bat ini lagi.
pause
exit /b 1

:end
