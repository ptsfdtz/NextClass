# NextClass · 本机课表 (Flutter)

A local-first timetable app for students. Android + iOS only. Designed to be visually polished with subtle animations.

## 快速使用

1. 在「设置 → 学期起止日期」选择本学期，再选择每周从周一或周日开始。包含学期第一天的那一周是第 1 周，学期外的日期不会排课。
2. 在「设置 → 每日节次」点常用节数或输入自定义节数后点「应用」。新增时可以指定每节和课间的分钟数。已有时段保持原样，新增节次默认上课 45 分钟、课间 10 分钟。时间跨过午夜时不会保存，可缩短新增时段后重试。减少节数会移除末尾未使用的时段，已排课的节次需要先调整对应课程。
3. 用「上课时间表」逐节修正起止时间。点课表上的周次可按日期跳周，点左右箭头逐周查看。大字号时可横向滑动表格。
4. 点空格新增课程，自动带入所选周、星期和节次。课表页右上角的加号从正在查看的那一周开始，默认选该周在学期内的第一天。点已有课程可修改或删除，重叠课程先从列表选择。
5. 在「课程」按课程名、教师、教室或备注搜索。「已排课」表示本学期至少有一次有效上课日期且节次有效。原课程超出新学期范围时仍保留在「未排课」，点开修正周次或节次即可恢复。
6. 「设置 → 课程提醒」开启本机通知。单门课可以在编辑页指定提前分钟数。停用全局提醒会取消课程通知。课程与设置保存在本设备，清除应用数据会移除记录。

**Product Goals**
- Local-first storage (no login/sync for MVP)
- Fast weekly view of classes
- Easy course editing
- Clean, good-looking UI with motion

**Scope (MVP)**
- Weekly timetable view
- Course add/edit/delete
- Period time settings (1..N periods per day)
- Semester settings (start/end date, week start day)
- Local course notifications on Android and iOS with a global switch and course-specific lead times

**Out of Scope (Later)**
- Cloud sync and accounts
- Complex rules: odd/even weeks, holiday exceptions
- Conflict detection
- Multi-semester archive

**Screens**
1. Home (Weekly Timetable)
2. Course Edit (Bottom Sheet or Full Screen)
3. Course List (All courses)
4. Periods (Edit class time slots)
5. Settings

**Core Flows**
1. Open app -> weekly timetable
2. Tap empty slot -> create course
3. Tap course card -> edit or delete
4. Settings -> adjust semester dates and periods

**Data Models**
**Course**
- id
- name
- teacher
- location
- weekday (1-7)
- startPeriod
- endPeriod
- weekStart
- weekEnd
- colorHex
- note
- reminderEnabled
- reminderMinutes

**Period**
- index
- startTime (HH:mm)
- endTime (HH:mm)

**Semester**
- startDate
- endDate
- weekStartDay (Mon or Sun)

**Architecture**
- Feature-based structure
- Repository layer (local storage)
- Hive listenables for data and a ChangeNotifier for notification scheduling

**Suggested Folder Structure**
```
lib/
  app/
    app.dart
    routes.dart
    theme.dart
  data/
    models/
    repositories/
    local/
  features/
    timetable/
    courses/
    settings/
    reminders/
  widgets/
  utils/
```

**UI Direction**
- Strong visual hierarchy
- Card-based timetable blocks
- Smooth page transitions and subtle entry animations
- Warm gradient or textured background (no flat white)

## Weekly schedule

Set the semester dates and choose Monday or Sunday as the first weekday. Week 1 contains the semester start date. Dates outside the semester are inactive. The arrows change the displayed week. Tap the week label to jump to a date within the semester. Tap an empty cell to add a class starting in that week. Tap an existing block to edit or delete it. Overlapping classes open a chooser.

The course list follows the configured first weekday and retains every saved course, including those outside the active semester. Search covers the course, teacher, location and notes. Existing Hive box names and map keys are unchanged. Periods must be ordered and non-overlapping. A period referenced by a course cannot be removed.

## Local reminders

Enable 课程提醒 in settings to request notification permission. The global lead time applies to all courses. Enable 单独设置提前时间 when editing a course to override the number of minutes for just that class. Turning off the global switch cancels the timetable's scheduled reminders.

The app schedules up to 60 upcoming occurrences using the device time zone and the same academic calendar as the grid. It replenishes the window on startup, resume, edits and hourly while running. Open the app again before that window runs out. Android uses inexact alarms, so power management can affect delivery. A denied permission or failed scheduling attempt is shown in settings with a retry action.

## Development and verification

[Flutter checks](.github/workflows/flutter.yml) run on main and pull requests with read-only repository access. The release workflow publishes only after both platform builds pass.

Tested with Flutter 3.41.2 and Dart 3.11.0. Tests use in-memory Hive boxes, synthetic courses and a fake notification backend. They cover date jumps, week boundaries, editing, custom periods, missed dates, reminder reconciliation and a 320-pixel layout at twice the normal text size.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub --target-platform android-arm64 --split-per-abi
```

On a phone, create a class later today, enable notifications and confirm the next reminder shown in settings. Change its start time, then delete it and check that the old reminder is gone. Repeat after denying and restoring permission. Android reboot delivery and iOS foreground and background delivery still need device testing. Building iOS requires macOS and Xcode.

## 独立的 Android 试用版

需要保留原有应用数据时，可在 PowerShell 中按以下方式打包。应用标识会多一个 `.preview` 后缀，名称带「试用」，数据独立，始终使用调试签名。默认构建仍使用原有标识。示例中的 ARM64 试用包只支持对应架构，构建后在 `build/app/outputs/flutter-apk/` 下查找 `app-arm64-v8a-release.apk`。

```powershell
$previous = $env:ORG_GRADLE_PROJECT_LOCAL_PREVIEW
try {
    $env:ORG_GRADLE_PROJECT_LOCAL_PREVIEW = "true"
    flutter build apk --release --split-per-abi --target-platform android-arm64
} finally {
    $env:ORG_GRADLE_PROJECT_LOCAL_PREVIEW = $previous
}
```

## Android 发布签名

未提供本机配置时，`flutter build apk --release` 生成优化后的测试版，使用调试密钥签名。现有 GitHub 工作流也属于这种情况。请勿将测试版提交到应用商店。

若需用自己的发布密钥，请先参考 [Flutter 官方签名说明](https://docs.flutter.dev/deployment/android#sign-the-app)，在仓库外妥善保管密钥库。在本机新建 UTF-8 格式的 `android/key.properties`，按 Java Properties 规则填写四个字段。

| 字段 | 内容 |
| --- | --- |
| `storeFile` | 密钥库绝对路径或相对 `android/` 的路径，Windows 推荐用正斜杠 |
| `storePassword` | 密钥库密码 |
| `keyAlias` | 要使用的键别名 |
| `keyPassword` | 该键的密码 |

配置文件存在时，缺少字段或密钥库会使构建失败。请勿提交配置、密钥库或密码。正式上架前请确认应用标识、版本号、签名证书和商店要求。已安装应用升级时须保留兼容的标识和签名，先备份本机数据。
