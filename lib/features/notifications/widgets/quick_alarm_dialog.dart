import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../services/task_reminder_service.dart';
import '../../../services/web_alarm.dart';

class QuickAlarmDialog {
  static Future<bool> show(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime targetTime = DateTime.now().add(const Duration(minutes: 15));
    int selectedPresetMinutes = 15;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          final hh = targetTime.hour.toString().padLeft(2, '0');
          final mm = targetTime.minute.toString().padLeft(2, '0');
          return AlertDialog(
            backgroundColor: cs.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: cs.outline),
            ),
            title: Row(
              children: [
                Icon(Icons.alarm_add_rounded, color: cs.primary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Set Real-Time Alarm',
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Alarm Title',
                      hintText: 'e.g., DSA Practice / Mock Interview',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                      hintText: 'Topics or instructions',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Quick Timer Presets',
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('10s Test'),
                        selected: selectedPresetMinutes == 0,
                        onSelected: (_) {
                          setDialogState(() {
                            selectedPresetMinutes = 0;
                            targetTime =
                                DateTime.now().add(const Duration(seconds: 10));
                          });
                        },
                      ),
                      for (final mins in const [1, 5, 15, 30, 60])
                        ChoiceChip(
                          label: Text(mins == 60 ? '1 hr' : '$mins min'),
                          selected: selectedPresetMinutes == mins,
                          onSelected: (_) {
                            setDialogState(() {
                              selectedPresetMinutes = mins;
                              targetTime =
                                  DateTime.now().add(Duration(minutes: mins));
                            });
                          },
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.schedule_rounded, size: 16),
                        label: const Text('Pick Time'),
                        onPressed: () async {
                          final pickedDate = await showDatePicker(
                            context: ctx,
                            initialDate: targetTime,
                            firstDate: DateTime.now(),
                            lastDate:
                                DateTime.now().add(const Duration(days: 365)),
                          );
                          if (pickedDate == null || !ctx.mounted) return;
                          final pickedTime = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay.fromDateTime(targetTime),
                          );
                          if (pickedTime == null) return;
                          setDialogState(() {
                            selectedPresetMinutes = -1;
                            targetTime = DateTime(
                              pickedDate.year,
                              pickedDate.month,
                              pickedDate.day,
                              pickedTime.hour,
                              pickedTime.minute,
                            );
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.notifications_active_rounded,
                            size: 16, color: cs.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Alarm scheduled for $hh:$mm (${targetTime.day}/${targetTime.month})',
                            style: TextStyle(
                              color: cs.onSurface,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                ),
                icon: const Icon(Icons.alarm_on_rounded, size: 18),
                label: const Text('Set Alarm'),
                onPressed: () async {
                  if (targetTime.isBefore(DateTime.now())) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(
                          content: Text('Please pick a future time.')),
                    );
                    return;
                  }
                  if (kIsWeb) {
                    requestWebNotificationPermission();
                  } else {
                    await NotificationService.instance.requestPermissions();
                  }
                  final title = titleCtrl.text.trim().isNotEmpty
                      ? titleCtrl.text.trim()
                      : 'SkillTrack Study Alarm';
                  await TaskReminderService().scheduleQuickAlarm(
                    title: title,
                    alarmTime: targetTime,
                    notes: notesCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                },
              ),
            ],
          );
        },
      ),
    );

    if (created == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            kIsWeb
                ? 'Alarm active while browser tab is open.'
                : 'Real-time Android alarm scheduled!',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      return true;
    }
    return false;
  }
}
