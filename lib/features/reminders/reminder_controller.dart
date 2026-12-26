import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/course.dart';
import 'backend.dart';
import 'planner.dart';

/// Notification ids in this range are owned exclusively by the timetable.
const reminderBase = 735100;

class ReminderController extends ChangeNotifier {
  ReminderController({
    required this.backend,
    required this.settings,
    required this.courses,
    DateTime Function()? clock,
  }) : now = clock ?? DateTime.now;

  final ReminderBackend backend;
  final AppSettings Function() settings;
  final Iterable<Course> Function() courses;
  final DateTime Function() now;
  String? problem;
  bool busy = false;
  List<CourseReminder> scheduled = const [];

  bool _disposed = false;
  bool _dirty = false;
  bool _ask = false;
  Completer<void>? _current;

  /// Coalesce synchronously emitted Hive events. A second edit during a slow
  /// platform call always causes another pass with the latest persisted state.
  Future<void> refresh({bool requestPermission = false}) {
    if (_disposed) return Future.value();
    _ask |= requestPermission;
    _dirty = true;
    if (_current != null) return _current!.future;
    final done = _current = Completer<void>();
    scheduleMicrotask(_drain);
    return done.future;
  }

  Future<void> _drain() async {
    busy = true;
    if (!_disposed) notifyListeners();
    try {
      while (_dirty && !_disposed) {
        _dirty = false;
        final request = _ask;
        _ask = false;
        problem = null;
        scheduled = const [];
        try {
          await _sync(request);
        } on FormatException catch (e) {
          problem = e.message;
        } catch (_) {
          problem = '同步未完成，旧提醒可能仍生效。请检查系统通知权限和时区后重试。';
        }
      }
    } finally {
      busy = false;
      _current!.complete();
      _current = null;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _sync(bool request) async {
    final preferences = settings();
    if (!backend.supported) {
      if (preferences.reminderEnabled) {
        problem = '此平台不支持本地提醒。请在 Android 或 iOS 设备上使用。';
      }
      return;
    }
    await backend.initialize();
    final pending = await backend.pending();
    final owned = pending.keys
        .where((id) => id >= reminderBase && id < reminderBase + reminderLimit)
        .toList();
    List<CourseReminder> next = const [];
    if (preferences.reminderEnabled) {
      if (!await backend.permitted(request: request)) {
        problem = '系统通知未授权，请在设备设置中允许 NextClass 发送通知后重试。';
      } else {
        try {
          final zone = await backend.location();
          if (_disposed) return;
          next = planReminders(preferences, courses(), now(), zone);
        } on FormatException catch (e) {
          problem = e.message;
        } catch (_) {
          problem = '无法计算提醒，请检查设备时区和课程时间后重试。';
        }
      }
    }
    if (_dirty || _disposed) return;
    final desired = <int, CourseReminder>{
      for (final (index, event) in next.indexed) reminderBase + index: event,
    };
    for (final id in owned) {
      final event = desired[id];
      if (event != null &&
          pending[id] ==
              (title: event.title, body: event.body, payload: event.payload)) {
        desired.remove(id);
      } else {
        await backend.cancel(id);
      }
    }
    for (final entry in desired.entries) {
      if (_dirty || _disposed) return;
      await backend.schedule(entry.key, entry.value);
    }
    scheduled = next;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
