@echo off
echo ========================================================
echo   Running All Automated Tests: Backend & Mobile App
echo ========================================================

echo.
echo [1/2] Running Flutter Mobile Widget Tests...
cd /d "%~dp0mobile_app"
call flutter test
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] Flutter mobile tests failed!
    pause
    exit /b %ERRORLEVEL%
)

echo.
echo [2/2] Running Python Backend Pytest Suite (123 Tests)...
cd /d "%~dp0"
python -m pytest backend/app/tests
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] Backend pytest failed!
    pause
    exit /b %ERRORLEVEL%
)

echo.
echo ========================================================
echo   [SUCCESS] ALL MOBILE AND BACKEND TESTS PASSED (100%)!
echo ========================================================
pause
