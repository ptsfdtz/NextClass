import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:next_class/app/app.dart';
import 'package:next_class/data/models/app_settings.dart';
import 'package:next_class/data/models/course.dart';
import 'package:next_class/features/courses/course_form_sheet.dart';
import 'package:next_class/features/timetable/timetable_screen.dart';
import 'fake_notifications.dart';

Future<void> finishWrites(WidgetTester tester) async {
  await tester.pump();

  await tester.pumpAndSettle();
}

Future<void> input(WidgetTester tester, String label, String value) async {
  final target = find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );
  await tester.ensureVisible(target);
  await tester.enterText(target, value);
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  final semester = AppSettings.defaults().copyWith(
    semesterStart: DateTime(2026, 8, 30),
    semesterEnd: DateTime(2026, 9, 26),
    weekStartDay: 7,
  );
  final example = Course.fromMap({
    'id': 'sample',
    'name': '离散数学',
    'location': 'A101',
    'weekday': 1,
    'startPeriod': 2,
    'endPeriod': 3,
    'weekStart': 2,
    'weekEnd': 2,
    'note': '教材',
  });
  setUpAll(() async {
    await Hive.openBox<Map>('courses', bytes: Uint8List(0));
    await Hive.openBox<Map>('settings', bytes: Uint8List(0));
  });

  setUp(() async {
    await Hive.box<Map>('courses').clear();
    await Hive.box<Map>('settings').put('app', semester.toMap());
  });
  tearDownAll(() async {
    await Hive.close();
  });

  testWidgets('App shell renders timetable screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(TimetableApp(notifications: FakeNotifications()));
    await tester.pumpAndSettle();

    expect(find.text('周一'), findsOneWidget);
    expect(find.byIcon(Icons.calendar_today), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  testWidgets(
    'Sunday first, weekly visibility, course tap and overlap chooser',
    (tester) async {
      await tester.runAsync(() async {
        await Hive.box<Map>('courses').put('sample', example.toMap());
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TimetableScreen(today: DateTime(2026, 9, 1))),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('周日')).dx,
        lessThan(tester.getTopLeft(find.text('周一')).dx),
      );
      expect(find.textContaining('离散数学'), findsNothing);
      await tap(tester, find.byTooltip('下一周'));
      expect(find.text('第 2 周'), findsOneWidget);
      await tap(tester, find.textContaining('离散数学'));
      expect(find.text('编辑课程'), findsOneWidget);
      expect(find.text('教材'), findsOneWidget);
      await tap(tester, find.byTooltip('关闭'));
      await tester.runAsync(() async {
        await Hive.box<Map>('courses').put('second', {
          ...example.toMap(),
          'id': 'second',
          'name': '数据结构',
          'startPeriod': 3,
          'endPeriod': 4,
        });
      });
      await tester.pumpAndSettle();
      await tap(tester, find.textContaining('2 门重叠'));
      await tap(tester, find.text('数据结构'));
      expect(find.text('编辑课程'), findsOneWidget);
      await tap(tester, find.byTooltip('关闭'));
      await tester.drag(find.byType(ListView).first, const Offset(0, 500));
      await tester.pumpAndSettle();
      await tap(tester, find.text('回本周'));
      expect(find.text('第 1 周'), findsOneWidget);
      expect(find.textContaining('离散数学'), findsNothing);
    },
  );

  testWidgets(
    'tap empty cell presets day, week and period, save and confirm deletion',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TimetableScreen(today: DateTime(2026, 9, 7))),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.bySemanticsLabel('周二 第 2 节新增课程'));
      final form = tester.widget<CourseFormSheet>(find.byType(CourseFormSheet));
      expect(
        (form.initialWeekday, form.initialPeriod, form.initialWeek),
        (2, 2, 2),
      );
      await input(tester, '课程名称', '合成测试');
      await input(tester, '教室', 'B202');
      await input(tester, '结束周', '1');
      await tap(tester, find.text('保存'));
      expect(find.textContaining('结束周不能早于开始周'), findsOneWidget);
      await input(tester, '结束周', '3');
      await tap(tester, find.text('保存'));
      await finishWrites(tester);
      final saved = Course.fromMap(Hive.box<Map>('courses').values.single);
      expect(
        (
          saved.weekday,
          saved.startPeriod,
          saved.endPeriod,
          saved.weekStart,
          saved.weekEnd,
        ),
        (2, 2, 2, 2, 3),
      );
      await tap(tester, find.textContaining('合成测试'));
      await tap(tester, find.byTooltip('删除课程'));
      await tap(tester, find.text('取消'));
      expect(Hive.box<Map>('courses').length, 1);
      await tap(tester, find.byTooltip('删除课程'));
      await tap(tester, find.text('确认删除'));
      await finishWrites(tester);
      expect(Hive.box<Map>('courses').isEmpty, isTrue);
    },
  );

  testWidgets(
    'narrow dark settings prevent lost periods and show denied notification state',
    (tester) async {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.runAsync(() async {
        await Hive.box<Map>(
          'settings',
        ).put('app', semester.copyWith(themeMode: 'dark').toMap());
        await Hive.box<Map>('courses').put('late', {
          ...example.toMap(),
          'id': 'late',
          'startPeriod': 7,
          'endPeriod': 8,
        });
      });
      final fake = FakeNotifications()..granted = false;
      await tester.pumpWidget(TimetableApp(notifications: fake));
      await tester.pumpAndSettle();
      expect(fake.prompts, 0);
      await tap(tester, find.text('设置'));
      await tap(tester, find.text('每日节次'));
      await tap(tester, find.text('6 节'));
      expect(find.textContaining('请先调整课程'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        AppSettings.fromMap(Hive.box<Map>('settings').get('app')).periodCount,
        8,
      );
      await tap(tester, find.text('课程提醒'));
      await finishWrites(tester);
      expect(fake.prompts, 1);
      expect(find.textContaining('系统通知未授权'), findsOneWidget);
      fake.granted = true;
      await tap(tester, find.text('重试'));
      expect(fake.prompts, 2);
      expect(find.textContaining('系统通知未授权'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('header creates a course starting in the browsed week', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TimetableScreen(today: DateTime(2026, 9, 1))),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('下一周'));
    await tap(tester, find.byTooltip('新增课程'));
    final form = tester.widget<CourseFormSheet>(find.byType(CourseFormSheet));
    expect(form.initialWeek, 2);
    expect(form.initialWeekday, DateTime.sunday);
    await tap(tester, find.byTooltip('关闭'));
  });

  testWidgets(
    'custom daily period count supports nine without losing previous times',
    (tester) async {
      await tester.pumpWidget(TimetableApp(notifications: FakeNotifications()));
      await tester.pumpAndSettle();
      await tap(tester, find.text('设置'));
      await tap(tester, find.text('每日节次'));
      expect(find.text('自定义节数'), findsOneWidget);
      await input(tester, '自定义节数', '9');
      await tap(tester, find.text('应用'));
      await finishWrites(tester);
      final saved = AppSettings.fromMap(Hive.box<Map>('settings').get('app'));
      expect(saved.periodCount, 9);
      expect(saved.periods.first.startTime, '08:00');
      expect(saved.periods.last.startTime, '17:50');
      expect(saved.periods.last.endTime, '18:35');
    },
  );

  testWidgets(
    'course list honours Sunday week start and marks inactive records',
    (tester) async {
      await tester.runAsync(() async {
        final box = Hive.box<Map>('courses');
        await box.put('sample', example.toMap());
        await box.put('sunday', {
          ...example.toMap(),
          'id': 'sunday',
          'name': '周日课程',
          'weekday': 7,
        });
        await box.put('old', {
          ...example.toMap(),
          'id': 'old',
          'name': '过往课程',
          'weekStart': 8,
          'weekEnd': 10,
        });
      });
      await tester.pumpWidget(TimetableApp(notifications: FakeNotifications()));
      await tester.pumpAndSettle();
      await tap(tester, find.text('课程'));
      expect(
        tester.getTopLeft(find.text('周日课程')).dy,
        lessThan(tester.getTopLeft(find.text('离散数学')).dy),
      );
      expect(find.textContaining('本学期无匹配日期'), findsOneWidget);
      expect(Hive.box<Map>('courses').length, 3);
    },
  );

  testWidgets('twofold system text fits a 320px timetable and settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(TimetableApp(notifications: FakeNotifications()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('设置'));
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('上课时间表'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'date jump selects the matching academic week and returns to today',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TimetableScreen(today: DateTime(2026, 9, 7))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('第 2 周'), findsOneWidget);
      await tap(tester, find.byTooltip('按日期跳转'));
      await tap(tester, find.text('21'));
      await tap(tester, find.text('跳转'));
      expect(find.text('第 4 周'), findsOneWidget);
      await tap(tester, find.text('回本周'));
      expect(find.text('第 2 周'), findsOneWidget);
    },
  );

  testWidgets(
    'custom count rejects overflow without writes and retries a shorter day',
    (tester) async {
      await tester.pumpWidget(TimetableApp(notifications: FakeNotifications()));
      await tester.pumpAndSettle();
      await tap(tester, find.text('设置'));
      await tap(tester, find.text('每日节次'));
      await input(tester, '自定义节数', '0');
      await tap(tester, find.text('应用'));
      expect(find.textContaining('至少需要'), findsOneWidget);
      await input(tester, '自定义节数', '15');
      await tap(tester, find.text('应用'));
      expect(find.textContaining('跨过午夜'), findsOneWidget);
      final prefs = Hive.box<Map>('settings');
      expect(AppSettings.fromMap(prefs.get('app')).periodCount, 8);
      await input(tester, '新增课时（分钟）', '40');
      await input(tester, '新增课间（分钟）', '5');
      await tap(tester, find.text('应用'));
      await finishWrites(tester);
      final saved = AppSettings.fromMap(prefs.get('app'));
      expect(saved.periodCount, 15);
      expect(saved.periods.last.endTime, '22:55');
      await tap(tester, find.text('每日节次'));
      await input(tester, '自定义节数', '1');
      await tap(tester, find.text('应用'));
      await finishWrites(tester);
      expect(AppSettings.fromMap(prefs.get('app')).periodCount, 1);
    },
  );

  testWidgets(
    'inactive search, correction and clearing filters restore an old course',
    (tester) async {
      await tester.runAsync(() async {
        final box = Hive.box<Map>('courses');
        await box.put('sample', example.toMap());
        await box.put('old', {
          ...example.toMap(),
          'id': 'old',
          'name': '待调整课程',
          'note': '待确认教材',
          'teacher': '示例教师',
          'location': 'B305',
          'weekStart': 9,
          'weekEnd': 10,
        });
      });
      await tester.pumpWidget(TimetableApp(notifications: FakeNotifications()));
      await tester.pumpAndSettle();
      await tap(tester, find.text('课程'));
      await tap(tester, find.text('未排课 1'));
      expect(find.text('离散数学'), findsNothing);
      for (final q in ['待调整', '示例教师', '待确认教材', 'b305']) {
        await tester.enterText(find.byType(TextField), q);
        await tester.pumpAndSettle();
        expect(find.text('待调整课程'), findsOneWidget);
      }
      await tap(tester, find.text('待调整课程'));
      await input(tester, '开始周', '2');
      await input(tester, '结束周', '3');
      await tap(tester, find.text('保存'));
      await finishWrites(tester);
      expect(find.text('没有匹配的课程'), findsOneWidget);
      await tap(tester, find.text('清空筛选'));
      expect(find.text('已排课 2'), findsOneWidget);
      expect(find.text('待调整课程'), findsOneWidget);
      expect(find.textContaining('08:55–10:45'), findsNWidgets(2));
      final corrected = Course.fromMap(Hive.box<Map>('courses').get('old')!);
      expect((corrected.weekStart, corrected.weekEnd), (2, 3));
      expect(corrected.note, '待确认教材');
      expect(corrected.teacher, '示例教师');
    },
  );

  testWidgets('a reversed old date range can be opened for repair', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final invalid = semester.copyWith(semesterStart: DateTime(2026, 10, 12));
      await Hive.box<Map>('settings').put('app', invalid.toMap());
    });
    await tester.pumpWidget(TimetableApp(notifications: FakeNotifications()));
    await tester.pumpAndSettle();
    expect(find.textContaining('日期顺序有误'), findsOneWidget);
    await tap(tester, find.text('设置'));
    await tap(tester, find.text('学期起止日期'));
    expect(find.byType(DateRangePickerDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'changing tabs dismisses course search without dropping its text',
    (tester) async {
      await tester.runAsync(() async {
        await Hive.box<Map>('courses').put('sample', example.toMap());
      });
      await tester.pumpWidget(TimetableApp(notifications: FakeNotifications()));
      await tester.pumpAndSettle();
      await tap(tester, find.text('课程'));
      await tester.enterText(find.byType(TextField), '教材');
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await tap(tester, find.text('课表'));
      expect(tester.testTextInput.isVisible, isFalse);
      await tap(tester, find.text('课程'));
      expect(find.text('教材'), findsOneWidget);
      expect(find.text('离散数学'), findsOneWidget);
    },
  );
}
