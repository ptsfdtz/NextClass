import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:next_class/data/models/academic_calendar.dart';
import 'package:next_class/data/models/app_settings.dart';
import 'package:next_class/data/models/course.dart';
import 'package:next_class/data/models/period.dart';
import 'package:next_class/data/models/period_schedule.dart';
import 'package:next_class/features/reminders/planner.dart';
import 'package:next_class/features/reminders/reminder_controller.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;
import 'fake_notifications.dart';

void main() {
  final base = AppSettings.defaults().copyWith(
    semesterStart: DateTime(2026, 9, 2),
    semesterEnd: DateTime(2026, 9, 15),
    weekStartDay: DateTime.sunday,
    reminderEnabled: true,
  );
  final example = Course.fromMap({
    'id': 'a',
    'name': '高数',
    'location': 'B101',
    'startPeriod': 1,
    'endPeriod': 2,
    'weekday': DateTime.monday,
    'weekStart': 1,
    'weekEnd': 20,
  });
  final now = DateTime.utc(2026, 9, 1);
  setUpAll(zones.initializeTimeZones);

  test(
    'calendar honours partial first and last weeks and selected first day',
    () {
      final calendar = AcademicCalendar(base);
      expect(calendar.weeks, 3);
      expect(calendar.dates(1).first, DateTime.utc(2026, 8, 30));
      expect(calendar.day(2, DateTime.monday), DateTime.utc(2026, 9, 7));
      expect(calendar.occurs(example, 1), isFalse);
      expect(calendar.occurs(example, 2), isTrue);
      expect(calendar.occurs(example, 3), isTrue);
      expect(calendar.occurs(example, 4), isFalse);
      expect(
        calendar.occurs(Course.fromMap({...example.toMap(), 'weekday': 3}), 3),
        isFalse,
      );
      final monday = AcademicCalendar(base.copyWith(weekStartDay: 1));
      expect(monday.dates(1).first, DateTime.utc(2026, 8, 31));
      expect(monday.weekOf(DateTime(2026, 9, 6)), 1);
      expect(calendar.weekOf(DateTime(2026, 9, 6)), 2);
      expect(calendar.nearestWeek(DateTime(2025)), 1);
      expect(calendar.nearestWeek(DateTime(2028)), 3);
    },
  );

  test('first active date and inactive labels include partial weeks', () {
    final calendar = AcademicCalendar(base);
    expect(calendar.firstActiveDate(1), DateTime.utc(2026, 9, 2));
    expect(calendar.firstActiveDate(2), DateTime.utc(2026, 9, 6));
    expect(calendar.hasOccurrence(example), isTrue);
    for (final row in [
      {'weekStart': 1, 'weekEnd': 1},
      {'weekStart': 3, 'weekEnd': 4, 'weekday': 3},
      {'weekStart': 4, 'weekEnd': 9},
      {'weekStart': 3, 'weekEnd': 2},
    ]) {
      final candidate = Course.fromMap({...example.toMap(), ...row});
      expect(calendar.hasOccurrence(candidate), isFalse);
    }
    final invalid = AcademicCalendar(
      base.copyWith(
        semesterEnd: base.semesterStart.subtract(const Duration(days: 1)),
      ),
    );
    expect(invalid.weeks, 0);
    expect(invalid.hasOccurrence(example), isFalse);
  });

  test('custom periods keep previous times and never wrap midnight', () {
    expect(resizePeriods(base.periods, 1).single.startTime, '08:00');
    final extended = resizePeriods(
      base.periods,
      11,
      lessonMinutes: 40,
      breakMinutes: 5,
    );
    expect(extended.length, 11);
    expect(
      extended.take(8).map((p) => p.toMap()),
      base.periods.map((p) => p.toMap()),
    );
    expect(extended[8].startTime, '17:45');
    expect(extended.last.endTime, '19:55');
    expect(base.periodCount, 8);
    expect(() => resizePeriods(base.periods, 0), throwsFormatException);
    expect(() => resizePeriods(base.periods, 15), throwsFormatException);
    expect(
      () => resizePeriods(base.periods, 9, lessonMinutes: 0),
      throwsFormatException,
    );
    expect(
      () => resizePeriods(base.periods, 9, breakMinutes: -1),
      throwsFormatException,
    );
    const late = [Period(index: 1, startTime: '22:00', endTime: '23:30')];
    expect(
      resizePeriods(late, 2, lessonMinutes: 29, breakMinutes: 0).last.endTime,
      '23:59',
    );
    expect(
      () => resizePeriods(late, 2, lessonMinutes: 30, breakMinutes: 0),
      throwsFormatException,
    );
  });

  test('legacy maps retain optional data and default week range', () {
    final old = Course.fromMap({
      'id': 'legacy',
      'name': '旧课',
      'location': '南楼',
      'note': '教材',
      'colorHex': 0xFF123456,
    });
    expect(old.weekStart, 1);
    expect(old.weekEnd, 20);
    expect(old.reminderEnabled, isFalse);
    expect(Course.fromMap(old.toMap()).note, '教材');
    expect(AppSettings.fromMap(base.toMap()).periodCount, 8);
  });

  test('invalid, reversed and overlapping periods are caught', () {
    expect(minuteOfDay('24:00'), isNull);
    expect(minuteOfDay('08:60'), isNull);
    expect(minuteOfDay('08:5'), isNull);
    expect(minuteOfDay('8:30'), 510);
    expect(periodError(base.periods), isNull);
    expect(periodError([base.periods.first, base.periods.first]), isNotNull);
    expect(
      periodError(const [
        Period(index: 1, startTime: '09:50', endTime: '09:50'),
      ]),
      isNotNull,
    );
  });

  test(
    'plan uses dates, start time, master switch, overrides and only future reminders',
    () {
      final events = planReminders(base, [example], now, tz.UTC);
      expect(events.map((e) => e.fireAt.millisecondsSinceEpoch), [
        DateTime.utc(2026, 9, 7, 7, 50).millisecondsSinceEpoch,
        DateTime.utc(2026, 9, 14, 7, 50).millisecondsSinceEpoch,
      ]);
      final custom = Course.fromMap({
        ...example.toMap(),
        'weekEnd': 2,
        'reminderEnabled': true,
        'reminderMinutes': 30,
      });
      final event = planReminders(base, [custom], now, tz.UTC).single;
      expect(event.fireAt.minute, 30);
      expect(event.body, '08:00 · B101');
      expect(planReminders(base, [custom], event.fireAt, tz.UTC), isEmpty);
      expect(
        planReminders(
          base.copyWith(reminderEnabled: false),
          [custom],
          now,
          tz.UTC,
        ),
        isEmpty,
      );
      final invalid = Course.fromMap({...example.toMap(), 'endPeriod': 9});
      expect(planReminders(base, [invalid], now, tz.UTC), isEmpty);
    },
  );

  test('same local class time across DST and cross-midnight leads', () {
    final semester = base.copyWith(
      semesterStart: DateTime(2026, 3, 1),
      semesterEnd: DateTime(2026, 3, 14),
    );
    final zone = tz.getLocation('America/New_York');
    final events = planReminders(
      semester,
      [example],
      DateTime.utc(2026, 2, 25),
      zone,
    );
    expect(events.map((e) => e.fireAt.hour), [7, 7]);
    expect(events.last.fireAt.difference(events.first.fireAt).inHours, 167);
    final previous = planReminders(
      semester.copyWith(reminderMinutes: 500),
      [example],
      DateTime.utc(2026, 2, 25),
      zone,
    );
    expect(previous.first.fireAt.weekday, DateTime.sunday);
    expect(clock(previous.first.fireAt), '23:40');
  });

  test('bounded window sorted by firing time, then stable course id', () {
    final long = base.copyWith(semesterEnd: DateTime(2029));
    final entries = [
      for (final id in ['b', 'a'])
        Course.fromMap({...example.toMap(), 'id': id, 'weekEnd': 150}),
    ];
    final reminders = planReminders(long, entries, now, tz.UTC);
    expect(reminders.length, reminderLimit);
    expect(reminders.take(2).map((e) => e.course.id), ['a', 'b']);
  });

  group('platform reconciliation', () {
    late FakeNotifications fake;
    late ReminderController controller;
    late AppSettings preferences;
    late List<Course> courses;
    setUp(() {
      fake = FakeNotifications();
      preferences = base;
      courses = [example];
      controller = ReminderController(
        backend: fake,
        settings: () => preferences,
        courses: () => courses,
        clock: () => now,
      );
    });
    tearDown(() => controller.dispose());

    test(
      'preserves unrelated notifications, updates changed events, cancels deleted courses',
      () async {
        fake.tasks[9] = (title: 'other', body: null, payload: null);
        await controller.refresh();
        expect(fake.calls, 2);
        expect(fake.prompts, 0);
        await controller.refresh();
        expect(fake.calls, 2);
        preferences = base.copyWith(reminderMinutes: 20);
        await controller.refresh();
        expect(fake.calls, 4);
        expect(controller.scheduled.first.minutes, 20);
        courses = [];
        await controller.refresh();
        expect(fake.tasks.keys, [9]);
        expect(fake.removed, isNot(contains(9)));
      },
    );

    test(
      'denials, scheduler failure, retry and disable clear stale reminders',
      () async {
        await controller.refresh();
        fake.granted = false;
        await controller.refresh(requestPermission: true);
        expect(fake.prompts, 1);
        expect(controller.problem, contains('未授权'));
        expect(fake.tasks, isEmpty);
        fake
          ..granted = true
          ..fail = true;
        await controller.refresh();
        expect(controller.problem, isNotNull);
        expect(controller.scheduled, isEmpty);
        fake.fail = false;
        await controller.refresh();
        expect(controller.problem, isNull);
        expect(fake.tasks, isNotEmpty);
        preferences = base.copyWith(reminderEnabled: false);
        await controller.refresh();
        expect(fake.tasks, isEmpty);
      },
    );

    test('new edits during a slow platform call win', () async {
      fake.gate = Completer<void>();
      final first = controller.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(fake.calls, 1);
      preferences = base.copyWith(reminderEnabled: false);
      final next = controller.refresh();
      fake.gate!.complete();
      await Future.wait([first, next]);
      expect(fake.tasks, isEmpty);
      expect(controller.busy, isFalse);
      expect(controller.scheduled, isEmpty);
    });
  });
}
