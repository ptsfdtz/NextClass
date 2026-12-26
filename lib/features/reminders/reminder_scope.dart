import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/course.dart';
import 'backend.dart';
import 'planner.dart';
import 'reminder_controller.dart';

class ReminderScope extends StatefulWidget {
  const ReminderScope({super.key, required this.child, this.backend});
  final Widget child;
  final ReminderBackend? backend;

  static ReminderController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ControllerHost>()!.notifier!;

  @override
  State<ReminderScope> createState() => _ReminderScopeState();
}

class _ControllerHost extends InheritedNotifier<ReminderController> {
  const _ControllerHost({required super.notifier, required super.child});
}

class _ReminderScopeState extends State<ReminderScope>
    with WidgetsBindingObserver {
  final settings = Hive.box<Map>('settings');
  final courses = Hive.box<Map>('courses');
  late final ReminderController controller;
  late final StreamSubscription<BoxEvent> settingsSubscription,
      coursesSubscription;
  Timer? topUp;

  @override
  void initState() {
    super.initState();
    controller = ReminderController(
      backend: widget.backend ?? SystemNotifications(),
      settings: () => AppSettings.fromMap(settings.get('app')),
      courses: () => courses.values.map(Course.fromMap),
    );
    settingsSubscription = settings
        .watch(key: 'app')
        .listen((_) => controller.refresh());
    coursesSubscription = courses.watch().listen((_) => controller.refresh());
    WidgetsBinding.instance.addObserver(this);
    topUp = Timer.periodic(const Duration(hours: 1), (_) {
      if (controller.settings().reminderEnabled) controller.refresh();
    });
    controller.refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) controller.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    topUp?.cancel();
    settingsSubscription.cancel();
    coursesSubscription.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _ControllerHost(notifier: controller, child: widget.child);
}

class ReminderStatus extends StatelessWidget {
  const ReminderStatus({super.key, required this.enabled});
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final controller = ReminderScope.of(context);
    final first = controller.scheduled.firstOrNull;
    final problem = controller.problem;
    final message =
        problem ??
        (!enabled
            ? '关闭后，所有课程的本地提醒都会取消。'
            : first == null
            ? '当前学期内没有待安排的未来提醒。'
            : '已安排 ${controller.scheduled.length} 条，下次为 ${first.fireAt.month} 月 ${first.fireAt.day} 日 ${clock(first.fireAt)} · ${first.course.name}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (controller.busy)
          const LinearProgressIndicator()
        else
          Text(
            message,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: problem == null
                  ? null
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        if (enabled) ...[
          const SizedBox(height: 6),
          Text(
            '按设备时区安排最近 $reminderLimit 条。打开应用会自动补充，实际送达时间受系统省电策略影响。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (problem != null && controller.backend.supported)
          TextButton.icon(
            onPressed: controller.busy
                ? null
                : () => controller.refresh(requestPermission: enabled),
            icon: const Icon(Icons.refresh),
            label: const Text('重试'),
          ),
      ],
    );
  }
}
