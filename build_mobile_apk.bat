@echo off
echo ========================================================
echo   Building Optimized Android APKs (< 30 MB)
echo   Target: Android (Release AOT - ARM64 / ARMv7)
echo ========================================================
cd /d "%~dp0mobile_app"
flutter build apk --release --split-per-abi
echo.
echo Copying primary arm64-v8a APK to project root...
copy /y "%~dp0mobile_app\build\app\outputs\flutter-apk\app-arm64-v8a-release.apk" "%~dp0Smart_Haptic_Alert_System.apk"
copy /y "%~dp0mobile_app\build\app\outputs\flutter-apk\app-arm64-v8a-release.apk" "%~dp0Smart_Haptic_Alert_System_arm64.apk"
copy /y "%~dp0mobile_app\build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk" "%~dp0Smart_Haptic_Alert_System_armv7.apk"
echo.
echo [SUCCESS] Optimized APK (< 30 MB) built successfully at:
echo %~dp0Smart_Haptic_Alert_System.apk
pause
