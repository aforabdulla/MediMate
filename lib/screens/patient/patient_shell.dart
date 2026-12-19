import 'package:flutter/material.dart';

import '../../widgets/common.dart';
import '../shared/settings_screen.dart';
import 'history_screen.dart';
import 'patient_home.dart';
import 'schedule_screen.dart';

class PatientShell extends StatefulWidget {
  const PatientShell({super.key});

  @override
  State<PatientShell> createState() => _PatientShellState();
}

class _PatientShellState extends State<PatientShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _tab,
        children: [
          PatientHome(onOpenSchedule: () => setState(() => _tab = 1)),
          const ScheduleScreen(),
          const HistoryScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: GlassNavBar(
        index: _tab,
        onChanged: (i) => setState(() => _tab = i),
        items: const [
          GlassNavItem(Icons.home_rounded, 'Home'),
          GlassNavItem(Icons.calendar_month_rounded, 'Schedule'),
          GlassNavItem(Icons.insights_rounded, 'History'),
          GlassNavItem(Icons.person_rounded, 'Profile'),
        ],
      ),
    );
  }
}
