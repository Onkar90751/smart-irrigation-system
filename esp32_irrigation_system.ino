/*
  Smart Irrigation System Firmware (ESP32 Primary / ESP8266 Compatible)
  ======================================================================

  Preserved Hardware Pin Assignments:
  - ESP32:
      * Soil Moisture Sensor -> GPIO34 (ADC1_CH6, 12-bit 0..4095)
      * DHT22 Temp/Humidity  -> GPIO15
      * Water Pump Relay     -> GPIO27
      * Optional Float Level -> Disabled (-1) by default (requires float switch)
  - ESP8266 (NodeMCU backward-compatible):
      * Soil Moisture Sensor -> A0 (10-bit 0..1023)
      * DHT11 Temp/Humidity  -> D2 (GPIO4)
      * Water Pump Relay     -> D1 (GPIO5)

  Security & Safety Features:
  - Safe boot relay state (writes inactive level before pinMode OUTPUT)
  - Separate gitignored `secrets.h` configuration (see `secrets.example.h`)
  - Authenticated `/control` and `/config` endpoints (Bearer / X-API-Key)
  - Rate-limited and deduplicated pump commands with JSON acknowledgements
  - Non-blocking sensor sampling (circular ADC buffer + cached DHT intervals)
  - Sensor fault detection (forces pump OFF on invalid readings)
  - Configurable moisture thresholds with enforced hysteresis
  - Configurable maximum continuous pump runtime safety cutoff
  - Bounded exponential backoff Wi-Fi reconnection
*/

#include <Arduino.h>
#include <DHT.h>

#if defined(ESP32)
  #include <WiFi.h>
  #include <WebServer.h>
  #define BOARD_NAME "ESP32"
  #define SOIL_PIN 34
  #define DHTPIN 15
  #define DHTTYPE DHT22
  #define RELAY_PIN 27
  #define ADC_MAX_VALUE 4095
  #define DEFAULT_SOIL_WET 1200
  #define DEFAULT_SOIL_DRY 3500
  WebServer server(80);
#elif defined(ESP8266)
  #include <ESP8266WiFi.h>
  #include <ESP8266WebServer.h>
  #define BOARD_NAME "ESP8266"
  #define SOIL_PIN A0
  #define DHTPIN D2
  #define DHTTYPE DHT11
  #define RELAY_PIN D1
  #define ADC_MAX_VALUE 1023
  #define DEFAULT_SOIL_WET 300
  #define DEFAULT_SOIL_DRY 1023
  ESP8266WebServer server(80);
#else
  #error "Unsupported board: target ESP32 or ESP8266."
#endif

// Load local secrets if present; otherwise compile in safe simulator defaults.
#if defined(__has_include)
  #if __has_include("secrets.h")
    #include "secrets.h"
    #define HAS_LOCAL_SECRETS 1
  #endif
#endif

#ifndef HAS_LOCAL_SECRETS
  #define HAS_LOCAL_SECRETS 0
  #define WIFI_SSID "Wokwi-GUEST"
  #define WIFI_PASSWORD ""
  #define DEVICE_API_TOKEN ""
  #define CORS_ALLOWED_ORIGIN "http://localhost"
#endif

#ifndef RELAY_ACTIVE_LOW
  #define RELAY_ACTIVE_LOW true
#endif

// Optional water-level float switch (-1 = not connected/disabled).
// Set to an available digital GPIO (e.g., 35 on ESP32) if hardware is installed.
#ifndef WATER_LEVEL_PIN
  #define WATER_LEVEL_PIN -1
#endif
#ifndef WATER_LEVEL_LOW_STATE
  #define WATER_LEVEL_LOW_STATE LOW
#endif

// Optional ADC fault-bound detection for open/shorted analog sensor wires.
// Keep false for Wokwi potentiometers that intentionally sweep full 0..ADC_MAX.
#ifndef ENABLE_SOIL_WIRE_FAULT_CHECK
  #define ENABLE_SOIL_WIRE_FAULT_CHECK false
#endif
#define SOIL_WIRE_FAULT_MIN 10
#define SOIL_WIRE_FAULT_MAX (ADC_MAX_VALUE - 10)

// Timing constants (milliseconds)
const unsigned long SOIL_SAMPLE_INTERVAL_MS = 200;
const unsigned long DHT_READ_INTERVAL_MS = 2500;
const unsigned long AUTO_CHECK_INTERVAL_MS = 2000;
const unsigned long OVERRIDE_DURATION_MS = 30000;
const unsigned long MIN_COMMAND_INTERVAL_MS = 800;
const unsigned long WIFI_CONNECT_TIMEOUT_MS = 15000;
const unsigned long WIFI_BACKOFF_BASE_MS = 5000;
const unsigned long WIFI_BACKOFF_MAX_MS = 60000;
const unsigned long STATUS_LOG_INTERVAL_MS = 15000;

// Hysteresis & calibration bounds
const int MIN_HYSTERESIS_GAP = 5;
const int SOIL_SAMPLE_WINDOW = 5;

// Sensor and peripheral objects
DHT dht(DHTPIN, DHTTYPE);

// Calibration & irrigation configuration (runtime configurable via /config)
int soilWetValue = DEFAULT_SOIL_WET;
int soilDryValue = DEFAULT_SOIL_DRY;
int onThreshold = 30;               // Turn ON when soil moisture <= 30%
int offThreshold = 50;              // Turn OFF when soil moisture >= 50%
unsigned long maxPumpRuntimeMs = 300000; // 5 minutes safety cutoff
bool autoModeEnabled = true;

// Runtime state
bool pumpState = false;
bool manualOverride = false;
bool safetyLockout = false;
String lockoutReason = "";
unsigned long overrideStartMs = 0;
unsigned long pumpStartMs = 0;
unsigned long totalPumpOnMs = 0;

// Sensor state (non-blocking circular buffer + cached DHT)
int soilSamples[SOIL_SAMPLE_WINDOW] = {0};
int soilSampleCount = 0;
int soilSampleIndex = 0;
int latestSoilRaw = 0;
int latestSoilPercent = 0;
bool soilValid = false;

float latestTempC = NAN;
float latestHumidity = NAN;
bool dhtValid = false;
bool waterLow = false;

// Timers & command deduplication
unsigned long lastSoilSampleMs = 0;
unsigned long lastDhtReadMs = 0;
unsigned long lastAutoCheckMs = 0;
unsigned long lastStatusLogMs = 0;
unsigned long lastCommandMs = 0;
unsigned long commandSequence = 0;
String lastAckId = "";

// Wi-Fi reconnection state
bool apFallbackActive = false;
unsigned long lastWifiAttemptMs = 0;
unsigned long currentWifiBackoffMs = WIFI_BACKOFF_BASE_MS;

// ---------------------------------------------------------------------------
// Utility & Security Helpers
// ---------------------------------------------------------------------------

bool constantTimeEquals(const String& a, const String& b) {
  if (a.length() == 0 || a.length() != b.length()) {
    return false;
  }
  unsigned char diff = 0;
  for (size_t i = 0; i < a.length(); i++) {
    diff |= static_cast<unsigned char>(a[i]) ^ static_cast<unsigned char>(b[i]);
  }
  return diff == 0;
}

bool isConfiguredTokenPlaceholder(const String& token) {
  return token.length() == 0 || token == "CHANGE_ME_TO_A_STRONG_RANDOM_TOKEN";
}

bool isAuthorizedRequest() {
  const String expectedToken = String(DEVICE_API_TOKEN);

  // If secrets.h was provided, require a strong non-placeholder token.
  if (HAS_LOCAL_SECRETS && isConfiguredTokenPlaceholder(expectedToken)) {
    return false;
  }

  // In simulator-only mode (no secrets.h and empty token), allow local testing.
  if (!HAS_LOCAL_SECRETS && expectedToken.length() == 0) {
    return true;
  }

  String bearer = server.header("Authorization");
  if (bearer.startsWith("Bearer ")) {
    bearer = bearer.substring(7);
    bearer.trim();
    if (constantTimeEquals(bearer, expectedToken)) {
      return true;
    }
  }

  String apiKey = server.header("X-API-Key");
  apiKey.trim();
  if (constantTimeEquals(apiKey, expectedToken)) {
    return true;
  }

  return false;
}

void sendCorsHeaders() {
  server.sendHeader("Access-Control-Allow-Origin", CORS_ALLOWED_ORIGIN);
  server.sendHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  server.sendHeader("Access-Control-Allow-Headers", "Content-Type, Authorization, X-API-Key");
}

void sendJsonResponse(int code, const String& json) {
  sendCorsHeaders();
  server.sendHeader("Cache-Control", "no-store");
  server.send(code, "application/json", json);
}

// ---------------------------------------------------------------------------
// Relay & Safety Control
// ---------------------------------------------------------------------------

void writeRelayPin(bool on) {
  if (RELAY_ACTIVE_LOW) {
    digitalWrite(RELAY_PIN, on ? LOW : HIGH);
  } else {
    digitalWrite(RELAY_PIN, on ? HIGH : LOW);
  }
}

void setPump(bool state, const char* reason) {
  const unsigned long now = millis();
  if (state == pumpState) {
    return;
  }

  if (state) {
    // Refuse to energize pump during safety lockout, invalid soil, or low water.
    if (safetyLockout || !soilValid || waterLow) {
      writeRelayPin(false);
      pumpState = false;
      Serial.println(String("[SAFETY] Blocked pump ON (") + reason + ")");
      return;
    }
    pumpStartMs = now;
  } else if (pumpState) {
    totalPumpOnMs += (now - pumpStartMs);
  }

  pumpState = state;
  writeRelayPin(state);
  Serial.println(String("[PUMP] ") + (state ? "ON" : "OFF") + " reason=" + reason);
}

void triggerSafetyLockout(const String& reason) {
  safetyLockout = true;
  lockoutReason = reason;
  manualOverride = false;
  setPump(false, "safety_lockout");
  Serial.println("[SAFETY LOCKOUT] " + reason);
}

// ---------------------------------------------------------------------------
// Non-blocking Sensor Measurements & Calibration
// ---------------------------------------------------------------------------

int convertRawToPercent(int raw) {
  if (soilWetValue == soilDryValue) {
    return 0;
  }
  if (soilWetValue < soilDryValue) {
    int clamped = constrain(raw, soilWetValue, soilDryValue);
    return map(clamped, soilDryValue, soilWetValue, 0, 100);
  }
  int clamped = constrain(raw, soilDryValue, soilWetValue);
  return map(clamped, soilWetValue, soilDryValue, 0, 100);
}

void sampleSoilNonBlocking(unsigned long now) {
  if ((now - lastSoilSampleMs) < SOIL_SAMPLE_INTERVAL_MS) {
    return;
  }
  lastSoilSampleMs = now;

  int raw = analogRead(SOIL_PIN);
  soilSamples[soilSampleIndex] = raw;
  soilSampleIndex = (soilSampleIndex + 1) % SOIL_SAMPLE_WINDOW;
  if (soilSampleCount < SOIL_SAMPLE_WINDOW) {
    soilSampleCount++;
  }

  long sum = 0;
  for (int i = 0; i < soilSampleCount; i++) {
    sum += soilSamples[i];
  }
  latestSoilRaw = static_cast<int>(sum / soilSampleCount);

  bool hardwareRangeValid = (latestSoilRaw >= 0 && latestSoilRaw <= ADC_MAX_VALUE);
  bool wireValid = true;
  if (ENABLE_SOIL_WIRE_FAULT_CHECK) {
    wireValid = (latestSoilRaw >= SOIL_WIRE_FAULT_MIN && latestSoilRaw <= SOIL_WIRE_FAULT_MAX);
  }

  soilValid = hardwareRangeValid && wireValid;
  if (soilValid) {
    latestSoilPercent = convertRawToPercent(latestSoilRaw);
  } else {
    latestSoilPercent = 0;
    if (pumpState) {
      triggerSafetyLockout("invalid_soil_sensor");
    }
  }
}

void sampleDhtNonBlocking(unsigned long now) {
  if ((now - lastDhtReadMs) < DHT_READ_INTERVAL_MS) {
    return;
  }
  lastDhtReadMs = now;

  float h = dht.readHumidity();
  float t = dht.readTemperature();

  bool valid = !isnan(h) && !isnan(t) && t >= -40.0f && t <= 85.0f && h >= 0.0f && h <= 100.0f;
  dhtValid = valid;
  if (valid) {
    latestTempC = t;
    latestHumidity = h;
  }
}

void sampleWaterLevel() {
#if WATER_LEVEL_PIN >= 0
  waterLow = (digitalRead(WATER_LEVEL_PIN) == WATER_LEVEL_LOW_STATE);
  if (waterLow && pumpState) {
    triggerSafetyLockout("low_water_reservoir");
  }
#else
  waterLow = false;
#endif
}

// ---------------------------------------------------------------------------
// JSON Serialization & HTTP Handlers
// ---------------------------------------------------------------------------

String buildStatusJson() {
  const unsigned long now = millis();
  unsigned long currentRunSec = pumpState ? ((now - pumpStartMs) / 1000UL) : 0;
  unsigned long overrideRemainingSec = 0;
  if (manualOverride && (now - overrideStartMs) < OVERRIDE_DURATION_MS) {
    overrideRemainingSec = (OVERRIDE_DURATION_MS - (now - overrideStartMs)) / 1000UL;
  }

  String json = "{";
  json += "\"board\":\"" + String(BOARD_NAME) + "\",";
  json += "\"soil_raw\":" + String(latestSoilRaw) + ",";
  json += "\"soil_percent\":" + String(latestSoilPercent) + ",";
  json += "\"soil_valid\":" + String(soilValid ? "true" : "false") + ",";
  json += "\"temp\":" + (dhtValid ? String(latestTempC, 1) : String("null")) + ",";
  json += "\"hum\":" + (dhtValid ? String(latestHumidity, 1) : String("null")) + ",";
  json += "\"dht_valid\":" + String(dhtValid ? "true" : "false") + ",";
  json += "\"water_level_sensor_enabled\":" + String(WATER_LEVEL_PIN >= 0 ? "true" : "false") + ",";
  json += "\"water_low\":" + String(waterLow ? "true" : "false") + ",";
  json += "\"pump\":" + String(pumpState ? "true" : "false") + ",";
  json += "\"pump_status\":\"" + String(pumpState ? "ON" : "OFF") + "\",";
  json += "\"auto_mode\":" + String(autoModeEnabled ? "true" : "false") + ",";
  json += "\"override\":" + String(manualOverride ? "true" : "false") + ",";
  json += "\"override_remaining_sec\":" + String(overrideRemainingSec) + ",";
  json += "\"safety_lockout\":" + String(safetyLockout ? "true" : "false") + ",";
  json += "\"lockout_reason\":\"" + lockoutReason + "\",";
  json += "\"on_threshold\":" + String(onThreshold) + ",";
  json += "\"off_threshold\":" + String(offThreshold) + ",";
  json += "\"soil_wet_value\":" + String(soilWetValue) + ",";
  json += "\"soil_dry_value\":" + String(soilDryValue) + ",";
  json += "\"max_runtime_sec\":" + String(maxPumpRuntimeMs / 1000UL) + ",";
  json += "\"current_run_sec\":" + String(currentRunSec) + ",";
  json += "\"total_runtime_sec\":" + String((totalPumpOnMs / 1000UL) + currentRunSec) + ",";
  json += "\"wifi_connected\":" + String(WiFi.status() == WL_CONNECTED ? "true" : "false") + ",";
  json += "\"ip\":\"" + (WiFi.status() == WL_CONNECTED ? WiFi.localIP().toString() : WiFi.softAPIP().toString()) + "\",";
  json += "\"rssi\":" + String(WiFi.status() == WL_CONNECTED ? WiFi.RSSI() : 0) + ",";
  json += "\"uptime_sec\":" + String(now / 1000UL);
  json += "}";
  return json;
}

void handleStatus() {
  sendJsonResponse(200, buildStatusJson());
}

void handleControl() {
  if (!isAuthorizedRequest()) {
    sendJsonResponse(401, "{\"ok\":false,\"error\":\"unauthorized\"}");
    return;
  }

  const unsigned long now = millis();
  if ((now - lastCommandMs) < MIN_COMMAND_INTERVAL_MS) {
    sendJsonResponse(429, "{\"ok\":false,\"error\":\"rate_limited\"}");
    return;
  }

  // Optional command deduplication via cmd_id query parameter
  if (server.hasArg("cmd_id")) {
    String cmdId = server.arg("cmd_id");
    if (cmdId.length() > 0 && cmdId == lastAckId) {
      String dupJson = "{\"ok\":true,\"deduplicated\":true,\"ack_id\":\"" + lastAckId + "\",\"pump\":" +
                       String(pumpState ? "true" : "false") + "}";
      sendJsonResponse(200, dupJson);
      return;
    }
    lastAckId = cmdId;
  } else {
    commandSequence++;
    lastAckId = "seq_" + String(commandSequence);
  }

  if (server.hasArg("clear_lockout") && server.arg("clear_lockout") == "1") {
    safetyLockout = false;
    lockoutReason = "";
    lastCommandMs = now;
    sendJsonResponse(200, "{\"ok\":true,\"safety_lockout\":false,\"ack_id\":\"" + lastAckId + "\"}");
    return;
  }

  if (server.hasArg("auto")) {
    String autoArg = server.arg("auto");
    if (autoArg == "1" || autoArg == "true") {
      autoModeEnabled = true;
      manualOverride = false;
      lastCommandMs = now;
      sendJsonResponse(200, "{\"ok\":true,\"auto_mode\":true,\"ack_id\":\"" + lastAckId + "\"}");
      return;
    } else if (autoArg == "0" || autoArg == "false") {
      autoModeEnabled = false;
      setPump(false, "auto_disabled");
      lastCommandMs = now;
      sendJsonResponse(200, "{\"ok\":true,\"auto_mode\":false,\"pump\":false,\"ack_id\":\"" + lastAckId + "\"}");
      return;
    }
  }

  if (!server.hasArg("pump")) {
    sendJsonResponse(400, "{\"ok\":false,\"error\":\"missing_pump_param\"}");
    return;
  }

  String pumpArg = server.arg("pump");
  if (pumpArg == "1" || pumpArg == "true") {
    if (safetyLockout) {
      sendJsonResponse(409, "{\"ok\":false,\"error\":\"safety_lockout\",\"reason\":\"" + lockoutReason + "\"}");
      return;
    }
    if (!soilValid) {
      sendJsonResponse(409, "{\"ok\":false,\"error\":\"invalid_soil_sensor\"}");
      return;
    }
    if (waterLow) {
      sendJsonResponse(409, "{\"ok\":false,\"error\":\"low_water_reservoir\"}");
      return;
    }
    lastCommandMs = now;
    manualOverride = true;
    overrideStartMs = now;
    setPump(true, "manual_command");
    String ack = "{\"ok\":true,\"pump\":" + String(pumpState ? "true" : "false") +
                 ",\"override\":true,\"override_sec\":" + String(OVERRIDE_DURATION_MS / 1000UL) +
                 ",\"ack_id\":\"" + lastAckId + "\"}";
    sendJsonResponse(200, ack);
    return;
  }

  if (pumpArg == "0" || pumpArg == "false") {
    lastCommandMs = now;
    manualOverride = true;
    overrideStartMs = now;
    setPump(false, "manual_command");
    String ack = "{\"ok\":true,\"pump\":false,\"override\":true,\"override_sec\":" +
                 String(OVERRIDE_DURATION_MS / 1000UL) + ",\"ack_id\":\"" + lastAckId + "\"}";
    sendJsonResponse(200, ack);
    return;
  }

  sendJsonResponse(400, "{\"ok\":false,\"error\":\"invalid_pump_value\"}");
}

void handleConfig() {
  if (!isAuthorizedRequest()) {
    sendJsonResponse(401, "{\"ok\":false,\"error\":\"unauthorized\"}");
    return;
  }

  int nextOn = server.hasArg("on_threshold") ? server.arg("on_threshold").toInt() : onThreshold;
  int nextOff = server.hasArg("off_threshold") ? server.arg("off_threshold").toInt() : offThreshold;
  int nextWet = server.hasArg("soil_wet") ? server.arg("soil_wet").toInt() : soilWetValue;
  int nextDry = server.hasArg("soil_dry") ? server.arg("soil_dry").toInt() : soilDryValue;
  long nextMaxRunSec = server.hasArg("max_runtime_sec") ? server.arg("max_runtime_sec").toInt() : static_cast<long>(maxPumpRuntimeMs / 1000UL);

  if (nextOn < 5 || nextOn > 85 || nextOff < 10 || nextOff > 95 || (nextOff - nextOn) < MIN_HYSTERESIS_GAP) {
    sendJsonResponse(400, "{\"ok\":false,\"error\":\"invalid_thresholds_require_5pct_hysteresis\"}");
    return;
  }
  if (nextWet < 0 || nextWet > ADC_MAX_VALUE || nextDry < 0 || nextDry > ADC_MAX_VALUE || nextWet == nextDry) {
    sendJsonResponse(400, "{\"ok\":false,\"error\":\"invalid_calibration_values\"}");
    return;
  }
  if (nextMaxRunSec < 10 || nextMaxRunSec > 3600) {
    sendJsonResponse(400, "{\"ok\":false,\"error\":\"invalid_max_runtime_sec_10_to_3600\"}");
    return;
  }

  onThreshold = nextOn;
  offThreshold = nextOff;
  soilWetValue = nextWet;
  soilDryValue = nextDry;
  maxPumpRuntimeMs = static_cast<unsigned long>(nextMaxRunSec) * 1000UL;

  sendJsonResponse(200, "{\"ok\":true,\"on_threshold\":" + String(onThreshold) +
                        ",\"off_threshold\":" + String(offThreshold) +
                        ",\"max_runtime_sec\":" + String(maxPumpRuntimeMs / 1000UL) + "}");
}

// ---------------------------------------------------------------------------
// Wi-Fi Management with Bounded Backoff
// ---------------------------------------------------------------------------

void connectWiFiInitial() {
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.print("Connecting to Wi-Fi");

  unsigned long startMs = millis();
  while (WiFi.status() != WL_CONNECTED && (millis() - startMs) < WIFI_CONNECT_TIMEOUT_MS) {
    delay(250);
    Serial.print(".");
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    apFallbackActive = false;
    currentWifiBackoffMs = WIFI_BACKOFF_BASE_MS;
    Serial.println("Wi-Fi connected. IP: " + WiFi.localIP().toString());
  } else {
    Serial.println("Wi-Fi connection timed out. Starting AP fallback (ESP-Irrigation-Setup).");
    apFallbackActive = true;
    WiFi.mode(WIFI_AP_STA);
    WiFi.softAP("ESP-Irrigation-Setup");
    lastWifiAttemptMs = millis();
  }
}

void maintainWiFiConnection(unsigned long now) {
  if (WiFi.status() == WL_CONNECTED) {
    if (apFallbackActive) {
      apFallbackActive = false;
      WiFi.softAPdisconnect(true);
      WiFi.mode(WIFI_STA);
      Serial.println("Wi-Fi reconnected. IP: " + WiFi.localIP().toString());
    }
    currentWifiBackoffMs = WIFI_BACKOFF_BASE_MS;
    return;
  }

  if ((now - lastWifiAttemptMs) >= currentWifiBackoffMs) {
    lastWifiAttemptMs = now;
    Serial.println("Wi-Fi disconnected. Reconnecting (backoff " + String(currentWifiBackoffMs / 1000UL) + "s)...");
    WiFi.disconnect(false);
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
    currentWifiBackoffMs = min(currentWifiBackoffMs * 2UL, WIFI_BACKOFF_MAX_MS);
  }
}

// ---------------------------------------------------------------------------
// Arduino Setup & Loop
// ---------------------------------------------------------------------------

void setup() {
  // CRITICAL: Drive relay to inactive level BEFORE enabling OUTPUT mode.
  writeRelayPin(false);
  pinMode(RELAY_PIN, OUTPUT);
  writeRelayPin(false);

#if WATER_LEVEL_PIN >= 0
  pinMode(WATER_LEVEL_PIN, INPUT_PULLUP);
#endif

  Serial.begin(115200);
  delay(50);

  Serial.println("\n=== Smart Irrigation Firmware V2.0 (" + String(BOARD_NAME) + ") ===");
  if (!HAS_LOCAL_SECRETS) {
    Serial.println("[WARNING] secrets.h not found. Using simulator defaults; do not deploy to production.");
  } else if (isConfiguredTokenPlaceholder(String(DEVICE_API_TOKEN))) {
    Serial.println("[WARNING] DEVICE_API_TOKEN still uses placeholder. Control endpoints are locked.");
  }

  dht.begin();
  connectWiFiInitial();

  // Collect auth headers explicitly for WebServer/ESP8266WebServer
#if defined(ESP32)
  const char* headerKeys[] = {"Authorization", "X-API-Key"};
  server.collectHeaders(headerKeys, 2);
#elif defined(ESP8266)
  server.collectHeaders("X-API-Key");
#endif

  server.on("/status", HTTP_GET, handleStatus);
  server.on("/control", HTTP_GET, handleControl);
  server.on("/control", HTTP_POST, handleControl);
  server.on("/config", HTTP_GET, handleConfig);
  server.on("/config", HTTP_POST, handleConfig);

  auto optionsHandler = []() {
    sendCorsHeaders();
    server.send(204);
  };
  server.on("/status", HTTP_OPTIONS, optionsHandler);
  server.on("/control", HTTP_OPTIONS, optionsHandler);
  server.on("/config", HTTP_OPTIONS, optionsHandler);

  server.begin();
  Serial.println("HTTP server started on port 80");
}

void loop() {
  const unsigned long now = millis();

  server.handleClient();
  maintainWiFiConnection(now);

  sampleSoilNonBlocking(now);
  sampleDhtNonBlocking(now);
  sampleWaterLevel();

  // Enforce maximum continuous pump runtime safety cutoff regardless of mode
  if (pumpState && (now - pumpStartMs) >= maxPumpRuntimeMs) {
    triggerSafetyLockout("max_runtime_exceeded");
  }

  // Automatic irrigation & override expiration check
  if ((now - lastAutoCheckMs) >= AUTO_CHECK_INTERVAL_MS) {
    lastAutoCheckMs = now;

    if (manualOverride && (now - overrideStartMs) >= OVERRIDE_DURATION_MS) {
      manualOverride = false;
      Serial.println("[MODE] Manual override expired; returning to automatic mode.");
    }

    if (autoModeEnabled && !manualOverride && !safetyLockout && soilValid && !waterLow) {
      if (latestSoilPercent <= onThreshold && !pumpState) {
        setPump(true, "auto_dry_soil");
      } else if (latestSoilPercent >= offThreshold && pumpState) {
        setPump(false, "auto_target_reached");
      }
    }
  }

  if ((now - lastStatusLogMs) >= STATUS_LOG_INTERVAL_MS) {
    lastStatusLogMs = now;
    Serial.println(buildStatusJson());
  }

  yield();
}
