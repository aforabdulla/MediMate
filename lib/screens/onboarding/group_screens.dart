import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// 1.3 Guardian creates a care group and gets a unique 6-character join code.
class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final _name = TextEditingController(text: 'My Care Group');
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(
          actions: [TextButton(onPressed: app.signOut, child: const Text('Log out'))],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Create Care Group',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  const Text(
                    'Create a group to connect with your loved one and track their medication in real time.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, height: 1.4),
                  ),
                  const SizedBox(height: 28),
                  const Center(child: IllustrationBubble(Icons.group_add_rounded, size: 140)),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Group name', prefixIcon: Icon(Icons.groups_rounded)),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            await runGuarded(context, () => app.createGroup(_name.text));
                            if (mounted) setState(() => _busy = false);
                          },
                    child: const Text('Create Group'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card that shows the join code with copy and regenerate (1.3, 1.4).
class JoinCodeCard extends StatelessWidget {
  const JoinCodeCard({super.key, this.showRegenerate = true});
  final bool showRegenerate;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final code = app.group?.joinCode ?? '------';
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Text('Your Join Code', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              Clipboard.setData(ClipboardData(text: code));
              showMessage(context, 'Code copied');
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
              child: Text(
                code,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 6,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Share this code with your patient to let them join your care group. Tap to copy.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          if (showRegenerate) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Generate new code'),
              onPressed: () async {
                if (await confirm(context, 'New join code?',
                    'The old code will stop working. A patient already in the group stays connected.')) {
                  if (context.mounted) await runGuarded(context, app.regenerateCode, success: 'New code created');
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Shown to the guardian until a patient joins.
class WaitingForPatientCard extends StatelessWidget {
  const WaitingForPatientCard({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          color: AppColors.primarySoft,
          child: Row(
            children: [
              SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
              SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Waiting for your patient to join. This screen updates automatically.',
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 12),
        JoinCodeCard(),
      ],
    );
  }
}

/// 1.4 Patient enters the code to join the guardian's group.
class JoinGroupScreen extends StatefulWidget {
  const JoinGroupScreen({super.key});

  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length != 6) {
      showMessage(context, 'The join code has 6 characters.', error: true);
      return;
    }
    setState(() => _busy = true);
    await runGuarded(context, () => context.read<AppState>().joinGroup(code));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(
          actions: [TextButton(onPressed: app.signOut, child: const Text('Log out'))],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Join Group',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  const Text(
                    'Enter the 6-character code shared by your guardian to connect to their care group.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, height: 1.4),
                  ),
                  const SizedBox(height: 28),
                  const Center(child: IllustrationBubble(Icons.person_add_alt_1_rounded, size: 140)),
                  const SizedBox(height: 28),
                  const Text('Enter Join Code', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _code,
                    textAlign: TextAlign.center,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 6,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 6),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
                      TextInputFormatter.withFunction((o, n) => n.copyWith(text: n.text.toUpperCase())),
                    ],
                    decoration: const InputDecoration(hintText: '7F3K9D', counterText: ''),
                    onSubmitted: (_) => _join(),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: _busy ? null : _join, child: const Text('Join Group')),
                  const SizedBox(height: 16),
                  const Text('Need help? Contact your guardian.',
                      textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 13)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
