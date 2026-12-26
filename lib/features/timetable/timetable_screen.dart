import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/models/academic_calendar.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/course.dart';
import '../courses/course_form_sheet.dart';
import 'widgets/timetable_grid.dart';
import 'widgets/timetable_header.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key, this.today});
  final DateTime? today;
  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen>
    with WidgetsBindingObserver {
  DateTime? _selectedDate;
  Timer? _midnight;
  DateTime get today => widget.today ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    if (widget.today != null) return;
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        setState(() {});
        _scheduleRefresh();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
      _scheduleRefresh();
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.scaffoldBackgroundColor;
    final tinted = Color.alphaBlend(
      theme.colorScheme.primary.withValues(alpha: .08),
      surface,
    );
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [surface, tinted],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: SafeArea(
        child: ValueListenableBuilder<Box<Map>>(
          valueListenable: Hive.box<Map>('settings').listenable(keys: ['app']),
          builder: (context, box, _) {
            final settings = AppSettings.fromMap(box.get('app'));
            final calendar = AcademicCalendar(settings);
            final current = calendar.nearestWeek(today);
            final selected = _selectedDate;
            final week = selected == null || !calendar.contains(selected)
                ? current
                : calendar.weekOf(selected);
            return ListView(
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 20),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: TimetableHeader(
                    settings: settings,
                    week: week,
                    today: today,
                    onWeek: (n) => setState(() {
                      _selectedDate = n == null || n == current
                          ? null
                          : calendar.firstActiveDate(n);
                    }),
                    onAdd: calendar.weeks == 0
                        ? null
                        : () => editCourse(
                            context,
                            settings,
                            week: week,
                            weekday: calendar.firstActiveDate(week).weekday,
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<Box<Map>>(
                  valueListenable: Hive.box<Map>('courses').listenable(),
                  builder: (context, box, _) {
                    final courses = box.values
                        .map(Course.fromMap)
                        .where(
                          (c) =>
                              calendar.occurs(c, week) &&
                              validPeriods(c, settings),
                        )
                        .toList();
                    return TimetableGrid(
                      key: ValueKey((week, calendar.firstDay)),
                      courses: courses,
                      periods: settings.periods,
                      dates: calendar.dates(week),
                      enabled: calendar.contains,
                      today: today,
                      onAdd: (weekday, period) => editCourse(
                        context,
                        settings,
                        weekday: weekday,
                        period: period,
                        week: week,
                      ),
                      onEdit: (course) =>
                          editCourse(context, settings, course: course),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
