import 'dart:math' as math;
import 'package:timezone/timezone.dart' as tz;
import '../../data/models/academic_calendar.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/course.dart';

class CourseReminder {
  CourseReminder(this.course, this.start, this.fireAt, this.minutes);
  final Course course;
  final tz.TZDateTime start, fireAt;
  final int minutes;

  String get title =>
      minutes == 0 ? '${course.name} 开始上课' : '${course.name} · $minutes 分钟后上课';
  String get body => [
    clock(start),
    course.location,
  ].where((s) => s.trim().isNotEmpty).join(' · ');
  String get payload =>
      'next-class:${fireAt.location.name}:${fireAt.millisecondsSinceEpoch}:${course.id}';
}

String clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Keep a bounded sliding window for platforms with a pending notification cap.
/// The same academic calendar also drives the visible timetable.
const reminderLimit = 60;

List<CourseReminder> planReminders(
  AppSettings settings,
  Iterable<Course> courses,
  DateTime instant,
  tz.Location zone,
) {
  if (!settings.reminderEnabled) return [];
  final invalid = periodError(settings.periods);
  if (invalid != null) throw FormatException(invalid);
  final calendar = AcademicCalendar(settings);
  final now = tz.TZDateTime.from(instant, zone);
  final first = math.max(1, calendar.weekOf(now));
  final occurrences = <CourseReminder>[];
  for (final course in courses) {
    if (!validPeriods(course, settings)) continue;
    final time = minuteOfDay(
      settings.periods[course.startPeriod - 1].startTime,
    )!;
    final minutes = course.reminderEnabled
        ? course.reminderMinutes
        : settings.reminderMinutes;
    if (minutes < 0 || minutes > 1440) continue;
    final last = math.min(calendar.weeks, course.weekEnd);
    var included = 0;
    for (
      var week = math.max(course.weekStart, first);
      week <= last && included < reminderLimit;
      week++
    ) {
      if (!calendar.occurs(course, week)) continue;
      final day = calendar.day(week, course.weekday);
      final start = tz.TZDateTime(
        zone,
        day.year,
        day.month,
        day.day,
        time ~/ 60,
        time % 60,
      );
      if (start.hour != time ~/ 60 || start.minute != time % 60) continue;
      final fire = start.subtract(Duration(minutes: minutes));
      if (!fire.isAfter(now)) continue;
      occurrences.add(CourseReminder(course, start, fire, minutes));
      included++;
    }
  }
  occurrences.sort((a, b) {
    final compare = a.fireAt.compareTo(b.fireAt);
    return compare != 0 ? compare : a.course.id.compareTo(b.course.id);
  });
  return occurrences.take(reminderLimit).toList();
}
