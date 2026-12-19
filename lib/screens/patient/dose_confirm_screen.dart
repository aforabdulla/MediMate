import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// 3.2 Dose confirmation: tick a dose as taken (with an optional note),
/// snooze it (3.3) or undo a mistaken tick. Opened from the schedule, the
/// home screen or a reminder notification.
class DoseConfirmScreen extends StatefulWidget {
  const DoseConfirmScreen({super.key, required this.slotKey});
  final String slotKey;

  @override
  State<DoseConfirmScreen> createState() => _DoseConfirmScreenState();
}

class _DoseConfirmScreenState extends State<DoseConfirmScreen> {
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String success, {bool close = true}) async {
    setState(() => _busy = true);
    final ok = await runGuarded(context, action, success: success);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && close) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final slot = app.slotByKey(widget.slotKey);

    if (slot == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.event_busy_rounded,
          title: 'This dose is no longer scheduled',
          message: 'Your guardian may have changed or removed this medicine.',
        ),
      );
    }

    final m = slot.medicine;
    final today = dateOnly(app.now);
    final isToday = slot.date == today;
    final future = slot.date.isAfter(today);
    final log = slot.log;

    return Scaffold(
      appBar: AppBar(title: const Text('Dose')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          AppCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                MedIcon(m, size: 84, highlight: true),
                const SizedBox(height: 16),
                Text(m.name, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(m.subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 16)),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.schedule_rounded, size: 20, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Text(
                      isToday ? formatTime(slot.time) : '${DateFormat('EEE, MMM d').format(slot.date)}, ${formatTime(slot.time)}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                StatusChip.patient(slot.status),
                if (m.instructions != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: AppColors.primary),
                        const SizedBox(width: 10),
                        Expanded(child: Text(m.instructions!, style: const TextStyle(fontSize: 15))),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (slot.isTaken) ...[
            AppCard(
              color: AppColors.takenSoft,
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: AppColors.taken, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          log?.takenAt == null
                              ? 'Taken'
                              : 'Taken at ${formatTime(TimeOfDay.fromDateTime(log!.takenAt!))}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                        if (log?.note?.isNotEmpty ?? false) Text(log!.note!, style: const TextStyle(fontStyle: FontStyle.italic)),
                        if (log?.unsynced ?? false)
                          const Text('Saved on this phone. It syncs when you are online.',
                              style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (isToday) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _run(() => app.undoTaken(slot), 'Tick removed', close: false),
                icon: const Icon(Icons.undo_rounded),
                label: const Text('Undo, I did not take it'),
              ),
            ],
          ] else if (future) ...[
            const AppCard(
              child: Text('This dose is on a future day. You can mark it on that day.',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            ),
          ] else ...[
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Note for your guardian (optional)',
                hintText: 'e.g. Felt dizzy, took it after lunch',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 64,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.taken),
                onPressed: _busy
                    ? null
                    : () => _run(() => app.markTaken(slot, note: _note.text), '${m.name} marked as taken'),
                icon: const Icon(Icons.check_rounded, size: 28),
                label: Text(slot.status == DoseStatus.missed ? 'I took it late' : 'I have taken it',
                    style: const TextStyle(fontSize: 18)),
              ),
            ),
            if (isToday && slot.status != DoseStatus.missed) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() => app.snooze(slot), 'We will remind you in ${AppConfig.snooze.inMinutes} minutes'),
                icon: const Icon(Icons.snooze_rounded),
                label: Text('Snooze ${AppConfig.snooze.inMinutes} min'),
              ),
            ],
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => app.notifications.speak('Take ${m.name}, ${m.dose}. ${m.instructions ?? ''}'),
              icon: const Icon(Icons.volume_up_rounded),
              label: const Text('Read aloud'),
            ),
          ],
        ],
      ),
    );
  }
}
