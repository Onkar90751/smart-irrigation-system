/*
  ESP8266 Smart Irrigation System
  
  Hardware Connections:
  - Soil Moisture Sensor -> A0 (Analog)
  - DHT11 Temperature/Humidity -> D2 (GPIO4)
  - Water Pump Relay -> D1 (GPIO5)
  
  Features:
  - Web interface for monitoring and control
  - Automatic soil moisture-based watering
  - Manual override capability
  
  API Endpoints:
  - GET /status : Returns sensor data and pump status as JSON
  - GET /control?pump=1 : Turn pump ON (30-second manual override)
  - GET /control?pump=0 : Turn pump OFF (30-second manual override)
*/

#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>
#include <DHT.h>

// WiFi Configuration
const char* ssid = "Wokwi-GUEST";  // Replace with your WiFi SSID
const char* pass = "";             // Replace with your WiFi password

// Hardware Pin Definitions (ESP8266 NodeMCU)
#define DHTPIN D2         // D2 = GPIO4
#define DHTTYPE DHT11     // DHT11 sensor
#define SOIL_PIN A0       // A0 pin for soil moisture
#define RELAY_PIN D1      // D1 = GPIO5 for relay control
#define RELAY_ACTIVE_LOW true  // Set true if relay module is active LOW

// Sensor and Control Objects
DHT dht(DHTPIN, DHTTYPE);
ESP8266WebServer server(80);

// System State Variables
bool pumpState = false;            // Current pump state (true = ON, false = OFF)
bool manualOverride = false;       // Manual control override flag
unsigned long overrideUntil = 0;   // Timestamp until manual override is active

// Configuration Constants
const int SOIL_WET_VALUE = 300;    // Raw ADC value for fully wet soil
const int SOIL_DRY_VALUE = 1023;   // Raw ADC value for fully dry soil
const int ON_THRESHOLD = 30;       // % moisture to turn pump ON (below this value)
const int OFF_THRESHOLD = 45;      // % moisture to turn pump OFF (above this value)
const unsigned long OVERRIDE_MS = 30000;   // Manual override duration (30 seconds)
const unsigned long AUTO_CHECK_MS = 2000;  // Auto watering check interval (2 seconds)

// Timing Variables
unsigned long lastAutoCheck = 0;

// Convert raw soil reading to percentage (0% = dry, 100% = wet)
int getSoilMoisturePercent() {
  int raw = analogRead(SOIL_PIN);
  int wet = SOIL_WET_VALUE;
  int dry = SOIL_DRY_VALUE;
  
  if (wet == dry) return 0;
  
  if (wet < dry) {
    int clamped = constrain(raw, wet, dry);
    return map(clamped, dry, wet, 0, 100);
  } else {
    int clamped = constrain(raw, dry, wet);
    return map(clamped, wet, dry, 0, 100);
  }
}

/**
 * Handle HTTP GET request to /status
 * Returns JSON with current sensor readings and pump status
 */
void handleStatus() {
  int soilRaw = analogRead(SOIL_PIN);
  int soilPercent = getSoilMoisturePercent();
  float humidity = dht.readHumidity();
  float temperature = dht.readTemperature();

  // Build JSON response
  String json = "{";
  json += "\"soil_raw\":" + String(soilRaw) + ",";
  json += "\"soil_percent\":" + String(soilPercent) + ",";
  json += "\"temp\":" + String(isnan(temperature) ? -999 : temperature, 1) + ",";
  json += "\"hum\":" + String(isnan(humidity) ? -999 : humidity, 1) + ",";
  json += "\"pump\":" + String(pumpState ? "true" : "false") + ",";
  json += "\"override\":" + String(manualOverride ? "true" : "false");
  json += "}";
  
  // Send response with CORS headers for web compatibility
  server.sendHeader("Access-Control-Allow-Origin", "*");
  server.send(200, "application/json", json);
}

/**
 * Handle HTTP GET request to /control
 * Controls pump state with manual override
 * Usage: /control?pump=1 (turn ON) or /control?pump=0 (turn OFF)
 */
void handleControl() {
  if (server.hasArg("pump")) {
    String pumpArg = server.arg("pump");
    
    if (pumpArg == "1" || pumpArg == "true") {
      setPump(true);
      manualOverride = true;
      overrideUntil = millis() + OVERRIDE_MS;
      server.sendHeader("Access-Control-Allow-Origin", "*");
      server.send(200, "text/plain", "Pump turned ON (30s manual override)");
      Serial.println("Manual control: Pump ON");
      return;
      
    } else if (pumpArg == "0" || pumpArg == "false") {
      setPump(false);
      manualOverride = true;
      overrideUntil = millis() + OVERRIDE_MS;
      server.sendHeader("Access-Control-Allow-Origin", "*");
      server.send(200, "text/plain", "Pump turned OFF (30s manual override)");
      Serial.println("Manual control: Pump OFF");
      return;
    }
  }
  
  // Invalid request
  server.sendHeader("Access-Control-Allow-Origin", "*");
  server.send(400, "text/plain", "Invalid request. Use ?pump=1 or ?pump=0");
  Serial.println("Invalid pump control request");
}

/**
 * Set pump state and control relay
 */
void setPump(bool state) {
  pumpState = state;
  if (RELAY_ACTIVE_LOW) {
    digitalWrite(RELAY_PIN, state ? LOW : HIGH);
  } else {
    digitalWrite(RELAY_PIN, state ? HIGH : LOW);
  }
  Serial.println("Pump " + String(state ? "ON" : "OFF"));
}

/**
 * Setup function - runs once at startup
 */
void setup() {
  Serial.begin(115200);
  delay(100);
  
  Serial.println("\n=== ESP8266 Smart Irrigation System ===");
  Serial.println("Initializing hardware...");
  
  // Initialize GPIO pins
  pinMode(RELAY_PIN, OUTPUT);
  digitalWrite(RELAY_PIN, LOW);  // Ensure pump starts OFF
  
  // Initialize DHT sensor
  dht.begin();
  
  // Initialize WiFi
  WiFi.mode(WIFI_STA);
  WiFi.begin(ssid, pass);
  
  Serial.print("Connecting to WiFi");
  unsigned long wifiStart = millis();
  
  // Wait for WiFi connection (max 20 seconds)
  while (WiFi.status() != WL_CONNECTED && millis() - wifiStart < 20000) {
    delay(500);
    Serial.print(".");
  }
  
  Serial.println();
  
  if (WiFi.status() == WL_CONNECTED) {
    Serial.println("");
    Serial.println("WiFi connected successfully!");
    Serial.print("ESP8266 IP Address: ");
    Serial.println(WiFi.localIP());
    Serial.println("Access the web interface at http://" + WiFi.localIP().toString());
  } else {
    Serial.println("\nWiFi connection failed");
    Serial.println("For Wokwi: This is normal, web server will still work");
    Serial.println("For Real Hardware: Check your WiFi credentials");
    // Continue in AP mode if connection fails
    WiFi.mode(WIFI_AP);
    WiFi.softAP("ESP8266-Irrigation");
    Serial.println("AP Mode - Connect to: ESP8266-Irrigation");
    Serial.println("Then access: http://192.168.4.1");
  }
  
  // Setup web server routes
  server.on("/status", handleStatus);
  server.on("/control", handleControl);
  
  // Handle preflight requests for CORS
  server.on("/status", HTTP_OPTIONS, []() {
    server.sendHeader("Access-Control-Allow-Origin", "*");
    server.sendHeader("Access-Control-Allow-Methods", "GET, OPTIONS");
    server.sendHeader("Access-Control-Allow-Headers", "Content-Type");
    server.send(200);
  });
  
  server.on("/control", HTTP_OPTIONS, []() {
    server.sendHeader("Access-Control-Allow-Origin", "*");
    server.sendHeader("Access-Control-Allow-Methods", "GET, OPTIONS");
    server.sendHeader("Access-Control-Allow-Headers", "Content-Type");
    server.send(200);
  });
  
  // Start web server
  server.begin();
  Serial.println("HTTP server started on port 80");
  Serial.println("\nAPI Endpoints:");
  Serial.println("  GET /status - Get sensor data");
  Serial.println("  GET /control?pump=1 - Turn pump ON");
  Serial.println("  GET /control?pump=0 - Turn pump OFF");
  Serial.println("\nSystem ready!");
  Serial.println("=====================================\n");
}

/**
 * Main loop - runs continuously
 */
void loop() {
  // Handle incoming HTTP requests
  server.handleClient();
  
  // Automatic irrigation control (runs every AUTO_CHECK_MS milliseconds)
  if (millis() - lastAutoCheck > AUTO_CHECK_MS) {
    lastAutoCheck = millis();
    
    // Check if manual override has expired
    if (manualOverride && millis() >= overrideUntil) {
      manualOverride = false;
      Serial.println("Manual override expired");
    }
    
    // Auto-watering logic (runs every AUTO_CHECK_MS)
    if (!manualOverride) {
      int soilPercent = getSoilMoisturePercent();
      
      // If soil is dry and pump is off, turn it on
      if (soilPercent <= ON_THRESHOLD && !pumpState) {
        setPump(true);
        Serial.println("Auto: Pump ON - Soil too dry (" + String(soilPercent) + "%)");
      } 
      // If soil is wet enough and pump is on, turn it off
      else if (soilPercent >= OFF_THRESHOLD && pumpState) {
        setPump(false);
        Serial.println("Auto: Pump OFF - Soil moist enough (" + String(soilPercent) + "%)");
      }
    }
    
    // Debug output every 10 seconds
    static unsigned long lastDebug = 0;
    if (millis() - lastDebug > 10000) {
      lastDebug = millis();
      
      float humidity = dht.readHumidity();
      float temperature = dht.readTemperature();
      int soilPercent = getSoilMoisturePercent();
      
      Serial.println("\n--- System Status ---");
      Serial.println("Soil: " + String(getSoilMoisturePercent()) + "%");
      float temp = dht.readTemperature();
      float hum = dht.readHumidity();
      Serial.println("Temp: " + String(isnan(temp) ? -999 : temp) + "°C");
      Serial.println("Humidity: " + String(isnan(hum) ? -999 : hum) + "%");
      Serial.println("Pump: " + String(pumpState ? "ON" : "OFF"));
      Serial.println("Mode: " + String(manualOverride ? "MANUAL" : "AUTOMATIC"));
      if (manualOverride) {
        Serial.println("Override expires in: " + String((overrideUntil - millis()) / 1000) + "s");
      }
      Serial.println("WiFi: " + String(WiFi.status() == WL_CONNECTED ? "Connected" : "Disconnected"));
      if (WiFi.status() == WL_CONNECTED) {
        Serial.println("IP: " + WiFi.localIP().toString());
      }
      Serial.println("--------------------\n");
    }
  }
  
  // Small delay to prevent watchdog timer issues
  delay(10);
}