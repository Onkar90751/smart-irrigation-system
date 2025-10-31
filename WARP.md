# WARP.md

This file provides guidance to WARP (warp.dev) when working with code in this repository.

## Project Overview

This is a Flutter cross-platform irrigation monitoring application called "IDP" that communicates with an ESP32-based soil moisture sensor system. The project supports Android, iOS, and Web platforms and uses Flutter SDK >=3.1.0 with Material Design theming.

**System Components:**
- **Flutter App**: Mobile/web interface for monitoring and controlling irrigation
- **ESP32 Device**: Hardware controller with soil moisture sensor, DHT22 temperature/humidity sensor, and relay-controlled pump
- **Communication**: HTTP REST API between Flutter app and ESP32 web server

## Development Commands

### Setup and Dependencies
```bash
flutter pub get              # Install/update dependencies
flutter pub upgrade          # Upgrade all dependencies to latest versions
flutter clean               # Clean build artifacts and cache
```

### Running the Application
```bash
flutter run                  # Run on default device
flutter run -d android      # Run on Android device/emulator
flutter run -d ios         # Run on iOS device/simulator  
flutter run -d web-server  # Run on web (development server)
flutter run -d chrome      # Run on Chrome browser
flutter run --hot          # Run with hot reload enabled
flutter run --release      # Run optimized release build
```

### Testing
```bash
flutter test                # Run all tests
flutter test test/specific_test.dart  # Run specific test file
flutter test --coverage    # Run tests with coverage report
flutter drive              # Run integration tests
```

### Code Quality
```bash
flutter analyze            # Static analysis (linting)
flutter format .           # Format all Dart code
flutter format lib/        # Format specific directory
flutter doctor             # Check Flutter installation and dependencies
```

### Building for Production
```bash
flutter build apk          # Build Android APK
flutter build appbundle    # Build Android App Bundle
flutter build ios          # Build iOS app (requires Xcode)
flutter build web          # Build web application
flutter build windows      # Build Windows desktop app
flutter build macos        # Build macOS desktop app
flutter build linux        # Build Linux desktop app
```

## Project Architecture

### Directory Structure
- `lib/` - Main Dart application code
  - `main.dart` - Application entry point with MaterialApp setup
- `test/` - Unit and widget tests (currently empty)
- `android/` - Android-specific configuration and native code
- `ios/` - iOS-specific configuration and native code  
- `web/` - Web-specific configuration and assets
- `pubspec.yaml` - Project configuration, dependencies, and metadata

### Application Structure
The app follows an IoT monitoring application structure:
- **IrrigationApp**: Root StatelessWidget that configures MaterialApp with green primary theme
- **HomePage**: Main StatefulWidget implementing real-time sensor monitoring and pump control
- **HTTP Communication**: Uses dart:convert and http package for ESP32 API calls
- **State Management**: Uses setState() with Timer-based polling (3-second intervals)
- **Real-time Updates**: Automatic status fetching with manual refresh capability

### Key Dependencies
- `flutter`: Core Flutter framework
- `http`: HTTP client for ESP32 API communication
- `dart:convert`: JSON encoding/decoding for sensor data
- `dart:async`: Timer functionality for periodic polling
- `flutter_test`: Testing framework (dev dependency)
- `flutter_lints`: Dart linting rules (dev dependency)

## Development Guidelines

### Flutter-Specific Practices
- Use `const` constructors whenever possible for performance
- Follow Flutter naming conventions (e.g., `_privateMethod`, `PublicClass`)
- Handle network timeouts gracefully (currently 2-second timeout)
- Use proper error handling for HTTP requests and JSON parsing
- Implement optimistic UI updates for better user experience

### IoT/Hardware Integration
- Always validate ESP32 IP address format before making requests
- Handle network connectivity issues gracefully
- Implement proper timeout handling for HTTP requests
- Use polling intervals appropriate for sensor data (current: 3 seconds)
- Provide manual refresh options for immediate updates

### Testing Strategy
- Place unit tests in `test/` directory mirroring the `lib/` structure
- Use `flutter_test` for widget and unit testing
- Consider adding integration tests using `flutter_driver` for complex user flows
- Test files should end with `_test.dart`

### Platform Considerations
- This project supports Android, iOS, and Web platforms
- Test thoroughly on target platforms, especially for platform-specific features
- Consider responsive design principles for web deployment
- Use platform checks (`Platform.isAndroid`, `Platform.isIOS`) when necessary

## ESP32 Integration

### ESP32 Web Server Endpoints
- **GET /status**: Returns JSON with soil, temperature, humidity, and pump status
  ```json
  {"soil": 2100, "temp": 23.5, "hum": 45.2, "pump": false}
  ```
- **GET /control?pump=1**: Turn pump ON (30-second manual override)
- **GET /control?pump=0**: Turn pump OFF (30-second manual override)

### Hardware Configuration
- **Soil Sensor**: GPIO34 (analog read, 0-4095 range)
- **DHT22**: GPIO15 (temperature/humidity)
- **Relay/Pump**: GPIO27 (digital output)
- **Soil Threshold**: 2500 (>threshold = dry soil)
- **Auto-check Interval**: 2 seconds
- **Manual Override Duration**: 30 seconds

## Common Development Tasks

### Testing ESP32 Connection
1. Check ESP32 serial monitor for IP address
2. Update `espIp` variable in Flutter app
3. Use "Fetch" button to test connectivity
4. Verify JSON response format

### Adding New Sensor Types
1. Modify ESP32 code to read new sensor
2. Update `/status` endpoint JSON response
3. Add new data fields to Flutter UI
4. Update data parsing in `fetchStatus()` method

### Debugging Network Issues
- Check ESP32 serial monitor for WiFi connection status
- Verify IP address is correct and accessible
- Use network debugging tools to test HTTP endpoints directly
- Monitor Flutter console for HTTP timeout/connection errors
- Test with different network configurations (WiFi, mobile data)
