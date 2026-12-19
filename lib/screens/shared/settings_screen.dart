import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../onboarding/group_screens.dart';
import 'alerts_screen.dart';
import 'analytics_screen.dart';

/// Profile (1.2), care group management (1.3, 1.4) and app settings.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.profile;
    final group = app.group;
    final guardian = app.isGuardian;

    Future<void> leaveOrRemove() async {
      if (guardian) {
        if (!await confirm(
          context,
          'Remove ${app.partner?.displayName ?? 'patient'}?',
          'They will be disconnected from this care group. Medicines and history stay with the group.',
          ok: 'Remove',
          danger: true,
        )) {
          return;
        }
        if (context.mounted) await runGuarded(context, app.removePatient, success: 'Patient removed');
      } else {
        if (!await confirm(
          context,
          'Leave care group?',
          'Your guardian will no longer see your doses and you will stop getting reminders.',
          ok: 'Leave',
          danger: true,
        )) {
          return;
        }
        if (context.mounted) await runGuarded(context, app.leaveGroup);
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, GlassNavBar.contentPadding),
        children: [
          PersonCard(
            profile: me,
            role: guardian ? 'Guardian' : 'Patient',
            onTap: () => showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => ChangeNotifierProvider.value(value: app, child: const _EditProfileSheet()),
            ),
          ),
          if (group != null) ...[
            const SectionTitle('Care Group'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.groups_rounded, color: AppColors.primary),
                    title: Text(group.name),
                    subtitle: Text(group.hasPatient
                        ? '${guardian ? 'Patient' : 'Guardian'}: ${app.partner?.displayName ?? '...'}'
                        : 'No patient yet'),
                  ),
                  if (app.partner != null)
                    ListTile(
                      leading: const Icon(Icons.call_rounded, color: AppColors.primary),
                      title: Text('Call ${app.partner!.displayName}'),
                      subtitle: Text(app.partner!.phone ?? 'No phone number saved'),
                      onTap: () => callNumber(context, app.partner!.phone, who: app.partner!.displayName),
                    ),
                  if (!guardian)
                    ListTile(
                      leading: const Icon(Icons.notifications_rounded, color: AppColors.primary),
                      title: const Text('Alerts from my guardian'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AlertsScreen())),
                    ),
                  ListTile(
                    leading: const Icon(Icons.bar_chart_rounded, color: AppColors.primary),
                    title: const Text('Adherence report'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AnalyticsScreen())),
                  ),
                  if (group.hasPatient)
                    ListTile(
                      leading: const Icon(Icons.person_remove_rounded, color: AppColors.missed),
                      title: Text(guardian ? 'Remove patient' : 'Leave care group',
                          style: const TextStyle(color: AppColors.missed)),
                      onTap: leaveOrRemove,
                    ),
                ],
              ),
            ),
            if (guardian) ...[
              const SizedBox(height: 12),
              const JoinCodeCard(),
            ],
          ],
          const SectionTitle('Reminders'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.notifications_active_rounded, color: AppColors.primary),
                  title: const Text('Allow notifications'),
                  subtitle: const Text('Needed for dose reminders and alerts'),
                  onTap: () async {
                    await app.notifications.requestPermissions();
                    if (context.mounted) showMessage(context, 'Notification permission requested');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.record_voice_over_rounded, color: AppColors.primary),
                  title: const Text('Test voice reminder'),
                  onTap: () => app.notifications.speak('This is how MediMate will remind you to take your medicine.'),
                ),
                ListTile(
                  leading: const Icon(Icons.sync_rounded, color: AppColors.primary),
                  title: const Text('Sync now'),
                  subtitle: Text(app.pendingSync == 0 ? 'Everything is synced' : '${app.pendingSync} change(s) waiting'),
                  onTap: () => runGuarded(context, app.refresh, success: app.offline ? null : 'Up to date'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.missed),
            onPressed: () async {
              if (await confirm(context, 'Log out?', 'Reminders on this phone will stop until you log in again.',
                  ok: 'Log out')) {
                await app.signOut();
              }
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Log out'),
          ),
          const SizedBox(height: 16),
          const Center(child: Text('MediMate 1.0', style: TextStyle(color: AppColors.muted, fontSize: 12))),
        ],
      ),
    );
  }
}

/// 1.2 Edit name, phone and emergency contact.
class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet();

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _form = GlobalKey<FormState>();
  late final AppState app = context.read<AppState>();
  late final _name = TextEditingController(text: app.profile?.fullName);
  late final _phone = TextEditingController(text: app.profile?.phone);
  late final _contact = TextEditingController(text: app.profile?.emergencyContact);
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _contact]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runGuarded(
      context,
      () => app.updateProfile(fullName: _name.text.trim(), phone: _phone.text.trim(), emergencyContact: _contact.text.trim()),
      success: 'Profile saved',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Edit profile', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.badge_rounded)),
              validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone number', prefixIcon: Icon(Icons.phone_rounded)),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _contact,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Emergency contact number',
                helperText: 'Shown on the SOS screen as a second number to call',
                prefixIcon: Icon(Icons.contact_phone_rounded),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
