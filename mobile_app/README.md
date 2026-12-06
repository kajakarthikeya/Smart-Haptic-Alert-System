# Smart Haptic Alert System — Mobile App Prototype (`mobile_app/`)

## 1. Overview & Purpose
This mobile application is a standalone **User Interface (UI) prototype** for the **Smart Haptic Alert System**. It simulates how a wearable assistance companion app looks, feels, and operates on an Android smartphone for deaf and hard-of-hearing users or individuals in noise-polluted industrial environments who rely on visual and tactile cues.

> [!IMPORTANT]
> **UI-Only Prototype**: This application does **NOT** communicate with any backend server, AI inference engine, database, Bluetooth stack, ESP32 wristband, INMP441 microphone, or vibration motors. All states and data are simulated locally.

---

## 2. Technology Stack
- **Framework**: Flutter (SDK ^3.0.0, Material 3)
- **Language**: Dart (3.x)
- **Architecture**: Modular separation into `models/`, `data/`, `theme/`, `widgets/`, and `screens/`
- **State Management**: Built-in reactive `InheritedWidget` (`AppStateScope`) without external dependencies
- **Target OS**: Android (minSdk 21, compileSdk 36) and cross-platform desktop/web preview

---

## 3. Directory Structure
```text
mobile_app/
├── android/                   # Android build configuration & AndroidManifest
├── lib/
│   ├── data/
│   │   ├── app_state_scope.dart # Reactive in-memory UI state container
│   │   └── demo_data.dart     # Static demo alerts matching specifications
│   ├── models/
│   │   ├── alert_item.dart    # Alert data model & AlertPriority enum
│   │   ├── context_mode.dart  # ContextMode enum (Home, Road, Office)
│   │   └── sound_config.dart  # SoundConfig model & defaults for priority/thresholds
│   ├── screens/
│   │   ├── alert_history_screen.dart  # Alert history log with filter chips
│   │   ├── bluetooth_screen.dart      # Bluetooth UI placeholder & scan warning
│   │   ├── dashboard_screen.dart      # Hero dashboard with mode, sound, and priority
│   │   ├── main_shell.dart            # Persistent BottomNavigationBar
│   │   ├── mode_selection_screen.dart # Interactive Home/Road/Office selector
│   │   ├── settings_screen.dart       # Preferences & sensitivity controls
│   │   └── splash_screen.dart         # Animated brand splash screen
│   ├── theme/
│   │   └── app_theme.dart     # Centralized Material 3 Light & Dark themes
│   ├── widgets/
│   │   ├── alert_history_item.dart    # History list card
│   │   ├── connection_status.dart     # "Demo Mode" pill indicator
│   │   ├── mode_card.dart             # Selectable environment card
│   │   ├── priority_badge.dart        # HIGH / MEDIUM / LOW pill badge
│   │   ├── section_header.dart        # Section title typography
│   │   ├── sound_detection_card.dart  # Detected sound & confidence bar
│   │   └── status_card.dart           # Reusable elevation card container
│   └── main.dart              # Application entry point
├── test/
│   └── widget_test.dart       # UI smoke tests
├── analysis_options.yaml      # Dart linter configurations
└── pubspec.yaml               # Project dependencies
```

---

## 4. Available Screens & Features

### 1. Splash Screen (`screens/splash_screen.dart`)
- **Title**: Smart Haptic Alert System
- **Subtitle**: *"Environmental Sound Awareness"*
- **Animation**: Pulsing haptic icon animation with smooth scale/fade transition.
- Automatically transitions into the Main Shell after a brief delay.

### 2. Dashboard Screen (`screens/dashboard_screen.dart`)
- **Header**: "Smart Haptic Alert" with a persistent **"Demo Mode"** badge.
- **Current Mode Card**: Displays current mode (e.g., Home 🏠) with an interactive **"Change Mode"** button.
- **Detected Sound Card**:
  - Sound: **Doorbell**
  - AI Confidence: **94%** with progress bar
- **Priority Card**: Visually prominent **HIGH** priority badge (`#EF4444`) with haptic pattern description ("3x Strong Pulsed Vibration").
- **Alert Status**: "Alert Required — Immediate attention recommended".
- **Recent Alert**: Fast overview item showing `Doorbell • Home • 94% • High Priority • 10:42 AM`.

### 3. Mode Selection Screen (`screens/mode_selection_screen.dart`)
- Three full-width cards:
  - 🏠 **Home**: "Indoor home environment"
  - 🚗 **Road**: "Outdoor traffic environment"
  - 🏢 **Office**: "Workplace environment"
- Active mode shows an active badge, accented border, and check indicator.
- Tapping any card switches the app's local mode and updates the Dashboard immediately.

### 4. Alert History Screen (`screens/alert_history_screen.dart`)
- Scrollable chronological feed of simulated environmental alerts:
  - **Doorbell** (94%, Home, HIGH, 10:42 AM)
  - **Dog Bark** (89%, Home, MEDIUM, 10:38 AM)
  - **Car Horn** (92%, Road, HIGH, 10:31 AM)
  - **Fire Alarm** (97%, Office, HIGH, 09:54 AM)
  - **Ambulance** (91%, Road, HIGH, 09:40 AM)
- Filter chips: `All`, `High Priority`, `Home`, `Road`, `Office`.

### 5. Bluetooth Screen (`screens/bluetooth_screen.dart`)
- Visual mock for wearable pairing:
  - Status: **"Status: Not Connected"**
  - "No wearable device connected."
  - Card explaining ESP32 wristband haptic functionality.
  - **"Scan for Devices"** button: Displays an on-screen dialog/SnackBar stating:
    > *"Bluetooth functionality will be available in a future version."*
  - No native Bluetooth permissions or BLE stacks are invoked.

- **Alert Preferences**:
  - `Notifications` (Toggle)
  - `Alert Sound` (Toggle)
- **Appearance**:
  - `Dark Mode` (Toggle) — Dynamically switches the entire Flutter app between Light & Dark Material 3 themes.
- **Global Detection Threshold**:
  - Interactive slider & numeric display for fallback **Confidence Threshold** (50% - 95%, default: `70%`).
- **Per-Sound Customization**:
  - **Custom Priority Selection**: Change priority level independently for every sound class (`Doorbell`, `Ambulance`, `Car Horn`, `Fire Alarm`, `Dog Bark`) among `LOW` (1x gentle pulse), `MEDIUM` (2x medium pulse), and `HIGH` (3x strong pulse).
  - **Individual Confidence Threshold Sliders**: Adjust sensitivity cutoff independently from 50% (Sensitive) to 95% (Strict) with real-time percentage feedback.
  - **Reset All Option**: One-tap restoration of all sounds to factory default priorities and thresholds.
  - **Real-Time 0ms Dashboard Feedback**: The Dashboard sound simulation chips dynamically adapt vibration intensity, priority badges, and cutoff checks immediately upon configuration change.

### 7. Bottom Navigation Bar (`screens/main_shell.dart`)
- Persistent Material 3 `NavigationBar` with 4 destinations:
  1. `Home` (Dashboard)
  2. `Alerts` (History)
  3. `Bluetooth` (Wearable status)
  4. `Settings` (Preferences)

---

## 5. How to Run the App

### Prerequisites
- Flutter SDK 3.x installed and added to PATH.
- Android SDK or Google Chrome / Windows desktop runtime.

### Step 1: Navigate to Mobile App Directory
```bash
cd mobile_app
```

### Step 2: Fetch Packages
```bash
flutter pub get
```

### Step 3: Check Connected Devices
```bash
flutter devices
```

### Step 4: Run Application
To run on a connected Android phone or emulator:
```bash
flutter run
```
To run on Chrome or Windows desktop for immediate visual inspection:
```bash
flutter run -d chrome
# or
flutter run -d windows
```

---

## 6. How to Build Android APK

To build a standalone debug APK for sideloading onto an Android phone:
```bash
cd mobile_app
flutter build apk --debug --android-skip-build-dependency-validation
```

The output APK will be generated at:
```text
mobile_app/build/app/outputs/flutter-apk/app-debug.apk
```

> **Build Note**: Modern Flutter installations require Kotlin DSL (`build.gradle.kts`, `settings.gradle.kts`). The flag `--android-skip-build-dependency-validation` bypasses the Flutter tools Gradle version assertion when building against cached Gradle distributions.

---

## 7. Current Limitations & Prototype Boundaries
- **No Network Requests**: The app does not query FastAPI or web endpoints.
- **No Bluetooth Low Energy**: The scan button is purely a simulated placeholder.
- **Static Demo Data**: Sound events and history entries are defined in `lib/data/demo_data.dart`.
- **Local State Scope**: Changes to modes or settings persist only in memory for the current session.

---

## 8. Future Integration Roadmap
In subsequent phases:
1. **API Integration**: Connect to `http://<host>:8000/api/v1` to stream inference events from the Python backend.
2. **BLE Integration**: Implement `flutter_blue_plus` or native Android BLE services to pair with the ESP32 wristband and dispatch vibration motor commands.
3. **Audio Capture**: Stream mic data or trigger remote processing on edge devices.
