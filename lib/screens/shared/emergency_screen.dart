import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Full-screen red alert (2.4, 3.4).
///  * [EmergencyScreen.sosSent]: the patient just pressed SOS.
///  * [EmergencyScreen.received]: the guardian got an SOS, or the patient got
///    an emergency alert from the guardian.
class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen._(this.alert, this.sent);

  factory EmergencyScreen.sosSent(AppAlert alert) => EmergencyScreen._(alert, true);
  factory EmergencyScreen.received(AppAlert alert) => EmergencyScreen._(alert, false);

  final AppAlert alert;
  final bool sent;

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  bool _busy = false;

  Future<void> _acknowledge(AppState app, String success) async {
    setState(() => _busy = true);
    final ok = await runGuarded(context, () => app.acknowledge(widget.alert), success: success);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    // Use the live copy so the screen updates when the other side responds.
    final alert = app.alertById(widget.alert.id) ?? widget.alert;
    final partner = app.partner;
    final partnerRole = app.isGuardian ? 'patient' : 'guardian';
    final who = partner?.displayName ?? 'your $partnerRole';
    final time = DateFormat('h:mm a').format(alert.createdAt);

    final String title;
    final String body;
    if (widget.sent) {
      title = alert.isOpen ? 'Help is on the way' : '$who has seen your SOS';
      body = alert.isOpen
          ? 'Your SOS was sent to $who at $time. Stay calm. You can also call them now.'
          : 'They responded. Call them if you still need help.';
    } else if (alert.type == AlertType.sos) {
      title = 'SOS from $who';
      body = '${alert.message}\nSent at $time. Call now to check on them.';
    } else {
      title = 'Emergency alert';
      body = '${alert.message.isEmpty ? '$who needs you to check in now.' : alert.message}\nSent at $time.';
    }

    final contact = !app.isGuardian ? app.profile?.emergencyContact : null;

    return Scaffold(
      backgroundColor: AppColors.emergency,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
              const Spacer(),
              Center(
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
                  child: Icon(
                    widget.sent && !alert.isOpen ? Icons.verified_rounded : Icons.warning_rounded,
                    color: Colors.white,
                    size: 76,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Text(body,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 17, height: 1.4)),
              const Spacer(),
              SizedBox(
                height: 64,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.emergency),
                  onPressed: () => callNumber(context, partner?.phone, who: who),
                  icon: const Icon(Icons.call_rounded, size: 28),
                  label: Text('Call ${partner?.displayName ?? partnerRole}', style: const TextStyle(fontSize: 18)),
                ),
              ),
              if (contact != null && contact.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70, width: 1.4),
                  ),
                  onPressed: () => callNumber(context, contact, who: 'your emergency contact'),
                  icon: const Icon(Icons.contact_phone_rounded),
                  label: const Text('Call emergency contact'),
                ),
              ],
              const SizedBox(height: 12),
              if (!widget.sent && alert.isOpen)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70, width: 1.4),
                  ),
                  onPressed: _busy
                      ? null
                      : () => _acknowledge(
                            app,
                            alert.type == AlertType.sos ? 'Patient told you are responding' : 'Guardian told you are OK',
                          ),
                  child: Text(alert.type == AlertType.sos ? 'I am responding' : 'I am OK'),
                )
              else
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
