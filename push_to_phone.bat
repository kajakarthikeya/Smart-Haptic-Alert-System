@echo off
setlocal enabledelayedexpansion

echo ========================================================
echo   Smart Haptic Alert System - Android Phone Deployment
echo ========================================================
echo.

:: Locate adb.exe
set "ADB_PATH=adb"
where adb >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    if exist "%LOCALAPPDATA%\Android\sdk\platform-tools\adb.exe" (
        set "ADB_PATH=%LOCALAPPDATA%\Android\sdk\platform-tools\adb.exe"
    ) else if exist "C:\Users\User\AppData\Local\Android\sdk\platform-tools\adb.exe" (
        set "ADB_PATH=C:\Users\User\AppData\Local\Android\sdk\platform-tools\adb.exe"
    ) else (
        echo [ERROR] adb.exe not found in Android SDK platform-tools!
        echo Please make sure Android SDK is installed or connect your phone via USB.
        pause
        exit /b 1
    )
)

:: Prefer high-speed Release APK (Smart_Haptic_Alert_System.apk), fallback to release/debug
set "APK_PATH=%~dp0Smart_Haptic_Alert_System.apk"
if not exist "%APK_PATH%" (
    set "APK_PATH=%~dp0mobile_app\build\app\outputs\flutter-apk\Smart_Haptic_Alert_System.apk"
)
if not exist "%APK_PATH%" (
    set "APK_PATH=%~dp0mobile_app\build\app\outputs\flutter-apk\app-release.apk"
)
if not exist "%APK_PATH%" (
    set "APK_PATH=%~dp0mobile_app\build\app\outputs\flutter-apk\app-debug.apk"
)

if not exist "%APK_PATH%" (
    echo [INFO] APK not found. Building optimized release APK first...
    cd /d "%~dp0mobile_app"
    call flutter build apk --release
    if %ERRORLEVEL% NEQ 0 (
        echo [WARNING] Release build failed, trying debug build...
        call flutter build apk --debug
    )
    cd /d "%~dp0"
    set "APK_PATH=%~dp0mobile_app\build\app\outputs\flutter-apk\app-release.apk"
    if not exist "!APK_PATH!" (
        set "APK_PATH=%~dp0mobile_app\build\app\outputs\flutter-apk\app-debug.apk"
    )
)

echo [1/3] Checking connected Android devices...
"%ADB_PATH%" devices
echo.

for /f "skip=1 tokens=1,2" %%A in ('"%ADB_PATH%" devices') do (
    if "%%B"=="device" (
        set "DEVICE_FOUND=1"
        set "DEVICE_ID=%%A"
    ) else if "%%B"=="unauthorized" (
        echo [WARNING] Device found but unauthorized!
        echo Please unlock your phone and tap 'Allow USB debugging'.
        echo.
    )
)

if "%DEVICE_FOUND%" neq "1" (
    echo [!] No authorized Android phone detected.
    echo.
    echo Please make sure:
    echo   1. Your phone is connected via USB cable (or Wireless ADB).
    echo   2. 'Developer Options' is enabled on your phone:
    echo      Settings -> About Phone -> Tap 'Build Number' 7 times.
    echo   3. 'USB Debugging' is switched ON in Developer Options.
    echo   4. Tap 'Always allow from this computer' on your phone prompt.
    echo.
    echo Once connected, press any key to retry...
    pause >nul
    "%ADB_PATH%" devices
)

echo [2/3] Installing optimized app on mobile phone (%APK_PATH%)...
"%ADB_PATH%" install -r -d "%APK_PATH%"
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] Installation failed! Check device connection and screen permissions.
    pause
    exit /b %ERRORLEVEL%
)

echo.
echo [3/3] Launching Smart Haptic Alert on phone...
"%ADB_PATH%" shell am start -n com.smarthaptic.alert/.MainActivity

echo.
echo ========================================================
echo   [SUCCESS] App deployed and opened on your phone!
echo ========================================================
pause
