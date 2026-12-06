# Hardware Integration Subsystem (Decoupled)

## Overview
This directory contains all physical wearable hardware components, firmware, BLE transmission protocols, and circuit specifications for the **ESP32 Haptic Wristband**.

> [!IMPORTANT]
> **Decoupled Architecture**: To guarantee that the software mobile app and backend dashboard run with 100% fidelity, zero delay, and zero faults on any workstation, smartphone, or emulator, the hardware integration is kept strictly isolated. The software layers use a software fallback / virtual loopback mode when physical hardware is not attached.

---

## Directory Structure
- `bluetooth/`: BLE communication manager (`ble_manager.py`), binary packet protocol serializer (`protocol.py`).
- `firmware/`: Complete Arduino / ESP-IDF C++ source code (`esp32_haptic_wristband.ino`) for the ESP32 microcontroller with BLE GATT server and PWM/DRV2605L motor driver.
- `specs/`: Hardware pinout, circuit schematic, battery specifications, and BLE GATT characteristic definitions (`hardware_specs.md`).
- `tools/`: Software hardware simulator (`hardware_simulator.py`) for testing binary haptic packet dispatch with 0ms delay.

---

## Testing Virtual Hardware in Software
You can simulate the physical wristband and test haptic packet reception without hardware by running:
```bash
python hardware/tools/hardware_simulator.py
```
