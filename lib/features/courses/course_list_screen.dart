import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/local/hive_course_repository.dart';
import '../../data/models/academic_calendar.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/course.dart';
import 'course_form_sheet.dart';

class CourseListScreen extends StatefulWidget {
  const CourseListScreen({super.key});
  @override
  State<CourseListScreen> createState() => _CourseListScreenState();
}

enum _Scope { all, scheduled, inactive }

class _CourseListScreenState extends State<CourseListScreen> {
  final _repository = HiveCourseRepository();
  final search = TextEditingController();
  _Scope scope = _Scope.all;

  void reset() => setState(() {
    scope = _Scope.all;
    search.clear();
  });

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Widget controls(int total, int inactive) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: '搜索课程、教师、教室或备注',
          suffixIcon: search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: '清空搜索',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(search.clear),
                ),
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final choice in _Scope.values)
            ChoiceChip(
              label: Text(switch (choice) {
                _Scope.all => '全部 $total',
                _Scope.scheduled => '已排课 ${total - inactive}',
                _Scope.inactive => '未排课 $inactive',
              }),
              showCheckmark: false,
              selected: scope == choice,
              onSelected: (_) => setState(() => scope = choice),
            ),
        ],
      ),
      const SizedBox(height: 12),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final box = Hive.box<Map>('courses');
    final settingsBox = Hive.box<Map>('settings');
    return Scaffold(
      appBar: AppBar(
        title: const Text('课程'),
        actions: [
          IconButton(
            onPressed: () => editCourse(
              context,
              AppSettings.fromMap(settingsBox.get('app')),
            ),
            icon: const Icon(Icons.add),
            tooltip: '新增课程',
          ),
        ],
      ),
      body: ValueListenableBuilder<Box<Map>>(
        valueListenable: settingsBox.listenable(),
        builder: (context, settingsValue, child) {
          final settings = AppSettings.fromMap(settingsValue.get('app'));
          return ValueListenableBuilder<Box<Map>>(
            valueListenable: box.listenable(),
            builder: (context, value, child) {
              final calendar = AcademicCalendar(settings);
              final query = search.text.trim().toLowerCase();
              int order(Course course) =>
                  (course.weekday - calendar.firstDay) % 7;
              String? issue(Course course) {
                if (!validPeriods(course, settings)) return '节次超出当前设置';
                if (!calendar.hasOccurrence(course)) return '本学期无匹配日期';
                return null;
              }

              final all = value.values.map(Course.fromMap).toList();
              if (all.isEmpty) {
                return const Center(child: Text('暂无课程，点击右上角新增'));
              }
              final inactive = {
                for (final course in all)
                  if (issue(course) != null) course,
              };
              final courses =
                  all.where((course) {
                    if (scope == _Scope.scheduled &&
                        inactive.contains(course)) {
                      return false;
                    }
                    if (scope == _Scope.inactive &&
                        !inactive.contains(course)) {
                      return false;
                    }
                    return query.isEmpty ||
                        [
                          course.name,
                          course.location,
                          ?course.teacher,
                          ?course.note,
                        ].any((v) => v.toLowerCase().contains(query));
                  }).toList()..sort((a, b) {
                    final day = order(a).compareTo(order(b));
                    if (day != 0) return day;
                    final period = a.startPeriod.compareTo(b.startPeriod);
                    if (period != 0) return period;
                    return a.name.compareTo(b.name);
                  });

              return ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(16),
                itemCount: courses.isEmpty ? 2 : courses.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) return controls(all.length, inactive.length);
                  if (courses.isEmpty) {
                    return Column(
                      children: [
                        const Text('没有匹配的课程'),
                        TextButton(onPressed: reset, child: const Text('清空筛选')),
                      ],
                    );
                  }
                  final course = courses[index - 1];
                  return _CourseTile(
                    title: course.name,
                    subtitle: _formatSubtitle(course, settings, issue(course)),
                    color: Color(course.colorHex),
                    onTap: () => editCourse(context, settings, course: course),
                    onDelete: () async {
                      if (!await confirmCourseDeletion(context, course) ||
                          !context.mounted) {
                        return;
                      }
                      try {
                        await _repository.deleteCourse(course.id);
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('删除失败，请重试')),
                          );
                        }
                      }
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  String _formatSubtitle(Course course, AppSettings settings, String? issue) {
    final weekday = course.weekday >= 1 && course.weekday <= 7
        ? weekdays[course.weekday - 1]
        : '星期无效';
    final period = course.startPeriod == course.endPeriod
        ? '第 ${course.startPeriod} 节'
        : '${course.startPeriod}-${course.endPeriod} 节';
    final times = validPeriods(course, settings)
        ? ' · ${settings.periods[course.startPeriod - 1].startTime}–${settings.periods[course.endPeriod - 1].endTime}'
        : '';
    return [
      '$weekday $period$times',
      '第 ${course.weekStart}–${course.weekEnd} 周 · ${course.location}',
      if ((course.teacher ?? '').isNotEmpty) course.teacher!,
      ?issue,
    ].join('\n');
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
    required this.onDelete,
  });

  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        onTap: onTap,
        title: Text(title),
        subtitle: Text(subtitle),
        leading: Container(
          width: 8,
          height: double.infinity,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        trailing: IconButton(
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline),
          tooltip: '删除',
        ),
      ),
    );
  }
}
