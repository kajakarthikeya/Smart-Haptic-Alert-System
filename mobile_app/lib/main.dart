import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'services/app_state_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final appState = AppStateService();
  await appState.initialize();

  runApp(
    ChangeNotifierProvider<AppStateService>.value(
      value: appState,
      child: const SmartHapticAlertApp(),
    ),
  );
}
