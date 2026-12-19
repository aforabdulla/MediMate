import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../logic/schedule_logic.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// 3.5 History & streaks: a streak counter, this week's adherence and a
/// month calendar showing which days were complete.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selected;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final streak = app.streak;
    final week = app.adherence(7);
    final selected = _selected ?? dateOnly(app.now);
    final daySlots = app.slotsFor(selected);

    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: RefreshIndicator(
        onRefresh: app.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, GlassNavBar.contentPadding),
          children: [
            SyncBanner(state: app),
            _StreakCard(streak: streak),
            const SizedBox(height: 12),
            AppCard(
              child: Row(
                children: [
                  ProgressRing(
                    value: week.rate,
                    center: '${(week.rate * 100).round()}%',
                    caption: 'last 7 days',
                    size: 96,
                    color: AppColors.taken,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('This week', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 8),
                        _CountRow(icon: Icons.check_circle_rounded, color: AppColors.taken, label: 'Taken', value: week.taken),
                        _CountRow(icon: Icons.cancel_rounded, color: AppColors.missed, label: 'Missed', value: week.missed),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionTitle('Calendar'),
            _MonthCalendar(
              month: _month,
              selected: selected,
              today: dateOnly(app.now),
              statsFor: (d) => ScheduleLogic.dayStats(d, app.medicines, app.logs, app.now),
              onMonth: (m) => setState(() => _month = m),
              onSelect: (d) => setState(() => _selected = d),
            ),
            SectionTitle(DateFormat('EEEE, MMM d').format(selected)),
            if (daySlots.isEmpty)
              const AppCard(child: Text('No doses on this day.', style: TextStyle(color: AppColors.muted)))
            else
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(
                  children: [
                    for (final s in daySlots)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: StatusIcon(s.status),
                        title: Text(s.medicine.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text([
                          '${formatTime(s.time)} • ${s.medicine.dose}',
                          if (s.log?.takenAt != null && s.isTaken)
                            'taken ${formatTime(TimeOfDay.fromDateTime(s.log!.takenAt!))}',
                        ].join(', ')),
                        trailing: StatusChip.patient(s.status),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.streak});
  final int streak;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primaryDark]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_fire_department_rounded, color: Color(0xFFFFC857), size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$streak day${streak == 1 ? '' : 's'} streak',
                    style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(ScheduleLogic.encouragement(streak), style: const TextStyle(color: Colors.white70)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({required this.icon, required this.color, required this.label, required this.value});
  final IconData icon;
  final Color color;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          Text('$value', style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.month,
    required this.selected,
    required this.today,
    required this.statsFor,
    required this.onMonth,
    required this.onSelect,
  });
  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final DayStats Function(DateTime) statsFor;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday - 1; // Monday first
    final cells = <DateTime?>[
      for (var i = 0; i < lead; i++) null,
      for (var d = 1; d <= daysInMonth; d++) DateTime(month.year, month.month, d),
    ];
    final canGoForward = DateTime(month.year, month.month + 1).isBefore(today.add(const Duration(days: 1)));

    return AppCard(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => onMonth(DateTime(month.year, month.month - 1)),
              ),
              Expanded(
                child: Text(DateFormat('MMMM yyyy').format(month),
                    textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'Next month',
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: canGoForward ? () => onMonth(DateTime(month.year, month.month + 1)) : null,
              ),
            ],
          ),
          Row(
            children: [
              for (final d in ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'])
                Expanded(
                  child: Text(d, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final d in cells)
                d == null ? const SizedBox.shrink() : _DayCell(day: d, today: today, selected: d == selected, statsFor: statsFor, onTap: onSelect),
            ],
          ),
          const SizedBox(height: 8),
          const Wrap(
            spacing: 14,
            children: [
              _Legend(color: AppColors.taken, label: 'All taken'),
              _Legend(color: AppColors.pending, label: 'Some missed'),
              _Legend(color: AppColors.missed, label: 'None taken'),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.today,
    required this.selected,
    required this.statsFor,
    required this.onTap,
  });
  final DateTime day;
  final DateTime today;
  final bool selected;
  final DayStats Function(DateTime) statsFor;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    Color? dot;
    if (!day.isAfter(today)) {
      final s = statsFor(day);
      if (s.total > 0) {
        if (s.complete) {
          dot = AppColors.taken;
        } else if (s.missed > 0 && s.taken == 0) {
          dot = AppColors.missed;
        } else if (s.missed > 0) {
          dot = AppColors.pending;
        }
      }
    }
    final isToday = day == today;
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: () => onTap(day),
      child: Container(
        margin: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? AppColors.primary : null,
          border: isToday && !selected ? Border.all(color: AppColors.primary) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('${day.day}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : (day.isAfter(today) ? AppColors.muted : AppColors.ink),
                )),
            const SizedBox(height: 2),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dot == null ? Colors.transparent : (selected ? Colors.white : dot),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      ],
    );
  }
}
