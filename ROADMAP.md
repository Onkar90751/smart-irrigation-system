# Roadmap

This roadmap outlines planned improvements for the **Smart Irrigation System** open-source project. Priorities may evolve based on contributor feedback and hardware testing.

## V2.0 (Current Release)
- Modular Flutter architecture (`models`, `services`, `controllers`, `ui`)
- Independent Demonstration Mode with fault/dry-soil simulation
- ESP32 primary + ESP8266 backward-compatible firmware with safe boot state, hysteresis, max-runtime cutoff, non-blocking ADC/DHT sampling, and token authentication
- Firebase Auth + least-privilege `database.rules.json`
- Offline reading cache and historical chart visualization
- Unit & widget test suite + GitHub Actions CI

## V2.1 (Near-Term)
- [ ] On-device hardware RTC / NTP schedule persistence inside ESP32 firmware (so schedules run even when the Flutter app is closed)
- [ ] Optional TLS / HTTPS reverse-proxy or mTLS guide for remote LAN deployments
- [ ] CSV / JSON export for historical soil moisture, temperature, humidity, and pump runtime logs
- [ ] Soil calibration wizard in the Flutter UI (dry-in-air / wet-in-water two-point calibration)

## V2.2 (Medium-Term)
- [ ] Multi-zone / multi-relay support (multiple valves per ESP32 controller)
- [ ] Weather-aware irrigation skip hooks using open weather APIs (e.g., Open-Meteo, no API key required)
- [ ] MQTT broker integration alongside direct HTTP and Firebase RTDB
- [ ] Optional float/ultrasonic reservoir level & flow-meter hardware profiles

## V3.0 (Long-Term)
- [ ] Multi-node LoRa / ESP-NOW sensor mesh gateway support
- [ ] Crop-specific moisture profile presets for students and agricultural researchers
- [ ] Localization (i18n) for regional agricultural languages
