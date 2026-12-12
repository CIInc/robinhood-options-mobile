// ignore: depend_on_referenced_packages
import 'package:flutter_driver/driver_extension.dart';
import 'package:robinhood_options_mobile/main.dart' as app;

/// Debug entrypoint enabling Flutter Driver for automated UI inspection
/// and interaction via `flutter run -t lib/driver_main.dart`.
Future<void> main() async {
  enableFlutterDriverExtension(enableTextEntryEmulation: false);
  await app.main();
}
