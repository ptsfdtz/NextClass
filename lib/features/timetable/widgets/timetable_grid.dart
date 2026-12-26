import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../data/models/academic_calendar.dart';
import '../../../data/models/course.dart';
import '../../../data/models/period.dart';
import '../../courses/course_form_sheet.dart';

class TimetableGrid extends StatelessWidget {
  const TimetableGrid({
    super.key,
    required this.courses,
    required this.periods,
    this.dates,
    this.enabled,
    this.today,
    this.onAdd,
    this.onEdit,
  });

  final List<Course> courses;
  final List<Period> periods;
  final List<DateTime>? dates;
  final bool Function(DateTime)? enabled;
  final DateTime? today;
  final void Function(int weekday, int period)? onAdd;
  final ValueChanged<Course>? onEdit;
  static const _height = 88.0;
  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final current = civilDate(today ?? DateTime.now());
    final days =
        dates ??
        List.generate(
          7,
          (i) => current.add(Duration(days: i + 1 - current.weekday)),
        );
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Give large text more room instead of shrinking it back into fixed cells.
        final scale = math.max(
          1.0,
          MediaQuery.textScalerOf(context).scale(12) / 12,
        );
        final width = math.max(342.0 * scale, constraints.maxWidth);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: TweenAnimationBuilder<double>(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              tween: Tween(begin: 0, end: 1),
              builder: (_, value, child) =>
                  Opacity(opacity: value, child: child),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 43 * scale,
                    child: Column(
                      children: [
                        SizedBox(
                          height: 46 * scale + 8,
                          child: const Center(
                            child: Text('节次', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                        for (final (index, p) in periods.indexed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: _gap),
                            child: SizedBox(
                              height: _height * scale,
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Column(
                                    children: [
                                      Text(
                                        '${index + 1}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${p.startTime}\n${p.endTime}',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (final day in days)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: _gap),
                        child: _column(context, day, current, scale),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _column(
    BuildContext context,
    DateTime day,
    DateTime current,
    double scale,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final valid = enabled?.call(day) ?? true;
    final label = weekdays[day.weekday - 1];
    final inDay =
        courses
            .where(
              (c) =>
                  c.weekday == day.weekday &&
                  c.startPeriod > 0 &&
                  c.endPeriod >= c.startPeriod &&
                  c.endPeriod <= periods.length,
            )
            .toList()
          ..sort((a, b) => a.startPeriod.compareTo(b.startPeriod));
    final children = <Widget>[
      Container(
        height: 46 * scale,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: day == current
              ? scheme.primaryContainer
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(8),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: valid ? scheme.onSurface : scheme.outline,
                ),
              ),
              Text(
                '${day.month}/${day.day}',
                style: TextStyle(
                  fontSize: 11,
                  color: valid ? scheme.onSurface : scheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
    ];
    var index = 0;
    for (var period = 1; period <= periods.length;) {
      final first = period;
      if (index >= inDay.length || inDay[index].startPeriod > first) {
        children.add(
          Semantics(
            label: valid ? '$label 第 $first 节新增课程' : '学期外',
            child: SizedBox(
              height: _height * scale,
              child: Material(
                color: valid ? scheme.surface : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: valid && onAdd != null
                      ? () => onAdd!(day.weekday, first)
                      : null,
                ),
              ),
            ),
          ),
        );
        period++;
      } else {
        // Preserve overlapping courses. Open a chooser for the full group
        // instead of letting the first block swallow later start periods.
        var last = inDay[index].endPeriod;
        final group = <Course>[];
        while (index < inDay.length && inDay[index].startPeriod <= last) {
          final next = inDay[index++];
          last = math.max(last, next.endPeriod);
          group.add(next);
        }
        children.add(
          _course(
            context,
            group,
            (_height * scale + _gap) * (last - first + 1) - _gap,
            scale,
          ),
        );
        period = last + 1;
      }
      children.add(const SizedBox(height: _gap));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _course(
    BuildContext context,
    List<Course> group,
    double height,
    double scale,
  ) {
    final first = group.first;
    final color = Color(first.colorHex);
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      child: Material(
        color: Color.alphaBlend(color.withValues(alpha: .2), scheme.surface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: color.withValues(alpha: .65)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onEdit == null ? null : () => _open(context, group),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Center(
              child: Text(
                group.length == 1
                    ? '${first.name}\n${first.location}'
                    : '${group.length} 门重叠\n${first.name}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                maxLines: math.max(2, (height / (19 * scale)).floor()),
                overflow: TextOverflow.ellipsis,
                semanticsLabel: group
                    .map((c) => '${c.name} ${c.location}')
                    .join('，'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, List<Course> group) async {
    final selected = group.length == 1
        ? group.first
        : await showModalBottomSheet<Course>(
            context: context,
            builder: (ctx) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  const ListTile(title: Text('选择要编辑的课程')),
                  for (final course in group)
                    ListTile(
                      title: Text(course.name),
                      subtitle: Text(
                        '第 ${course.startPeriod}–${course.endPeriod} 节 · ${course.location}',
                      ),
                      onTap: () => Navigator.pop(ctx, course),
                    ),
                ],
              ),
            ),
          );
    if (selected != null && context.mounted) onEdit?.call(selected);
  }
}
