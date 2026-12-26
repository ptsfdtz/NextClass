import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;
import 'planner.dart';

typedef Pending = ({String? title, String? body, String? payload});

abstract interface class ReminderBackend {
  bool get supported;
  Future<void> initialize();
  Future<bool> permitted({required bool request});
  Future<tz.Location> location();
  Future<Map<int, Pending>> pending();
  Future<void> cancel(int id);
  Future<void> schedule(int id, CourseReminder item);
}

class SystemNotifications implements ReminderBackend {
  final plugin = FlutterLocalNotificationsPlugin();
  bool initialized = false;

  @override
  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<void> initialize() async {
    if (initialized) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    if (await plugin.initialize(settings: settings) != true) {
      throw StateError('notifications unavailable');
    }
    initialized = true;
  }

  @override
  Future<bool> permitted({required bool request}) async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      if (request) await android.requestNotificationsPermission();
      return await android.areNotificationsEnabled() ?? false;
    }
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios == null) return false;
    if (request) await ios.requestPermissions(alert: true, sound: true);
    return (await ios.checkPermissions())?.isEnabled ?? false;
  }

  bool _zonesLoaded = false;
  @override
  Future<tz.Location> location() async {
    if (!_zonesLoaded) {
      zones.initializeTimeZones();
      _zonesLoaded = true;
    }
    return tz.getLocation(
      (await FlutterTimezone.getLocalTimezone()).identifier,
    );
  }

  @override
  Future<Map<int, Pending>> pending() async => {
    for (final request in await plugin.pendingNotificationRequests())
      request.id: (
        title: request.title,
        body: request.body,
        payload: request.payload,
      ),
  };

  @override
  Future<void> cancel(int id) => plugin.cancel(id: id);

  @override
  Future<void> schedule(int id, CourseReminder item) => plugin.zonedSchedule(
    id: id,
    title: item.title,
    body: item.body,
    payload: item.payload,
    scheduledDate: item.fireAt,
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'next_class_lessons',
        '课程提醒',
        channelDescription: '上课前的本地通知',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    ),
  );
}
