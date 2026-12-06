# Smart Haptic Alert System — Hardware Specification

## 1. Overview
The wearable haptic wristband provides tactile feedback alerts corresponding to environmental sound recognition performed by the Smart Haptic Alert System.

This hardware component is **decoupled** from the software mobile app and backend to ensure the software ecosystem runs with full fidelity, zero delay, and zero faults even when physical hardware is not attached.

---

## 2. Microcontroller Specifications
- **MCU**: Espressif ESP32-WROOM-32D / ESP32-C3
- **Clock**: 160 / 240 MHz Dual Core Xtensa 32-bit LX6
- **Wireless**: Bluetooth Low Energy (BLE) v4.2 / v5.0
- **Operating Voltage**: 3.3V DC (LDO regulated from 3.7V LiPo)

---

## 3. Pinout Configuration

| Component | Pin (ESP32) | Mode | Description |
|-----------|-------------|------|-------------|
| Vibration Motor (PWM) | GPIO 25 | Output | Direct drive via 2N2222 NPN transistor / MOSFET |
| DRV2605L SDA | GPIO 21 | I2C Data | Hardware I2C bus for DRV2605L Haptic Driver |
| DRV2605L SCL | GPIO 22 | I2C Clock | Hardware I2C bus for DRV2605L Haptic Driver |
| Status LED | GPIO 2 | Output | Connection & activity indicator (Blue) |
| Battery ADC | GPIO 34 | Input (ADC1) | Voltage divider (100kΩ / 100kΩ) for battery telemetry |

---

## 4. Haptic Actuator Options
1. **Linear Resonant Actuator (LRA)**:
   - High response time (< 15ms)
   - Sharp, crisp tactile sensations
   - Driven via Texas Instruments DRV2605L I2C controller
2. **Eccentric Rotating Mass (ERM)**:
   - High amplitude, continuous rumble
   - Driven via NPN/MOSFET PWM circuit with flyback diode (1N4148)

---

## 5. BLE GATT Services & Characteristics
- **Service UUID**: `4fafc201-1fb5-459e-8fcc-c5c9c331914b`
- **Characteristic UUID**: `beb5483e-36e1-4688-b7f5-ea07361b26a8`
- **Properties**: Write, Read, Notify

### Packet Payload Structure
| Byte Offset | Field | Type | Description |
|-------------|-------|------|-------------|
| 0 | Priority Level | `uint8` | 1 = Low, 2 = Medium, 3 = High |
| 1-4 | Duration | `uint32_le` | Pulse duration in milliseconds |
| 5..N | Alert ID | `string` | Correlation identifier (UUID) |

---

## 6. Haptic Vibration Patterns
- **High Priority (Emergency, Fire Alarm, Ambulance)**: 3x strong 250ms pulses, 120ms gap.
- **Medium Priority (Car Horn, Doorbell)**: 2x moderate 160ms pulses, 100ms gap.
- **Low Priority (Dog Bark, Ambient Notice)**: 1x gentle 120ms pulse.
