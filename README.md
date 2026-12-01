# 🌱 Smart Irrigation System (V2.0)

An open-source, cross-platform Flutter application and ESP32/ESP8266 firmware suite for **automated soil moisture, temperature, and humidity monitoring and pump control**.

Built for **students, agricultural technology developers, researchers, and small-scale irrigation experiments**, the project includes an isolated **Demonstration Mode** so anyone can run, test, and study the full system without physical microcontrollers, irrigation relays, or Firebase credentials.

---

## Real-World Agricultural Use Cases

- **Small-scale greenhouses & polyhouses**: Maintain target root-zone moisture using hysteresis thresholds (`ON <= 30%`, `OFF >= 50%`) while monitoring ambient temperature and humidity.
- **Nursery beds & container gardens**: Prevent over-watering and dry-running pumps with configurable maximum pump runtime cutoffs and optional float-switch interlocks.
- **Agritech education & IoT labs**: Demonstrate closed-loop sensor feedback, ADC calibration, relay safety polarity, REST/Firebase telemetry, and fault handling safely in Demo Mode or on a benchtop breadboard.
- **Precision irrigation prototyping**: Log real-time moisture response curves (`fl_chart`) to evaluate soil wetting/drying rates across substrates.

---

## Verified Supported Features (V2.0)

### Flutter Application
- **Three Data Source Modes**:
  - **Demonstration Mode** (isolated simulated sensors & virtual pump with dry-soil, low-water, sensor-fault, and offline test toggles)
  - **ESP32 / ESP8266 Direct LAN Mode** (`GET /status`, authenticated `POST /control` & `POST /config`, bounded exponential backoff reconnection, subnet discovery on mobile/desktop)
  - **Firebase Realtime Database Mode** (authenticated via `firebase_auth` with least-privilege `database.rules.json`)
- **Real-Time Telemetry**: Soil moisture (%), raw ADC value, ambient temperature (°C), air humidity (%), pump state, and manual override countdown.
- **Configurable Thresholds & Hysteresis**: Interactive configuration of pump ON/OFF percentages (enforcing `>= 5%` hysteresis deadband) and max continuous runtime (`10–3600s`).
- **App-Managed Irrigation Schedules**: Time-of-day schedules persisted locally via `shared_preferences`. *(Note: app schedules dispatch commands while the app is running; autonomous offline scheduling on the microcontroller requires adding an RTC/NTP module.)*
- **Offline Caching & Warnings**: Caches the last valid hardware reading and historical series locally; surfaces alerts for dry soil, device disconnection, invalid sensor readings, safety lockouts, and optional low-water reservoir switches.
- **Responsive UI & Themes**: Adaptive layouts for mobile, tablet, and desktop with Light/Dark Material 3 themes and semantic accessibility labels.

### ESP32 / ESP8266 Firmware (`esp32_irrigation_system.ino`)
- **Dual-Board Support**: Targets **ESP32** (primary) with backward-compatible **ESP8266 (NodeMCU)** pin definitions.
- **Safe Boot State**: Drives the relay pin to its inactive logic level *before* enabling `OUTPUT` mode so active-LOW relays do not pulse ON at power-up.
- **Non-Blocking Sensor Sampling**: Circular-averaged ADC soil sampling and interval-cached DHT readings without blocking HTTP handling.
- **Safety Interlocks**: Invalid sensor reading detection, configurable maximum continuous pump runtime cutoff, and optional float-switch low-water interlock.
- **Command Security**: Bearer / `X-API-Key` token validation using constant-time comparison, rate limiting, and `cmd_id` deduplication.
- **Reliable Wi-Fi Reconnection**: Non-blocking bounded exponential backoff (`5s` to `60s`) with AP setup fallback.

> **Hardware Caveat**: Features such as reservoir low-water cutoff (`WATER_LEVEL_PIN`) and wire-fault bounds (`ENABLE_SOIL_WIRE_FAULT_CHECK`) are disabled by default and require installing/enabling the corresponding physical sensor hardware.

---

## System Architecture

```
+-------------------------------------------------------------------+
|                     Flutter Client (Web / Android)                |
|  +---------------+  +------------------+  +--------------------+  |
|  | Demo Backend  |  | ESP Direct HTTP  |  | Firebase RTDB      |  |
|  | (Isolated)    |  | (Bearer / Key)   |  | (Firebase Auth)    |  |
|  +---------------+  +------------------+  +--------------------+  |
|          \                   |                     /              |
|           +------------------+--------------------+               |
|                              v                                    |
|           DashboardController + SharedPreferences Cache           |
+-------------------------------------------------------------------+
                               |
                LAN HTTP (JSON + Token Auth)
                               v
+-------------------------------------------------------------------+
|                ESP32 / ESP8266 Controller Firmware                |
|  - Non-blocking ADC soil sampling + DHT22/DHT11 cached reads      |
|  - Hysteresis auto-control + 30s manual override + max runtime    |
|  - Safe boot relay off + sensor fault lockout                     |
+-------------------------------------------------------------------+
         |                     |                      |
         v                     v                      v
  Soil Moisture            DHT22 / DHT11         Relay Module
  Sensor (Analog)          Temp & Humidity       -> Water Pump
```

---

## Hardware Requirements & Wiring Diagram

### Components
- **Microcontroller**: ESP32 DevKit v1 (primary) or ESP8266 NodeMCU v2 (compatible)
- **Soil Moisture Sensor**: Capacitive (recommended for corrosion resistance) or resistive analog probe
- **Temperature & Humidity Sensor**: DHT22 (ESP32) or DHT11 (ESP8266) with 4.7k–10kΩ pull-up resistor if bare sensor
- **Relay Module**: 1-channel opto-isolated relay module (`RELAY_ACTIVE_LOW = true` default)
- **Water Pump**: 5V/12V DC submersible pump + dedicated external power supply (never power motors directly from ESP GPIO/3.3V pins)
- **Optional**: Float level switch for reservoir low-water cutoff

### ESP32 Wiring Diagram (Preserved Pin Assignments)

```text
  ESP32 DevKit                     Peripherals
  +-------------+
  |      GPIO34 |<---------------- Soil Moisture Sensor (Analog OUT)
  |      GPIO15 |<---------------- DHT22 Data Pin
  |      GPIO27 |----------------> Relay Module IN (Pump Control)
  |      GPIO35 |<-- (Optional) -- Reservoir Float Switch (to GND)
  |        3.3V |----------------> Sensors VCC (check sensor voltage!)
  |         GND |----------------> Common GND (Sensors + Relay GND)
  +-------------+
                                   External Pump PSU (+) ---> Relay COM
                                   Relay NO ----------------> Pump (+)
                                   Pump (-) ----------------> PSU (-)
```

### ESP8266 NodeMCU Pin Mapping (Backward-Compatible)
- Soil Moisture Sensor: `A0`
- DHT11 Data: `D2` (`GPIO4`)
- Relay Control: `D1` (`GPIO5`)

---

## Installation & Setup

### Prerequisites
- **Flutter SDK** `>= 3.4.0` ([Install Flutter](https://docs.flutter.dev/get-started/install))
- **Git**
- **Android Studio / SDK** (only for Android builds)
- **Arduino IDE or Arduino CLI** (only for flashing ESP32/ESP8266 hardware)

### Platform Setup (Windows, Linux, macOS)

1. **Clone the repository**
   ```bash
   git clone https://github.com/laxmanbirajdar/smart-irrigation-system.git
   cd smart-irrigation-system
   ```

2. **Install Flutter dependencies**
   ```bash
   flutter pub get
   ```

3. **Run immediately in Demonstration Mode (no hardware or Firebase needed)**
   - **Windows**: `flutter run -d chrome` or `flutter run -d windows`
   - **Linux**: `flutter run -d chrome` or `flutter run -d linux`
   - **macOS**: `flutter run -d chrome` or `flutter run -d macos`
   - **Android**: `flutter run -d android`

---

## Demonstration Mode

When Firebase compile-time configuration is not provided, the app **automatically starts in Demonstration Mode**:
- Displays a clear **DEMONSTRATION MODE** banner and badge.
- Generates realistic simulated soil moisture, temperature, and humidity curves completely isolated from physical hardware and local hardware caches.
- Provides interactive simulation chips in the banner:
  - **Simulate Dry Soil (18%)** to observe automatic irrigation turn ON and stop at the target OFF threshold.
  - **Low Water Fault** & **Soil Sensor Fault** to verify safety lockout alerts and pump blocking.
  - **Simulate Offline** to test offline connection indicators.

---

## ESP32 / ESP8266 Firmware Setup

1. Copy `secrets.example.h` to `secrets.h` (gitignored):
   ```bash
   cp secrets.example.h secrets.h
   ```
2. Edit `secrets.h` with your Wi-Fi SSID, password, strong random `DEVICE_API_TOKEN` (16+ chars), and `CORS_ALLOWED_ORIGIN`.
3. Open `esp32_irrigation_system.ino` in Arduino IDE (install **DHT sensor library** and **Adafruit Unified Sensor**), select your ESP32 or ESP8266 board, and upload.
4. Note the device IP address from Serial Monitor (`115200` baud).
5. In the Flutter app, open **System Configuration** (tune icon), select **ESP LAN**, enter `http://<DEVICE_IP>`, and enter the matching `DEVICE_API_TOKEN`.

---

## Firebase Configuration & Security

This repository never stores production Firebase API keys. To enable Firebase Realtime Database mode:

1. Create a Firebase project and enable **Authentication** (Anonymous or Email/Password) and **Realtime Database**.
2. Deploy the least-privilege security rules included in [`database.rules.json`](database.rules.json):
   ```bash
   firebase deploy --only database
   ```
   These rules require `auth != null` and validate numeric ranges (`soil_percent` `0..100`, `soil_raw` `0..4095`, `temp` `-40..85`, `hum` `0..100`, `pump` `'ON'|'OFF'`).
3. Supply your Firebase options either via:
   - **Option A (`--dart-define`)**:
     ```bash
     flutter run -d chrome \
       --dart-define=FIREBASE_API_KEY=your_api_key \
       --dart-define=FIREBASE_APP_ID=your_app_id \
       --dart-define=FIREBASE_MESSAGING_SENDER_ID=your_sender_id \
       --dart-define=FIREBASE_PROJECT_ID=your_project_id \
       --dart-define=FIREBASE_DATABASE_URL=https://your-project-default-rtdb.firebaseio.com \
       --dart-define=FIREBASE_RTDB_ROOT=devices/default
     ```
   - **Option B (`flutterfire configure`)**: Copy [`lib/firebase_options.example.dart`](lib/firebase_options.example.dart) to `lib/firebase_options.dart` (gitignored) or run `flutterfire configure` and wire it in `main.dart` locally.

See [`SECURITY.md`](SECURITY.md) for full deployment security guidance and vulnerability reporting.

---

## Testing

Run formatting, static analysis, automated unit/widget tests, and builds locally:

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build web
flutter build apk --debug
```

All automated tests under [`test/`](test/) use mocked HTTP clients and in-memory stores—they verify app logic and UI behavior without requiring physical ESP32 hardware.

---

## Troubleshooting

| Symptom | Cause | Resolution |
| --- | --- | --- |
| App starts in Demo Mode | No `--dart-define=FIREBASE_API_KEY=...` supplied | Expected behavior for zero-config startup; switch to **ESP LAN** in Settings or pass Firebase `--dart-define` flags |
| `401 unauthorized` on `/control` | Missing or mismatched `DEVICE_API_TOKEN` | Ensure Flutter Settings `Device API Token` matches `DEVICE_API_TOKEN` in `secrets.h` |
| Pump clicks ON at ESP boot | Incorrect relay polarity | Verify `RELAY_ACTIVE_LOW` in `esp32_irrigation_system.ino` (`true` for active-LOW opto relays) |
| Browser blocks LAN HTTP calls | Mixed-content or CORS restriction | Set `CORS_ALLOWED_ORIGIN` in `secrets.h` to your web origin, or run the native Android/Desktop app on the same LAN |
| `Safety Lockout Active` | Max runtime exceeded, low water, or invalid soil reading | Inspect sensor wiring and water tank, then tap **Clear Lockout** |

---

## Contributing & Acknowledgements

Contributions are welcome! Please read [`CONTRIBUTING.md`](CONTRIBUTING.md) and [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) before opening a Pull Request.

### Original Contributors
- **@laxmanbirajdar** — Repository maintainer and initial Flutter IDP project setup.
- **@Onkar90751** (`BOSS9075`) — Core Flutter irrigation dashboard, ESP firmware, Firebase integration, and V2.0 architecture.

---

## License

This project is licensed under the **MIT License** — see [`LICENSE`](LICENSE) for full details.
