import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app/app.dart';
import 'data/local/hive_settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox<Map>('courses');
  await Hive.openBox<Map>('settings');
  await HiveSettingsRepository().fetch();
  runApp(const TimetableApp());
}
