import 'package:flutter/material.dart';
import '../../../data/models/academic_calendar.dart';
import '../../../data/models/app_settings.dart';

class TimetableHeader extends StatelessWidget {
  const TimetableHeader({
    super.key,
    required this.settings,
    this.onAdd,
    this.week,
    this.onWeek,
    this.today,
  });
  final AppSettings settings;
  final VoidCallback? onAdd;
  final int? week;
  final ValueChanged<int?>? onWeek;
  final DateTime? today;

  String _date(DateTime value) => '${value.month}月${value.day}日';

  Future<void> jump(
    BuildContext context,
    AcademicCalendar calendar,
    int selected,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: calendar.firstActiveDate(selected),
      firstDate: calendar.start,
      lastDate: calendar.end,
      helpText: '选择日期跳转到所在周',
      confirmText: '跳转',
    );
    if (picked != null && context.mounted) {
      onWeek?.call(calendar.weekOf(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = today ?? DateTime.now();
    final calendar = AcademicCalendar(settings);
    final selected = week ?? calendar.nearestWeek(now);
    final days = calendar.dates(selected);
    final current = calendar.nearestWeek(now);
    final active = calendar.contains(now);
    final status = active
        ? '本周'
        : civilDate(now).isBefore(calendar.start)
        ? '学期未开始'
        : '学期已结束';

    final compact =
        MediaQuery.sizeOf(context).width < 350 ||
        MediaQuery.textScalerOf(context).scale(16) > 21;
    final reset = TextButton(
      onPressed: selected == current ? null : () => onWeek?.call(null),
      child: Text(active ? '回本周' : '回学期边界'),
    );
    if (calendar.weeks == 0) {
      return const Text('学期日期顺序有误，请在设置中重选起止日期。');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${days.first.year} 年 · ${_date(days.first)} – ${days.first.year == days.last.year ? '' : '${days.last.year} 年 · '}${_date(days.last)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              tooltip: '新增课程',
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              onPressed: selected > 1 ? () => onWeek?.call(selected - 1) : null,
              tooltip: '上一周',
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Tooltip(
                message: '按日期跳转',
                child: TextButton(
                  onPressed: onWeek == null
                      ? null
                      : () => jump(context, calendar, selected),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          '第 $selected 周',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: selected < calendar.weeks
                  ? () => onWeek?.call(selected + 1)
                  : null,
              tooltip: '下一周',
              icon: const Icon(Icons.chevron_right),
            ),
            if (!compact) reset,
          ],
        ),
        if (compact && selected != current)
          Align(alignment: Alignment.centerRight, child: reset),
        Text(
          '${!active || selected == current ? '$status · ' : ''}共 ${calendar.weeks} 周 · 点空格新增，点课程编辑',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
