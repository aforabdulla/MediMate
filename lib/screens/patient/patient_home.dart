import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../guardian/guardian_home.dart' show greeting;
import '../shared/emergency_screen.dart';
import 'dose_confirm_screen.dart';

/// Patient home: next dose (3.2), SOS button (3.4), today's progress.
class PatientHome extends StatelessWidget {
  const PatientHome({super.key, required this.onOpenSchedule});
  final VoidCallback onOpenSchedule;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final slots = app.todaySlots;
    final taken = slots.where((s) => s.isTaken).length;
    final next = app.nextDose;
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
                title: firstName.isEmpty ? 'Welcome' : firstName,
                trailing: Avatar(app.profile, size: 46),
              ),
              SyncBanner(state: app),
              if (next != null) _NextDoseCard(slot: next) else _AllDoneCard(any: slots.isNotEmpty),
              const SizedBox(height: 14),
              const _SosCard(),
              SectionTitle(
                "Today's progress",
                action: slots.isEmpty
                    ? null
                    : TextButton(onPressed: onOpenSchedule, child: const Text('See schedule')),
              ),
              if (slots.isEmpty)
                const AppCard(
                  child: EmptyState(
                    icon: Icons.medication_rounded,
                    title: 'No medicines today',
                    message: 'Your guardian will add your medicines.',
                  ),
                )
              else
                AppCard(
                  onTap: onOpenSchedule,
                  child: Row(
                    children: [
                      ProgressRing(
                        value: taken / slots.length,
                        center: '$taken/${slots.length}',
                        caption: 'doses taken',
                        size: 100,
                        color: AppColors.taken,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          children: [
                            for (final s in slots.take(5))
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: [
                                    StatusIcon(s.status, size: 18),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(formatTime(s.time),
                                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                    ),
                                    Text(s.status.label,
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: s.status.color)),
                                  ],
                                ),
                              ),
                            if (slots.length > 5)
                              Text('+${slots.length - 5} more', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SectionTitle('Your guardian'),
              PersonCard(
                profile: app.partner,
                role: 'Guardian',
                trailing: CallButton(
                  tooltip: 'Call guardian',
                  onPressed: () => callNumber(context, app.partner?.phone, who: 'your guardian'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllDoneCard extends StatelessWidget {
  const _AllDoneCard({required this.any});
  final bool any;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: AppColors.takenSoft,
      child: Row(
        children: [
          const IconTile(Icons.task_alt_rounded, color: AppColors.taken, background: Colors.white, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(any ? 'All done for today!' : 'Nothing due today',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const Text('Your health matters. Great job staying on track.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Big gradient card for the next dose with a one-tap "Take" button.
class _NextDoseCard extends StatelessWidget {
  const _NextDoseCard({required this.slot});
  final DoseSlot slot;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final due = slot.status == DoseStatus.dueNow;
    void open() => Navigator.push(context, MaterialPageRoute(builder: (_) => DoseConfirmScreen(slotKey: slot.key)));

    return AppCard(
      gradient: AppColors.brandGradient,
      padding: const EdgeInsets.all(20),
      onTap: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(due ? Icons.alarm_rounded : Icons.schedule_rounded, color: Colors.white, size: 15),
                    const SizedBox(width: 5),
                    Text(due ? 'TAKE NOW' : 'NEXT DOSE',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                  ],
                ),
              ),
              const Spacer(),
              Text(formatTime(slot.time),
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(18)),
                child: Icon(MedIcon.iconFor(slot.medicine.form), color: Colors.white, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(slot.medicine.name,
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    Text(slot.medicine.subtitle, style: const TextStyle(color: Colors.white70, fontSize: 14)),
                  ],
                ),
              ),
            ],
          ),
          if (slot.medicine.instructions != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.info_rounded, color: Colors.white70, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(slot.medicine.instructions!, style: const TextStyle(color: Colors.white, fontSize: 13)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primary,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    runGuarded(context, () => app.markTaken(slot), success: '${slot.medicine.name} marked as taken');
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Take'),
                ),
              ),
              const SizedBox(width: 10),
              Material(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: open,
                  child: const SizedBox(
                    width: 50,
                    height: 50,
                    child: Icon(Icons.more_horiz_rounded, color: Colors.white),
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

/// 3.4 SOS: one tap alerts the guardian and opens the emergency screen.
class _SosCard extends StatefulWidget {
  const _SosCard();

  @override
  State<_SosCard> createState() => _SosCardState();
}

class _SosCardState extends State<_SosCard> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _sos() async {
    HapticFeedback.heavyImpact();
    final app = context.read<AppState>();
    final nav = Navigator.of(context);
    try {
      final alert = await app.sendAlert(AlertType.sos, '${app.profile?.displayName ?? 'Your patient'} needs help!');
      nav.push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => EmergencyScreen.sosSent(alert)));
    } catch (e) {
      if (!mounted) return;
      // Offline: still offer the phone call.
      showMessage(context, 'Could not send the alert (${AppState.friendlyError(e)}). Calling your guardian instead.',
          error: true);
      callNumber(context, app.partner?.phone, who: 'your guardian');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'SOS. Alert your guardian',
            child: GestureDetector(
              onTap: _sos,
              child: SizedBox(
                width: 84,
                height: 84,
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) => Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 60 + 24 * _pulse.value,
                        height: 60 + 24 * _pulse.value,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.emergency.withValues(alpha: 0.25 * (1 - _pulse.value)),
                        ),
                      ),
                      child!,
                    ],
                  ),
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.sosGradient,
                      boxShadow: [
                        BoxShadow(color: AppColors.emergency.withValues(alpha: 0.4), blurRadius: 16, offset: const Offset(0, 6)),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: const Text('SOS',
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Need help?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                SizedBox(height: 2),
                Text('Tap SOS to alert your guardian instantly.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
