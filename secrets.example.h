/*
  Smart Irrigation Firmware Secrets Template
  =========================================
  1. Copy this file to `secrets.h` in the same directory as `esp32_irrigation_system.ino`.
  2. Fill in your local Wi-Fi credentials and device API token.
  3. NEVER commit `secrets.h` to version control (it is listed in `.gitignore`).
*/

#pragma once

// Wi-Fi network credentials
#define WIFI_SSID "YOUR_WIFI_SSID"
#define WIFI_PASSWORD "YOUR_WIFI_PASSWORD"

// Device control authentication token (minimum 16 random characters recommended)
// Must match the Device API Token configured in the Flutter app for direct LAN control.
#define DEVICE_API_TOKEN "CHANGE_ME_TO_A_STRONG_RANDOM_TOKEN"

// Optional allowed CORS origin for browser clients (use specific origin in production)
#define CORS_ALLOWED_ORIGIN "http://localhost"
