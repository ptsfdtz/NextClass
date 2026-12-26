import 'dart:async';
import 'package:next_class/features/reminders/backend.dart';
import 'package:next_class/features/reminders/planner.dart';
import 'package:timezone/timezone.dart' as tz;

class FakeNotifications implements ReminderBackend {
  @override
  bool supported = true;
  bool granted = true;
  bool fail = false;
  int prompts = 0;
  int calls = 0;
  final removed = <int>[];
  final tasks = <int, Pending>{};
  Completer<void>? gate;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> permitted({required bool request}) async {
    if (request) prompts++;
    return granted;
  }

  @override
  Future<tz.Location> location() async => tz.UTC;

  @override
  Future<Map<int, Pending>> pending() async => Map.of(tasks);

  @override
  Future<void> cancel(int id) async {
    removed.add(id);
    tasks.remove(id);
  }

  @override
  Future<void> schedule(int id, CourseReminder item) async {
    calls++;
    if (fail) throw StateError('unavailable');
    if (gate != null) await gate!.future;
    tasks[id] = (title: item.title, body: item.body, payload: item.payload);
  }
}
