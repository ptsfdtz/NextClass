import 'app_settings.dart';
import 'course.dart';
import 'period.dart';

/// Calendar dates are represented at UTC midnight. They are labels, not
/// instants. This keeps adjacent dates one day apart across DST transitions.
DateTime civilDate(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

class AcademicCalendar {
  AcademicCalendar(AppSettings settings)
    : start = civilDate(settings.semesterStart),
      end = civilDate(settings.semesterEnd),
      firstDay = settings.weekStartDay == DateTime.sunday
          ? DateTime.sunday
          : DateTime.monday;

  final DateTime start, end;
  final int firstDay;

  late final DateTime firstWeek = start.subtract(
    Duration(days: (start.weekday - firstDay) % 7),
  );

  int get weeks =>
      end.isBefore(start) ? 0 : end.difference(firstWeek).inDays ~/ 7 + 1;
  int get lastWeek => weeks < 1 ? 1 : weeks;
  int weekOf(DateTime value) =>
      (civilDate(value).difference(firstWeek).inDays / 7).floor() + 1;
  int nearestWeek(DateTime value) => weekOf(value).clamp(1, lastWeek);
  bool contains(DateTime value) {
    final d = civilDate(value);
    return !d.isBefore(start) && !d.isAfter(end);
  }

  DateTime weekStart(int week) => firstWeek.add(Duration(days: (week - 1) * 7));
  DateTime day(int week, int weekday) =>
      weekStart(week).add(Duration(days: (weekday - firstDay) % 7));
  List<DateTime> dates(int week) =>
      List.generate(7, (i) => weekStart(week).add(Duration(days: i)));

  bool occurs(Course course, int week) =>
      course.weekday >= 1 &&
      course.weekday <= 7 &&
      week >= course.weekStart &&
      week <= course.weekEnd &&
      week >= 1 &&
      week <= weeks &&
      contains(day(week, course.weekday));

  /// Only the first matching week can lose a day to the semester start.
  bool hasOccurrence(Course course) {
    final first = course.weekStart.clamp(1, lastWeek);
    return occurs(course, first) || occurs(course, first + 1);
  }

  DateTime firstActiveDate(int week) {
    final value = weekStart(week);
    return value.isBefore(start) ? start : value;
  }
}

int? minuteOfDay(String raw) {
  final match = RegExp(r'^([0-9]{1,2}):([0-9]{2})$').firstMatch(raw);
  if (match == null) return null;
  final h = int.parse(match[1]!);
  final m = int.parse(match[2]!);
  return h < 24 && m < 60 ? h * 60 + m : null;
}

String? periodError(List<Period> periods) {
  int previousEnd = 0;
  for (final (index, period) in periods.indexed) {
    final start = minuteOfDay(period.startTime);
    final end = minuteOfDay(period.endTime);
    if (start == null || end == null || start >= end) {
      return '第 ${index + 1} 节的结束时间必须晚于开始时间';
    }
    if (start < previousEnd) return '第 ${index + 1} 节与前一节重叠或顺序有误';
    previousEnd = end;
  }
  return periods.isEmpty ? '至少需要一节课' : null;
}

bool validPeriods(Course course, AppSettings settings) =>
    course.startPeriod >= 1 &&
    course.endPeriod >= course.startPeriod &&
    course.endPeriod <= settings.periodCount;
