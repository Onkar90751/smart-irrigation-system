import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idp/controllers/dashboard_controller.dart';
import 'package:idp/main.dart';
import 'package:idp/models/irrigation_models.dart';
import 'package:idp/services/irrigation_backend.dart';
import 'package:idp/services/storage_service.dart';

void main() {
  Future<DashboardController> createDemoController() async {
    final storage = StorageService(store: InMemoryKeyValueStore());
    final controller = DashboardController(
      storage: storage,
      firebaseAvailable: false,
      backendFactory: (
        mode, {
        required espBaseUrl,
        required espApiToken,
        required firebaseDatabaseUrl,
        required firebaseRootPath,
      }) =>
          DemoIrrigationBackend(tickInterval: const Duration(seconds: 60)),
    );
    await controller.initialize(initialModeOverride: DataSourceMode.demo);
    return controller;
  }

  testWidgets('renders demo mode banner, sensor cards, and toggles pump/theme',
      (tester) async {
    final controller = await createDemoController();

    await tester.pumpWidget(
      IrrigationApp(controller: controller, useGoogleFonts: false),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('DEMONSTRATION MODE — Simulated Sensors & Virtual Pump'),
      findsOneWidget,
    );
    expect(find.text('Soil Moisture'), findsOneWidget);
    expect(find.text('Temperature'), findsOneWidget);
    expect(find.text('Air Humidity'), findsOneWidget);
    expect(find.text('Water Pump'), findsOneWidget);

    // Toggle theme
    await tester.tap(find.byTooltip('Switch to Dark Mode'));
    await tester.pumpAndSettle();
    expect(controller.isDarkMode, isTrue);

    // Simulate low water fault -> should surface alert banner
    await tester.tap(find.text('Low Water Fault'));
    await tester.pumpAndSettle();
    expect(find.text('Low Water Reservoir'), findsOneWidget);

    // Open configuration dialog
    await tester.tap(find.byTooltip('System Configuration'));
    await tester.pumpAndSettle();
    expect(find.text('System Configuration'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Unmount widget tree and dispose controller timers before invariant check
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
