@echo off
echo ========================================================
echo   Starting Smart Haptic Alert System - Backend Server
echo   Host: 127.0.0.1:8000
echo   Dashboard: http://127.0.0.1:8000/
echo   Swagger: http://127.0.0.1:8000/docs
echo ========================================================
cd /d "%~dp0"
python backend\main.py --host 127.0.0.1 --port 8000 --reload
pause
