@echo off
echo ========================================================
echo   Launching Smart Haptic Alert System - Mobile App (Web)
echo   Mode: Zero Delay, Decoupled Hardware Standalone Mode
echo ========================================================
cd /d "%~dp0mobile_app"
flutter run -d chrome
pause
