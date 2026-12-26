import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/local/hive_settings_repository.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/course.dart';
import '../reminders/reminder_scope.dart';
import '../../data/models/period.dart';
import 'period_editor_sheet.dart';
import 'period_count_sheet.dart';

class SettingsScreen extends StatelessWidget {
  SettingsScreen({super.key});

  final _repository = HiveSettingsRepository();

  @override
  Widget build(BuildContext context) {
    final settingsBox = Hive.box<Map>('settings');

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ValueListenableBuilder<Box<Map>>(
        valueListenable: settingsBox.listenable(),
        builder: (context, value, child) {
          final settings = AppSettings.fromMap(value.get('app'));
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _SettingsSection(
                title: '学期设置',
                children: [
                  _SettingsTile(
                    label: '学期起止日期',
                    value: _formatRange(
                      settings.semesterStart,
                      settings.semesterEnd,
                    ),
                    onTap: () => _editSemesterRange(context, settings),
                  ),
                  _SettingsTile(
                    label: '一周起始日',
                    value: settings.weekStartDay == 1 ? '周一' : '周日',
                    onTap: () => _editWeekStart(context, settings),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _SettingsSection(
                title: '节次设置',
                children: [
                  _SettingsTile(
                    label: '每日节次',
                    value: '${settings.periodCount} 节',
                    onTap: () => _editPeriodCount(context, settings),
                  ),
                  _SettingsTile(
                    label: '上课时间表',
                    value: '编辑',
                    onTap: () => _editPeriods(context, settings),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _SettingsSection(
                title: '主题',
                children: [
                  _SettingsTile(
                    label: '主题风格',
                    value: _presetLabel(settings.themePreset),
                    onTap: () => _editThemePreset(context, settings),
                  ),
                  _SettingsTile(
                    label: '显示模式',
                    value: _themeModeLabel(settings.themeMode),
                    onTap: () => _editThemeMode(context, settings),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _SettingsSection(
                title: '提醒',
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('课程提醒'),
                    value: settings.reminderEnabled,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (value) async {
                      final reminders = ReminderScope.of(context);
                      if (await _save(
                            context,
                            settings.copyWith(reminderEnabled: value),
                          ) &&
                          value) {
                        await reminders.refresh(requestPermission: true);
                      }
                    },
                  ),
                  _SettingsTile(
                    label: '提前时间',
                    value: '${settings.reminderMinutes} 分钟',
                    enabled: settings.reminderEnabled,
                    onTap: () => _editReminderMinutes(context, settings),
                  ),
                  ReminderStatus(enabled: settings.reminderEnabled),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<bool> _save(BuildContext context, AppSettings settings) async {
    try {
      await _repository.save(settings);
      return true;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('设置保存失败，请检查本机存储后重试')));
      }
      return false;
    }
  }

  String _formatRange(DateTime start, DateTime end) {
    return '${_formatDate(start)} - ${_formatDate(end)}';
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year/$month/$day';
  }

  Future<void> _editSemesterRange(
    BuildContext context,
    AppSettings settings,
  ) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: settings.semesterStart.isBefore(DateTime(2020))
          ? settings.semesterStart
          : DateTime(2020),
      lastDate: settings.semesterEnd.isAfter(DateTime(2035, 12, 31))
          ? settings.semesterEnd
          : DateTime(2035, 12, 31),
      initialDateRange: settings.semesterEnd.isBefore(settings.semesterStart)
          ? null
          : DateTimeRange(
              start: settings.semesterStart,
              end: settings.semesterEnd,
            ),
    );

    if (range == null) {
      return;
    }

    if (context.mounted) {
      await _save(
        context,
        settings.copyWith(semesterStart: range.start, semesterEnd: range.end),
      );
    }
  }

  Future<void> _editWeekStart(
    BuildContext context,
    AppSettings settings,
  ) async {
    final result = await showModalBottomSheet<int>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('周一'),
                trailing: settings.weekStartDay == 1
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop(1),
              ),
              ListTile(
                title: const Text('周日'),
                trailing: settings.weekStartDay == 7
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop(7),
              ),
            ],
          ),
        );
      },
    );

    if (result == null) {
      return;
    }

    if (context.mounted) {
      await _save(context, settings.copyWith(weekStartDay: result));
    }
  }

  Future<void> _editPeriodCount(
    BuildContext context,
    AppSettings settings,
  ) async {
    final updated = await showModalBottomSheet<List<Period>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PeriodCountSheet(periods: settings.periods),
    );
    if (!context.mounted ||
        updated == null ||
        updated.length == settings.periodCount) {
      return;
    }
    final result = updated.length;
    final tooLong = Hive.box<Map>(
      'courses',
    ).values.map(Course.fromMap).where((c) => c.endPeriod > result);
    if (result < settings.periodCount && tooLong.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '「${tooLong.first.name}」仍在第 ${tooLong.first.endPeriod} 节上课，请先调整课程。',
          ),
        ),
      );
      return;
    }
    await _save(context, settings.copyWith(periods: updated));
  }

  Future<void> _editPeriods(BuildContext context, AppSettings settings) async {
    final result = await showModalBottomSheet<List<Period>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => PeriodEditorSheet(periods: settings.periods),
    );

    if (result == null) {
      return;
    }

    if (context.mounted) {
      await _save(context, settings.copyWith(periods: result));
    }
  }

  Future<void> _editReminderMinutes(
    BuildContext context,
    AppSettings settings,
  ) async {
    if (!settings.reminderEnabled) {
      return;
    }

    final options = [5, 10, 15, 20, 30];
    final result = await showModalBottomSheet<int>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: options
                .map(
                  (value) => ListTile(
                    title: Text('$value 分钟'),
                    trailing: settings.reminderMinutes == value
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () => Navigator.of(context).pop(value),
                  ),
                )
                .toList(),
          ),
        );
      },
    );

    if (result == null) {
      return;
    }

    if (context.mounted) {
      await _save(context, settings.copyWith(reminderMinutes: result));
    }
  }

  String _presetLabel(String preset) {
    switch (preset) {
      case 'forest':
        return '森林';
      case 'sunset':
        return '日落';
      case 'ocean':
      default:
        return '海洋';
    }
  }

  String _themeModeLabel(String mode) {
    switch (mode) {
      case 'light':
        return '浅色';
      case 'dark':
        return '深色';
      default:
        return '跟随系统';
    }
  }

  Future<void> _editThemePreset(
    BuildContext context,
    AppSettings settings,
  ) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('海洋'),
                trailing: settings.themePreset == 'ocean'
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop('ocean'),
              ),
              ListTile(
                title: const Text('森林'),
                trailing: settings.themePreset == 'forest'
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop('forest'),
              ),
              ListTile(
                title: const Text('日落'),
                trailing: settings.themePreset == 'sunset'
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop('sunset'),
              ),
            ],
          ),
        );
      },
    );

    if (result == null) {
      return;
    }

    if (context.mounted) {
      await _save(context, settings.copyWith(themePreset: result));
    }
  }

  Future<void> _editThemeMode(
    BuildContext context,
    AppSettings settings,
  ) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('跟随系统'),
                trailing: settings.themeMode == 'system'
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop('system'),
              ),
              ListTile(
                title: const Text('浅色'),
                trailing: settings.themeMode == 'light'
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop('light'),
              ),
              ListTile(
                title: const Text('深色'),
                trailing: settings.themeMode == 'dark'
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop('dark'),
              ),
            ],
          ),
        );
      },
    );

    if (result == null) {
      return;
    }

    if (context.mounted) {
      await _save(context, settings.copyWith(themeMode: result));
    }
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.label,
    required this.value,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final titleColor = textTheme.bodyMedium?.color;
    final valueColor = enabled
        ? textTheme.bodySmall?.color ?? Colors.black54
        : (textTheme.bodySmall?.color ?? Colors.black54).withValues(alpha: 0.4);
    final details = Text(value, style: TextStyle(color: valueColor));
    final stacked =
        value.length > 14 || MediaQuery.textScalerOf(context).scale(16) > 21;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: TextStyle(color: titleColor)),
      subtitle: stacked ? details : null,
      trailing: stacked ? null : details,
      onTap: enabled ? onTap : null,
    );
  }
}
