# 🌱 IDP - Smart Irrigation Monitoring System

A cross-platform Flutter application for real-time irrigation monitoring and control, integrated with ESP32-based IoT sensors. Monitor soil moisture, temperature, humidity, and control your irrigation pump remotely with a beautiful, modern interface.

![Flutter](https://img.shields.io/badge/Flutter-3.1.0+-02569B?logo=flutter)
![Firebase](https://img.shields.io/badge/Firebase-Enabled-FFCA28?logo=firebase)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Web-blue)

## ✨ Features

- 📊 **Real-time Monitoring**: Live sensor data with automatic 3-second refresh intervals
- 💧 **Soil Moisture Tracking**: Analog soil moisture sensor readings (0-4095 range)
- 🌡️ **Environmental Data**: Temperature and humidity monitoring via DHT22 sensor
- 🔄 **Pump Control**: Remote ON/OFF control with 30-second manual override
- 📈 **Data Visualization**: Interactive charts powered by fl_chart
- 🔥 **Firebase Integration**: Cloud data storage and real-time database sync
- 🎨 **Modern UI**: Material Design with Google Fonts (Poppins)
- 🌓 **Dark Mode**: Toggle between light and dark themes
- 📱 **Cross-Platform**: Runs on Android, iOS, and Web

## 🚀 Quick Start

### Prerequisites

- Flutter SDK >=3.1.0
- Dart SDK
- Firebase account (for cloud features)
- ESP32 device with sensors (for hardware integration)

### Installation

1. **Clone the repository**
   ```bash
   git clone <your-repo-url>
   cd idp
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Configure Firebase**
   - Add your `google-services.json` (Android) to `android/app/`
   - Add your `GoogleService-Info.plist` (iOS) to `ios/Runner/`
   - Update `lib/firebase_options.dart` with your Firebase config

4. **Run the app**
   ```bash
   flutter run
   ```

## 📱 Platform-Specific Commands

```bash
# Android
flutter run -d android

# iOS (requires macOS with Xcode)
flutter run -d ios

# Web
flutter run -d chrome

# Release build
flutter build apk          # Android
flutter build ios          # iOS
flutter build web          # Web
```

## 🏗️ Project Structure

```
idp/
├── lib/
│   ├── main.dart                      # App entry point
│   ├── firebase_options.dart          # Firebase configuration
│   └── network_discovery_service.dart # Network utilities
├── android/                           # Android platform code
├── ios/                              # iOS platform code
├── web/                              # Web platform code
├── esp32_irrigation_system.ino       # ESP32 firmware
├── pubspec.yaml                      # Dependencies
├── firebase.json                     # Firebase config
└── WARP.md                          # Development guidelines

```

## 🔧 Configuration

### ESP32 Setup

1. Upload `esp32_irrigation_system.ino` to your ESP32
2. Configure WiFi credentials in the Arduino code
3. Note the ESP32's IP address from serial monitor
4. Update the IP address in the Flutter app

### ESP32 API Endpoints

- `GET /status` - Returns sensor data JSON
- `GET /control?pump=1` - Turn pump ON
- `GET /control?pump=0` - Turn pump OFF

### Hardware Connections

- **Soil Sensor**: GPIO34 (Analog)
- **DHT22**: GPIO15
- **Relay/Pump**: GPIO27
- **Threshold**: 2500 (dry soil trigger)

## 📦 Dependencies

### Main Dependencies
- `firebase_core` & `firebase_database` - Cloud backend
- `google_fonts` - Typography (Poppins)
- `fl_chart` - Data visualization
- `http` - API communication

### Dev Dependencies
- `flutter_test` - Testing framework
- `flutter_lints` - Code quality

## 🧪 Testing

```bash
# Run all tests
flutter test

# Run with coverage
flutter test --coverage

# Analyze code
flutter analyze

# Format code
flutter format .
```

## 🎨 UI/UX Features

- **Material Design 3** principles
- **Responsive layouts** for all screen sizes
- **Smooth animations** and transitions
- **Error handling** with user-friendly messages
- **Loading states** for async operations
- **Theme switching** (Light/Dark mode)

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit your changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 👥 Authors

- Your Name - Initial work

## 🙏 Acknowledgments

- Flutter team for the amazing framework
- Firebase for backend services
- ESP32 community for IoT support

## 📞 Support

For issues and questions, please open an issue on GitHub.

---

Made with ❤️ using Flutter