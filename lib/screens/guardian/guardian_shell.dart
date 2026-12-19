import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../../widgets/common.dart';
import '../shared/alerts_screen.dart';
import '../shared/settings_screen.dart';
import 'guardian_home.dart';
import 'medicines_screen.dart';

class GuardianShell extends StatefulWidget {
  const GuardianShell({super.key});

  @override
  State<GuardianShell> createState() => _GuardianShellState();
}

class _GuardianShellState extends State<GuardianShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final alerts = context.select<AppState, int>((s) => s.openAlertCount);
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _tab,
        children: [
          GuardianHome(onOpenTab: (i) => setState(() => _tab = i)),
          const MedicinesScreen(),
          const AlertsScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: GlassNavBar(
        index: _tab,
        onChanged: (i) => setState(() => _tab = i),
        items: [
          const GlassNavItem(Icons.space_dashboard_rounded, 'Home'),
          const GlassNavItem(Icons.medication_rounded, 'Medicines'),
          GlassNavItem(Icons.notifications_rounded, 'Alerts', badge: alerts),
          const GlassNavItem(Icons.person_rounded, 'Profile'),
        ],
      ),
    );
  }
}
