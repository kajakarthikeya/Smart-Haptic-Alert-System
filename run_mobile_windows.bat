@echo off
echo ============================================================
echo   Launching Smart Haptic Alert System - Mobile App (Windows)
echo   Mode: Zero Delay, Decoupled Hardware Standalone Mode
echo ============================================================
cd /d "%~dp0mobile_app"
flutter run -d windows
pause
