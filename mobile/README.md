# Smart Haptic Alert System — Mobile Interface Subsystem

## Overview
The mobile interface is a high-performance cross-platform Flutter application supporting **Android**, **Web**, and **Windows Desktop**.

> [!TIP]
> The complete Flutter project source code is organized under [`mobile_app/`](../mobile_app).

---

## Key Capabilities
- **Zero Time Delay**: Instantaneous launch and frame transitions. No artificial timers or blocking operations.
- **Decoupled Hardware Integration**: Hardware integration is kept strictly apart. The mobile app operates with 100% functionality in standalone software mode or virtual wearable loopback mode.
- **Live Sound Simulation**: Simulate any of the 5 target sounds (Ambulance, Car Horn, Fire Alarm, Doorbell, Dog Bark) with 0ms delay.
- **Tactile & Visual Haptic Testing**: Test and visualize haptic vibration patterns (1x, 2x, 3x pulses) with built-in device haptic feedback.
- **Multi-Platform Deployment**:
  - Android APK (`mobile_app/build/app/outputs/flutter-apk/app-debug.apk`)
  - Web Browser (`flutter run -d chrome`)
  - Windows Desktop (`flutter run -d windows`)

---

## Quick Launch Commands
```bash
# Launch mobile app in Chrome (Instant Web Mode)
cd mobile_app
flutter run -d chrome

# Launch on Windows Desktop
cd mobile_app
flutter run -d windows

# Build Android APK
cd mobile_app
flutter build apk --debug
```
