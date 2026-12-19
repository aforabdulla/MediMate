import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'models/models.dart';
import 'screens/guardian/guardian_shell.dart';
import 'screens/onboarding/group_screens.dart';
import 'screens/onboarding/welcome_screen.dart';
import 'screens/patient/dose_confirm_screen.dart';
import 'screens/patient/patient_shell.dart';
import 'screens/shared/alerts_screen.dart';
import 'screens/shared/emergency_screen.dart';
import 'services/local_store.dart';
import 'services/notification_service.dart';
import 'services/repository.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/common.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseAnonKey);
  final local = LocalStore();
  await local.init();
  await NotificationService.instance.init();

  final app = AppState(Repository(), local);
  unawaited(app.start());

  runApp(ChangeNotifierProvider.value(value: app, child: const MediMateApp()));
}

class MediMateApp extends StatelessWidget {
  const MediMateApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MediMate',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      home: const RootGate(),
    );
  }
}

/// Picks the screen for the current user and routes app-wide events:
/// notification taps, incoming SOS / emergency alerts and due doses.
class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  final _subs = <StreamSubscription<Object>>[];
  String? _pendingPayload;
  bool _askedPermissions = false;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    final notifications = NotificationService.instance;
    _pendingPayload = notifications.launchPayload;
    _subs
      ..add(notifications.taps.listen((p) {
        _pendingPayload = p;
        _openPendingPayload();
      }))
      ..add(app.incomingAlerts.listen(_onIncomingAlert))
      ..add(app.doseDue.listen(_onDoseDue));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  bool get _ready {
    final app = context.read<AppState>();
    return !app.loading && app.group != null;
  }

  /// Opens the screen a tapped notification points to, once data is loaded.
  void _openPendingPayload() {
    final payload = _pendingPayload;
    final nav = navigatorKey.currentState;
    if (payload == null || nav == null || !_ready) return;
    _pendingPayload = null;
    final app = context.read<AppState>();

    if (payload.startsWith('dose|')) {
      nav.push(MaterialPageRoute(builder: (_) => DoseConfirmScreen(slotKey: payload.substring(5))));
    } else if (payload.startsWith('alert|')) {
      final alert = app.alertById(payload.substring(6));
      if (alert != null && (alert.type == AlertType.sos || alert.type == AlertType.emergency)) {
        nav.push(MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => alert.senderId == app.userId ? EmergencyScreen.sosSent(alert) : EmergencyScreen.received(alert),
        ));
      } else {
        nav.push(MaterialPageRoute(builder: (_) => const AlertsScreen()));
      }
    }
  }

  void _onIncomingAlert(AppAlert a) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    final app = context.read<AppState>();
    final urgent = (app.isGuardian && a.type == AlertType.sos) || (!app.isGuardian && a.type == AlertType.emergency);
    if (urgent) {
      nav.push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => EmergencyScreen.received(a)));
    } else if (a.message.isNotEmpty) {
      messengerKey.currentState?.showSnackBar(SnackBar(
        content: Text('${a.type.label}: ${a.message}'),
        action: SnackBarAction(
          label: 'View',
          onPressed: () => nav.push(MaterialPageRoute(builder: (_) => const AlertsScreen())),
        ),
      ));
    }
  }

  void _onDoseDue(DoseSlot s) {
    messengerKey.currentState?.showSnackBar(SnackBar(
      duration: const Duration(seconds: 10),
      content: Text('Time to take ${s.medicine.name} ${s.medicine.dose}'),
      action: SnackBarAction(
        label: 'Open',
        onPressed: () => navigatorKey.currentState
            ?.push(MaterialPageRoute(builder: (_) => DoseConfirmScreen(slotKey: s.key))),
      ),
    ));
  }

  /// Runs after every build in which the user is fully set up.
  void _afterReady() {
    if (!_askedPermissions) {
      _askedPermissions = true;
      NotificationService.instance.requestPermissions();
    }
    _openPendingPayload();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    if (app.loading) return const _Splash();
    if (!app.isSignedIn) return const WelcomeScreen();

    final profile = app.profile;
    if (profile == null) {
      return _ErrorScreen(
        message: app.loadError ??
            (app.offline ? 'No internet connection. Connect once to load your account.' : 'Could not load your profile.'),
        onRetry: app.loadUser,
        onSignOut: app.signOut,
      );
    }

    if (app.group == null) {
      return profile.isGuardian ? const CreateGroupScreen() : const JoinGroupScreen();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _ready) _afterReady();
    });
    return profile.isGuardian ? const GuardianShell() : const PatientShell();
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MediMateLogo(size: 32),
            SizedBox(height: 24),
            CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({required this.message, required this.onRetry, required this.onSignOut});
  final String message;
  final Future<void> Function() onRetry;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const IllustrationBubble(Icons.cloud_off_rounded),
                const SizedBox(height: 20),
                Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 24),
                FilledButton(onPressed: onRetry, child: const Text('Try again')),
                const SizedBox(height: 8),
                TextButton(onPressed: onSignOut, child: const Text('Log out')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
