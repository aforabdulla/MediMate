import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../onboarding/group_screens.dart';
import '../shared/analytics_screen.dart';
import 'dose_logs_screen.dart';
import 'medicine_form_screen.dart';

String greeting() {
  final h = DateTime.now().hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

/// 2.2 Live Dashboard: today's doses update in real time as the patient ticks.
class GuardianHome extends StatelessWidget {
  const GuardianHome({super.key, required this.onOpenTab});
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final group = app.group!;
    final slots = app.todaySlots;
    final taken = slots.where((s) => s.isTaken).length;
    final next = app.nextDose;
    final lowStock = app.medicines.where((m) => m.isActive && m.stockAlert && m.isLowStock).toList();
    final firstName = (app.profile?.displayName ?? '').split(' ').first;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: app.refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, GlassNavBar.contentPadding),
            children: [
              PageHeader(
                subtitle: '${greeting()},',
                title: firstName.isEmpty ? 'Guardian' : firstName,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _RoundIconButton(
                      icon: Icons.notifications_rounded,
                      badge: app.openAlertCount,
                      onTap: () => onOpenTab(2),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(onTap: () => onOpenTab(3), child: Avatar(app.profile, size: 46)),
                  ],
                ),
              ),
              SyncBanner(state: app),
              if (!group.hasPatient)
                const WaitingForPatientCard()
              else ...[
                _HeroCard(patient: app.partner, taken: taken, total: slots.length, next: next),
                const SectionTitle('Quick actions'),
                const _QuickActions(),
                if (lowStock.isNotEmpty) ...[
                  const SectionTitle('Low stock'),
                  for (final m in lowStock) ...[_LowStockTile(m), const SizedBox(height: 10)],
                ],
                SectionTitle(
                  "Today's doses",
                  action: slots.isEmpty
                      ? null
                      : Text('$taken of ${slots.length} taken',
                          style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
                ),
                _TodayList(slots: slots),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap, this.badge = 0});
  final IconData icon;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final i = Icon(icon, color: AppColors.ink);
    return Pressable(
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppColors.glassStrong,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Center(child: badge > 0 ? Badge(label: Text('$badge'), child: i) : i),
          ),
        ),
      ),
    );
  }
}

/// Gradient card: patient, today's progress ring and the next dose.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.patient, required this.taken, required this.total, required this.next});
  final Profile? patient;
  final int taken;
  final int total;
  final DoseSlot? next;

  @override
  Widget build(BuildContext context) {
    final n = next;
    return AppCard(
      gradient: AppColors.brandGradient,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              Avatar(patient, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('PATIENT',
                        style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                    Text(patient?.displayName ?? 'Patient',
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              Material(
                color: Colors.white.withValues(alpha: 0.2),
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Call patient',
                  icon: const Icon(Icons.call_rounded, color: Colors.white),
                  onPressed: () => callNumber(context, patient?.phone, who: 'the patient'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              ProgressRing(
                value: total == 0 ? 0 : taken / total,
                center: '$taken/$total',
                caption: 'taken today',
                size: 104,
                onDark: true,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                  ),
                  child: n == null
                      ? const Row(
                          children: [
                            Icon(Icons.task_alt_rounded, color: Colors.white),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text('All done for today',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(n.status == DoseStatus.dueNow ? Icons.alarm_rounded : Icons.schedule_rounded,
                                    color: Colors.white70, size: 16),
                                const SizedBox(width: 4),
                                Text(n.status == DoseStatus.dueNow ? 'Due now' : 'Next dose',
                                    style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(formatTime(n.time),
                                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                            Text('${n.medicine.name} ${n.medicine.dose}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 13)),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodayList extends StatelessWidget {
  const _TodayList({required this.slots});
  final List<DoseSlot> slots;

  @override
  Widget build(BuildContext context) {
    if (slots.isEmpty) {
      return AppCard(
        child: EmptyState(
          icon: Icons.medication_rounded,
          title: 'No doses scheduled today',
          message: 'Add a medicine to start tracking.',
          action: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(190, 50)),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add medicine'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MedicineFormScreen())),
          ),
        ),
      );
    }
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < slots.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  MedIcon(slots[i].medicine, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(slots[i].medicine.name,
                            overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('${formatTime(slots[i].time)} • ${slots[i].medicine.dose}',
                            style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  StatusChip.guardian(slots[i].status),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final patient = app.partner?.displayName ?? 'the patient';

    Future<void> sendReminder() async {
      final next = app.nextDose;
      final msg = next == null
          ? 'Please remember to take your medicine.'
          : 'Please take ${next.medicine.name} ${next.medicine.dose} (${formatTime(next.time)}).';
      await runGuarded(context, () => app.sendAlert(AlertType.reminder, msg), success: 'Reminder sent to $patient');
    }

    Future<void> sendEmergency() async {
      if (!await confirm(context, 'Send emergency alert?',
          'A full-screen alert will appear on $patient\'s phone asking them to respond.',
          ok: 'Send alert', danger: true)) {
        return;
      }
      if (!context.mounted) return;
      await runGuarded(
        context,
        () => app.sendAlert(AlertType.emergency, 'Your guardian needs you to check in now.'),
        success: 'Emergency alert sent',
      );
    }

    final actions = [
      (Icons.notifications_active_rounded, 'Send reminder', 'Nudge now', AppColors.primary, sendReminder),
      (Icons.emergency_rounded, 'Emergency', 'Alert patient', AppColors.emergency, sendEmergency),
      (Icons.receipt_long_rounded, 'Dose logs', 'Full history', AppColors.violet,
          () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DoseLogsScreen()))),
      (Icons.insights_rounded, 'Analytics', 'Adherence', AppColors.teal,
          () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AnalyticsScreen()))),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.55,
      children: [
        for (final (icon, label, sub, color, onTap) in actions)
          AppCard(
            onTap: onTap,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(icon, color: color, size: 40),
                const Spacer(),
                Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
          ),
      ],
    );
  }
}

class _LowStockTile extends StatelessWidget {
  const _LowStockTile(this.m);
  final Medicine m;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: AppColors.pendingSoft,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MedicineFormScreen(medicine: m))),
      child: Row(
        children: [
          const IconTile(Icons.inventory_2_rounded, color: AppColors.pending, background: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${m.name} is running low', style: const TextStyle(fontWeight: FontWeight.w800)),
                Text('${m.stockCount} left, about ${m.daysLeft} days. Tap to restock.',
                    style: const TextStyle(fontSize: 13, color: AppColors.muted)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}
