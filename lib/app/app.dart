import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../data/models/app_settings.dart';
import '../features/reminders/backend.dart';
import '../features/reminders/reminder_scope.dart';
import 'home_shell.dart';
import 'routes.dart';
import 'theme.dart';

class TimetableApp extends StatelessWidget {
  const TimetableApp({super.key, this.notifications});
  final ReminderBackend? notifications;

  @override
  Widget build(BuildContext context) {
    final settingsBox = Hive.box<Map>('settings');
    return ReminderScope(
      backend: notifications,
      child: ValueListenableBuilder<Box<Map>>(
        valueListenable: settingsBox.listenable(),
        builder: (context, value, child) {
          final settings = AppSettings.fromMap(value.get('app'));
          return MaterialApp(
            title: 'NextClass',
            debugShowCheckedModeBanner: false,
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: AppTheme.light(preset: settings.themePreset),
            darkTheme: AppTheme.dark(preset: settings.themePreset),
            themeMode: _resolveThemeMode(settings.themeMode),
            initialRoute: AppRoutes.home,
            routes: {AppRoutes.home: (_) => const HomeShell()},
          );
        },
      ),
    );
  }
}

ThemeMode _resolveThemeMode(String value) {
  switch (value) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
}
