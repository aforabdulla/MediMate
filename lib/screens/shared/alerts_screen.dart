import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'emergency_screen.dart';

/// 4.2 Alerts inbox: missed doses, reminders, SOS, emergencies and low stock.
class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final alerts = app.alerts;

    return Scaffold(
      appBar: AppBar(title: const Text('Alerts')),
      body: RefreshIndicator(
        onRefresh: app.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, GlassNavBar.contentPadding),
          children: [
            SyncBanner(state: app),
            if (alerts.isEmpty)
              const EmptyState(
                icon: Icons.notifications_none_rounded,
                title: 'No alerts',
                message: 'Missed doses, reminders and SOS alerts will show up here.',
              )
            else
              for (final a in alerts) ...[_AlertTile(a), const SizedBox(height: 10)],
          ],
        ),
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile(this.alert);
  final AppAlert alert;

  (Color, Color) get _colors => switch (alert.type) {
        AlertType.sos || AlertType.emergency => (AppColors.emergency, AppColors.missedSoft),
        AlertType.missed => (AppColors.missed, AppColors.missedSoft),
        AlertType.lowStock => (AppColors.pending, AppColors.pendingSoft),
        AlertType.reminder => (AppColors.primary, AppColors.primarySoft),
      };

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final mine = alert.senderId == app.userId;
    final (fg, bg) = _colors;
    final urgent = alert.type == AlertType.sos || alert.type == AlertType.emergency;
    final when = _when(alert.createdAt);
    final String from;
    if (alert.senderId == null) {
      from = 'MediMate';
    } else if (mine) {
      from = 'You';
    } else {
      from = app.partner?.displayName ?? (app.isGuardian ? 'Patient' : 'Guardian');
    }

    return AppCard(
      color: alert.isOpen && !mine ? bg : null,
      onTap: urgent
          ? () => Navigator.push(
                context,
                MaterialPageRoute(
                  fullscreenDialog: true,
                  builder: (_) => mine ? EmergencyScreen.sosSent(alert) : EmergencyScreen.received(alert),
                ),
              )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(alert.type.icon, color: fg, background: Colors.white, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(alert.type.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    ),
                    Text(when, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                ),
                const SizedBox(height: 2),
                if (alert.message.isNotEmpty) Text(alert.message),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'From $from${alert.isOpen ? '' : ' • seen ${DateFormat('h:mm a').format(alert.acknowledgedAt!)}'}',
                        style: const TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ),
                    if (alert.isOpen && !mine)
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () => runGuarded(context, () => app.acknowledge(alert)),
                        child: const Text('Mark as seen'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _when(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24 && dateOnly(t) == dateOnly(DateTime.now())) return DateFormat('h:mm a').format(t);
    if (diff.inDays < 7) return DateFormat('EEE h:mm a').format(t);
    return DateFormat('MMM d').format(t);
  }
}
