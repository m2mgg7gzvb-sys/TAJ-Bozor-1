import 'package:flutter/material.dart';

import 'boot_app.dart';
import 'error_log.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorLog.install();
  initSystemBars();
  runApp(const BootApp());
}
