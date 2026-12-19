import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'auth_screen.dart';

/// Step 1: Sign up and login. Choose your role as Guardian or Patient.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void open(UserRole? role) => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => AuthScreen(signUpRole: role)),
        );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                children: [
                  const MediMateLogo(size: 30),
                  const SizedBox(height: 14),
                  const Text(
                    'Better medication habits.\nHealthier tomorrows.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 17, color: AppColors.muted, height: 1.4),
                  ),
                  const SizedBox(height: 28),
                  const IllustrationBubble(Icons.medication_rounded, size: 170),
                  const SizedBox(height: 32),
                  _RoleCard(
                    icon: Icons.supervisor_account_rounded,
                    title: 'Guardian',
                    subtitle: 'Manage medication for your loved ones',
                    onTap: () => open(UserRole.guardian),
                  ),
                  const SizedBox(height: 12),
                  _RoleCard(
                    icon: Icons.person_rounded,
                    title: 'Patient',
                    subtitle: 'Track your own medication schedule',
                    onTap: () => open(UserRole.patient),
                  ),
                  const SizedBox(height: 28),
                  const Text('Already have an account?', style: TextStyle(color: AppColors.muted)),
                  TextButton(
                    onPressed: () => open(null),
                    child: const Text('Log in', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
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

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Row(
        children: [
          IconTile(icon, size: 54),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(color: AppColors.muted)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}
