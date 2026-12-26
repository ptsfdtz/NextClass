import 'package:flutter/material.dart';

import '../../data/local/hive_course_repository.dart';
import '../../data/models/academic_calendar.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/course.dart';

const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

Future<void> editCourse(
  BuildContext context,
  AppSettings settings, {
  Course? course,
  int? weekday,
  int? period,
  int? week,
}) async {
  final repository = HiveCourseRepository();
  await showModalBottomSheet<Course>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => CourseFormSheet(
      initial: course,
      maxPeriods: settings.periodCount,
      initialWeekday: weekday,
      initialPeriod: period,
      initialWeek: week,
      settings: settings,
      onSave: repository.saveCourse,
      onDelete: course == null
          ? null
          : () => repository.deleteCourse(course.id),
    ),
  );
}

Future<bool> confirmCourseDeletion(BuildContext context, Course course) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除课程？'),
        content: Text('将删除「${course.name}」的全部周次和关联提醒。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    ) ??
    false;

class CourseFormSheet extends StatefulWidget {
  const CourseFormSheet({
    super.key,
    this.initial,
    required this.maxPeriods,
    this.settings,
    this.initialWeekday,
    this.initialPeriod,
    this.initialWeek,
    this.onSave,
    this.onDelete,
  });

  final Course? initial;
  final int maxPeriods;
  final AppSettings? settings;
  final int? initialWeekday, initialPeriod, initialWeek;
  final Future<void> Function(Course)? onSave;
  final Future<void> Function()? onDelete;

  @override
  State<CourseFormSheet> createState() => _CourseFormSheetState();
}

class _CourseFormSheetState extends State<CourseFormSheet> {
  final _formKey = GlobalKey<FormState>();
  static const _colors = [
    Color(0xFF5B8DEF),
    Color(0xFF36C9A5),
    Color(0xFFF4A261),
    Color(0xFFE76F51),
    Color(0xFF6C63FF),
    Color(0xFF2A9D8F),
    Color(0xFFF2C14E),
    Color(0xFFEF476F),
  ];
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _room = TextEditingController(text: widget.initial?.location);
  late final _teacher = TextEditingController(text: widget.initial?.teacher);
  late final _note = TextEditingController(text: widget.initial?.note);
  late final _first = TextEditingController(
    text: (widget.initial?.weekStart ?? widget.initialWeek ?? 1).toString(),
  );
  late final _last = TextEditingController(
    text:
        (widget.initial?.weekEnd ??
                (widget.settings == null
                    ? 20
                    : AcademicCalendar(widget.settings!).lastWeek))
            .toString(),
  );
  late final _minutes = TextEditingController(
    text:
        (widget.initial?.reminderMinutes ??
                widget.settings?.reminderMinutes ??
                10)
            .toString(),
  );
  late int _day = (widget.initial?.weekday ?? widget.initialWeekday ?? 1).clamp(
    1,
    7,
  );
  late int _start = (widget.initial?.startPeriod ?? widget.initialPeriod ?? 1)
      .clamp(1, widget.maxPeriods);
  late int _end =
      (widget.initial?.endPeriod ?? widget.initialPeriod ?? _start + 1).clamp(
        1,
        widget.maxPeriods,
      );
  late int _color = widget.initial?.colorHex ?? _colors.first.toARGB32();
  late bool _custom = widget.initial?.reminderEnabled ?? false;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _room,
      _teacher,
      _note,
      _first,
      _last,
      _minutes,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void problem(String message) => setState(() => error = message);

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      problem('请填写课程名称和教室');
      return;
    }
    final first = int.tryParse(_first.text.trim()) ?? 0;
    final last = int.tryParse(_last.text.trim()) ?? 0;
    final minutes = int.tryParse(_minutes.text.trim());
    if (first < 1 || last < first) {
      problem('周次从 1 开始，结束周不能早于开始周');
      return;
    }
    if (_end < _start) {
      problem('结束节次不能早于开始节次');
      return;
    }
    if (_custom && (minutes == null || minutes < 0 || minutes > 1440)) {
      problem('请填写 0 到 1440 分钟之间的整数');
      return;
    }
    final result = Course(
      id:
          widget.initial?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      name: _name.text.trim(),
      location: _room.text.trim(),
      teacher: _teacher.text.trim().isEmpty ? null : _teacher.text.trim(),
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      weekday: _day,
      startPeriod: _start,
      endPeriod: _end,
      weekStart: first,
      weekEnd: last,
      colorHex: _color,
      reminderEnabled: _custom,
      reminderMinutes: _custom
          ? minutes!
          : widget.initial?.reminderMinutes ?? 10,
    );
    final settings = widget.settings;
    if (settings != null) {
      final academic = AcademicCalendar(settings);
      if (!academic.hasOccurrence(result)) {
        problem('本学期内没有匹配的上课日期，请检查周次和星期');
        return;
      }
    }
    setState(() => busy = true);
    try {
      await widget.onSave?.call(result);
      if (mounted) Navigator.pop(context, result);
    } catch (_) {
      if (mounted) {
        setState(() {
          error = '保存失败，请检查本机可用空间后重试';
          busy = false;
        });
      }
    }
  }

  Future<void> _remove() async {
    if (!await confirmCourseDeletion(context, widget.initial!) || !mounted) {
      return;
    }
    setState(() => busy = true);
    try {
      await widget.onDelete!();
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          error = '删除失败，请重试';
          busy = false;
        });
      }
    }
  }

  Widget _select(
    String label,
    int value,
    int count,
    ValueChanged<int> change, {
    bool day = false,
  }) => DropdownButtonFormField<int>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (var i = 1; i <= count; i++)
        DropdownMenuItem(
          value: i,
          child: Text(day ? weekdays[i - 1] : '第 $i 节'),
        ),
    ],
    onChanged: busy
        ? null
        : (v) {
            if (v != null) setState(() => change(v));
          },
  );

  Widget _number(TextEditingController field, String label) => TextFormField(
    controller: field,
    decoration: InputDecoration(labelText: label),
    keyboardType: TextInputType.number,
  );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    Widget pair(Widget first, Widget second) {
      final stack =
          MediaQuery.sizeOf(context).width < 350 ||
          MediaQuery.textScalerOf(context).scale(16) > 21;
      return stack
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [first, gap, second],
            )
          : Row(
              children: [
                Expanded(child: first),
                const SizedBox(width: 12),
                Expanded(child: second),
              ],
            );
    }

    final settings = widget.settings;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.initial == null ? '新增课程' : '编辑课程',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (widget.onDelete != null)
                      IconButton(
                        tooltip: '删除课程',
                        onPressed: busy ? null : _remove,
                        icon: const Icon(Icons.delete_outline),
                      ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: busy ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                gap,
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: '课程名称'),
                  validator: (s) =>
                      s == null || s.trim().isEmpty ? '请输入课程名称' : null,
                ),
                gap,
                TextFormField(
                  controller: _room,
                  decoration: const InputDecoration(labelText: '教室'),
                  validator: (s) =>
                      s == null || s.trim().isEmpty ? '请输入教室' : null,
                ),
                gap,
                TextFormField(
                  controller: _teacher,
                  decoration: const InputDecoration(labelText: '教师 (可选)'),
                ),
                gap,
                _select('星期', _day, 7, (v) => _day = v, day: true),
                gap,
                pair(
                  _select('开始节次', _start, widget.maxPeriods, (v) => _start = v),
                  _select('结束节次', _end, widget.maxPeriods, (v) => _end = v),
                ),
                gap,
                pair(_number(_first, '开始周'), _number(_last, '结束周')),
                if (settings != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '当前学期共 ${AcademicCalendar(settings).weeks} 周，超出学期的日期不会排课。',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                gap,
                TextFormField(
                  controller: _note,
                  decoration: const InputDecoration(labelText: '备注 (可选)'),
                  maxLines: 2,
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('单独设置提前时间'),
                  subtitle: Text(
                    settings?.reminderEnabled == true
                        ? '关闭时使用全局提前时间'
                        : '开启全局课程提醒后生效',
                  ),
                  value: _custom,
                  onChanged: (v) => setState(() => _custom = v),
                ),
                if (_custom) ...[_number(_minutes, '提前分钟数'), gap],
                Wrap(
                  children: [
                    for (final (index, color) in _colors.indexed)
                      IconButton(
                        tooltip: '课程颜色 ${index + 1}',
                        onPressed: () =>
                            setState(() => _color = color.toARGB32()),
                        icon: Icon(
                          _color == color.toARGB32()
                              ? Icons.check_circle
                              : Icons.circle,
                          color: color,
                          size: 30,
                        ),
                      ),
                  ],
                ),
                if (error != null) ...[
                  gap,
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                gap,
                FilledButton(
                  onPressed: busy ? null : _submit,
                  child: Text(busy ? '保存中' : '保存'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
