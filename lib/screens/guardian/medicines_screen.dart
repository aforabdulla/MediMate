import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'medicine_form_screen.dart';

/// 2.1 Medicine list with 2.7 stock tracker.
class MedicinesScreen extends StatelessWidget {
  const MedicinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final meds = [...app.medicines]..sort((a, b) {
        if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    void open([Medicine? m]) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => MedicineFormScreen(medicine: m)));

    return Scaffold(
      appBar: AppBar(title: const Text('Medicines')),
      floatingActionButton: app.group?.hasPatient ?? false
          ? Padding(
              padding: const EdgeInsets.only(bottom: 88),
              child: FloatingActionButton.extended(
              onPressed: open,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Medicine'),
            ),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: app.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, GlassNavBar.contentPadding),
          children: [
            SyncBanner(state: app),
            if (!(app.group?.hasPatient ?? false))
              const EmptyState(
                icon: Icons.person_add_alt_1_rounded,
                title: 'No patient yet',
                message: 'Share your join code from the Home tab. You can add medicines once your patient joins.',
              )
            else if (meds.isEmpty)
              EmptyState(
                icon: Icons.medication_rounded,
                title: 'No medicines yet',
                message: 'Add the first medicine with its dose and timings.',
                action: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(180, 46)),
                  onPressed: open,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Medicine'),
                ),
              )
            else
              for (final m in meds) ...[_MedicineTile(m, onTap: () => open(m)), const SizedBox(height: 10)],
          ],
        ),
      ),
    );
  }
}

class _MedicineTile extends StatelessWidget {
  const _MedicineTile(this.m, {required this.onTap});
  final Medicine m;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('MMM d');
    final period = m.endDate == null
        ? 'From ${fmt.format(m.startDate)} • Ongoing'
        : '${fmt.format(m.startDate)} – ${fmt.format(m.endDate!)}';
    return Opacity(
      opacity: m.isActive ? 1 : 0.55,
      child: AppCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MedIcon(m),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      Text(m.subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    ],
                  ),
                ),
                if (!m.isActive) const StatusChip('Paused', color: AppColors.muted, background: Color(0xFFF1F3F8)),
                const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in m.sortedTimes)
                  StatusChip(formatTime(t), color: AppColors.primary, background: AppColors.primarySoft),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.event_rounded, size: 16, color: AppColors.muted),
                const SizedBox(width: 6),
                Expanded(child: Text(period, style: const TextStyle(color: AppColors.muted, fontSize: 12))),
                if (m.stockCount != null) ...[
                  Icon(Icons.inventory_2_rounded, size: 16, color: m.isLowStock ? AppColors.pending : AppColors.muted),
                  const SizedBox(width: 4),
                  Text(
                    '${m.stockCount} left (${m.daysLeft}d)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: m.isLowStock ? FontWeight.w700 : FontWeight.w400,
                      color: m.isLowStock ? AppColors.pending : AppColors.muted,
                    ),
                  ),
                ],
              ],
            ),
            if (m.instructions != null) ...[
              const SizedBox(height: 6),
              Text(m.instructions!, style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
            ],
          ],
        ),
      ),
    );
  }
}
