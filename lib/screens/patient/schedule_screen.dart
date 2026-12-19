import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'dose_confirm_screen.dart';

/// 3.1 Schedule: the patient's doses for any day of the week, with a
/// one-tap tick for today's doses (3.2).
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  DateTime _day = dateOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final today = dateOnly(app.now);
    final isToday = _day == today;
    final slots = app.slotsFor(_day);

    // Monday-based week strip around the selected day.
    final monday = DateTime(_day.year, _day.month, _day.day - (_day.weekday - 1));
    final week = [for (var i = 0; i < 7; i++) DateTime(monday.year, monday.month, monday.day + i)];

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Schedule'),
        actions: [
          if (!isToday) TextButton(onPressed: () => setState(() => _day = today), child: const Text('Today')),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: app.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, GlassNavBar.contentPadding),
          children: [
            SyncBanner(state: app),
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous week',
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => setState(() => _day = DateTime(_day.year, _day.month, _day.day - 7)),
                ),
                Expanded(
                  child: Text(DateFormat('MMMM yyyy').format(_day),
                      textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: 'Next week',
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => setState(() => _day = DateTime(_day.year, _day.month, _day.day + 7)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (final d in week)
                  Expanded(
                    child: _DayPill(
                      day: d,
                      selected: d == _day,
                      isToday: d == today,
                      onTap: () => setState(() => _day = d),
                    ),
                  ),
              ],
            ),
            SectionTitle(isToday ? 'Today' : DateFormat('EEEE, MMM d').format(_day)),
            if (slots.isEmpty)
              const AppCard(
                child: EmptyState(
                  icon: Icons.event_available_rounded,
                  title: 'No doses on this day',
                  message: 'Enjoy your day!',
                ),
              )
            else
              for (final s in slots) ...[
                _DoseTile(slot: s, canTick: isToday),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}

class _DayPill extends StatelessWidget {
  const _DayPill({required this.day, required this.selected, required this.isToday, required this.onTap});
  final DateTime day;
  final bool selected;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.ink;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Pressable(
        onTap: onTap,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              gradient: selected ? AppColors.brandGradient : null,
              color: selected ? null : AppColors.glassStrong,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: isToday && !selected ? AppColors.primary : Colors.white, width: 1.2),
              boxShadow: selected
                  ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 5))]
                  : null,
            ),
            child: Column(
              children: [
                Text(DateFormat('E').format(day).substring(0, 2),
                    style: TextStyle(fontSize: 12, color: selected ? Colors.white70 : AppColors.muted)),
                const SizedBox(height: 4),
                Text('${day.day}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DoseTile extends StatelessWidget {
  const _DoseTile({required this.slot, required this.canTick});
  final DoseSlot slot;
  final bool canTick;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final m = slot.medicine;
    return AppCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DoseConfirmScreen(slotKey: slot.key))),
      child: Row(
        children: [
          MedIcon(m, highlight: slot.status == DoseStatus.dueNow),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(formatTime(slot.time), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text(m.subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                if (m.instructions != null)
                  Text(m.instructions!, style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
                const SizedBox(height: 6),
                StatusChip.patient(slot.status),
              ],
            ),
          ),
          if (canTick)
            Semantics(
              label: slot.isTaken ? 'Taken. Tap to undo' : 'Mark as taken',
              child: IconButton(
                iconSize: 36,
                onPressed: () => slot.isTaken
                    ? runGuarded(context, () => app.undoTaken(slot))
                    : runGuarded(context, () => app.markTaken(slot), success: '${m.name} marked as taken'),
                icon: Icon(
                  slot.isTaken ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  color: slot.isTaken ? AppColors.taken : AppColors.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
