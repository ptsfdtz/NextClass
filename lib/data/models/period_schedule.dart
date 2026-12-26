import 'academic_calendar.dart';
import 'period.dart';

/// Keep existing times. A generated session may not run past the local day.
List<Period> resizePeriods(
  List<Period> current,
  int count, {
  int lessonMinutes = 45,
  int breakMinutes = 10,
}) {
  if (count < 1) throw const FormatException('每天至少需要一节课');
  final result = current.take(count).toList();
  if (count > current.length) {
    if (lessonMinutes < 1 ||
        lessonMinutes >= 1440 ||
        breakMinutes < 0 ||
        breakMinutes >= 1440) {
      throw const FormatException('请输入有效的课时和课间分钟数');
    }
    String clock(int value) =>
        "${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}";
    final last = current.isEmpty ? null : minuteOfDay(current.last.endTime);
    if (current.isNotEmpty && last == null) {
      throw const FormatException('请先修正最后一节的结束时间');
    }
    var start = last == null ? 8 * 60 : last + breakMinutes;
    for (var index = current.length + 1; index <= count; index++) {
      final end = start + lessonMinutes;
      if (end >= 24 * 60) {
        throw FormatException('第 $index 节将跨过午夜，请减少节数、缩短新增课时或提前原有课程。');
      }
      result.add(
        Period(index: index, startTime: clock(start), endTime: clock(end)),
      );
      start = end + breakMinutes;
    }
  }
  final problem = periodError(result);
  if (problem != null) throw FormatException('$problem，请先调整上课时间表。');
  return result;
}
