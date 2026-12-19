import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// 2.5 Logs: full history of every dose with date filter and patient notes.
class DoseLogsScreen extends StatefulWidget {
  const DoseLogsScreen({super.key});

  @override
  State<DoseLogsScreen> createState() => _DoseLogsScreenState();
}

class _DoseLogsScreenState extends State<DoseLogsScreen> {
  late DateTimeRange _range = DateTimeRange(
    start: dateOnly(DateTime.now()).subtract(const Duration(days: 6)),
    end: dateOnly(DateTime.now()),
  );
  String? _medicineId;

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 100)),
      lastDate: DateTime.now(),
      initialDateRange: _range,
    );
    if (picked != null) setState(() => _range = picked);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final fmt = DateFormat('MMM d, yyyy');
    final dayFmt = DateFormat('EEEE, MMM d');

    // Newest day first, doses in time order within a day.
    final days = <DateTime>[];
    for (var d = _range.end; !d.isBefore(_range.start); d = DateTime(d.year, d.month, d.day - 1)) {
      days.add(d);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Dose Logs')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          InkWell(
            onTap: _pickRange,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.calendar_today_rounded, size: 18)),
              child: Row(
                children: [
                  Expanded(child: Text('${fmt.format(_range.start)} – ${fmt.format(_range.end)}')),
                  const Icon(Icons.expand_more_rounded),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                ChoiceChip(
                  label: const Text('All medicines'),
                  selected: _medicineId == null,
                  onSelected: (_) => setState(() => _medicineId = null),
                ),
                for (final m in app.medicines) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(m.name),
                    selected: _medicineId == m.id,
                    onSelected: (_) => setState(() => _medicineId = m.id),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          PersonCard(profile: app.partner, role: 'Patient'),
          for (final d in days) ...[
            Builder(builder: (context) {
              final slots = app.slotsFor(d).where((s) => _medicineId == null || s.medicine.id == _medicineId).toList();
              if (slots.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionTitle(dayFmt.format(d)),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      children: [
                        for (var i = 0; i < slots.length; i++)
                          _TimelineRow(slot: slots[i], last: i == slots.length - 1),
                      ],
                    ),
                  ),
                ],
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.slot, required this.last});
  final DoseSlot slot;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final log = slot.log;
    final note = log?.note;
    final takenAt = log?.takenAt;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              const SizedBox(height: 10),
              StatusIcon(slot.status, guardian: true),
              if (!last) Expanded(child: Container(width: 2, color: AppColors.border)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(formatTime(slot.time),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                      StatusChip.guardian(slot.status),
                    ],
                  ),
                  Text('${slot.medicine.name} ${slot.medicine.dose}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                  if (takenAt != null && slot.isTaken)
                    Text('Taken at ${formatTime(TimeOfDay.fromDateTime(takenAt))}${log!.unsynced ? ' (not synced yet)' : ''}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(
                    note == null || note.isEmpty ? (slot.isTaken ? 'No notes' : '—') : note,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.ink.withValues(alpha: 0.75),
                      fontStyle: note == null ? FontStyle.normal : FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
