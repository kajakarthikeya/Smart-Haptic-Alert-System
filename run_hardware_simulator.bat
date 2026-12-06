@echo off
echo ========================================================
echo   Running Decoupled Virtual Hardware Simulator
echo ========================================================
cd /d "%~dp0"
python hardware\tools\hardware_simulator.py
pause
