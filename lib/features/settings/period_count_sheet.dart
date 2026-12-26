import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/period.dart';
import '../../data/models/period_schedule.dart';

class PeriodCountSheet extends StatefulWidget {
  const PeriodCountSheet({super.key, required this.periods});
  final List<Period> periods;
  @override
  State<PeriodCountSheet> createState() => _PeriodCountSheetState();
}

class _PeriodCountSheetState extends State<PeriodCountSheet> {
  final count = TextEditingController();
  final duration = TextEditingController(text: '45');
  final interval = TextEditingController(text: '10');
  String? error;

  @override
  void dispose() {
    count.dispose();
    duration.dispose();
    interval.dispose();
    super.dispose();
  }

  void submit(int n, {bool custom = false}) {
    try {
      final updated = resizePeriods(
        widget.periods,
        n,
        lessonMinutes: custom ? int.tryParse(duration.text) ?? -1 : 45,
        breakMinutes: custom ? int.tryParse(interval.text) ?? -1 : 10,
      );
      Navigator.pop(context, updated);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Widget input(TextEditingController controller, String label) => TextField(
    controller: controller,
    decoration: InputDecoration(labelText: label),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    onChanged: (_) => setState(() => error = null),
  );

  @override
  Widget build(BuildContext context) {
    final current = widget.periods.length;
    final requested = int.tryParse(count.text) ?? 0;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('每日节次', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final n in [6, 8, 10, 12])
                    ActionChip(
                      avatar: n == current
                          ? const Icon(Icons.check, size: 18)
                          : null,
                      label: Text('$n 节'),
                      onPressed: () => submit(n),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              input(count, '自定义节数'),
              if (requested > current) ...[
                const SizedBox(height: 8),
                input(duration, '新增课时（分钟）'),
                input(interval, '新增课间（分钟）'),
              ],
              const SizedBox(height: 12),
              Text(
                '当前 $current 节。增加时沿用已有时间，默认每节 45 分钟、课间 10 分钟。减少时移除末尾未使用的节次，已排课的节次不能移除。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => submit(requested, custom: true),
                child: const Text('应用'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
