import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../config.dart';
import '../models/models.dart';

/// Local notifications and voice reminders (3.3, 4.3).
///
/// Escalation chain for every dose: a reminder at dose time, a second
/// reminder 10 minutes later, then (at 30 minutes) the server marks the dose
/// Missed and the guardian is alerted.
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  final _tts = FlutterTts();
  final _taps = StreamController<String>.broadcast();
  bool _ready = false;
  String localTimezone = 'UTC';

  /// Payloads of tapped notifications (`dose|<slotKey>` or `alert|<id>`).
  Stream<String> get taps => _taps.stream;

  /// Payload of the notification that launched the app, if any.
  String? launchPayload;

  static const _reminders = AndroidNotificationDetails(
    'dose_reminders',
    'Medicine reminders',
    channelDescription: 'Reminders when a dose is due',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
    color: Color(0xFF2F6BFF),
  );

  static const _alerts = AndroidNotificationDetails(
    'care_alerts',
    'Care group alerts',
    channelDescription: 'Missed doses, reminders and low stock from your care group',
    importance: Importance.high,
    priority: Priority.high,
    color: Color(0xFF2F6BFF),
  );

  static const _emergency = AndroidNotificationDetails(
    'emergency_alerts',
    'Emergency alerts',
    channelDescription: 'SOS and emergency alerts',
    importance: Importance.max,
    priority: Priority.max,
    category: AndroidNotificationCategory.alarm,
    fullScreenIntent: true,
    color: Color(0xFFE0332B),
  );

  static const _darwin = DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBanner: true);
  static const _darwinUrgent = DarwinNotificationDetails(
    presentAlert: true,
    presentSound: true,
    presentBanner: true,
    interruptionLevel: InterruptionLevel.timeSensitive,
  );

  Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      localTimezone = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(localTimezone));
    } catch (e) {
      debugPrint('Timezone lookup failed: $e');
    }

    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (r) {
          if (r.payload != null) _taps.add(r.payload!);
        },
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        launchPayload = launch!.notificationResponse?.payload;
      }
      _ready = true;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }

    try {
      await _tts.setSpeechRate(0.45);
      await _tts.setVolume(1.0);
    } catch (_) {}
  }

  Future<void> requestPermissions() async {
    if (!_ready) return;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    await ios?.requestPermissions(alert: true, badge: true, sound: true);
  }

  // ------------------------------------------------------------ instant

  Future<void> showAlert(AppAlert alert, {required String title, required String body}) async {
    if (!_ready) return;
    final urgent = alert.type == AlertType.sos || alert.type == AlertType.emergency;
    await _plugin.show(
      id: stableId('alert|${alert.id}'),
      title: title,
      body: body,
      payload: 'alert|${alert.id}',
      notificationDetails: NotificationDetails(
        android: urgent ? _emergency : _alerts,
        iOS: urgent ? _darwinUrgent : _darwin,
      ),
    );
  }

  // ------------------------------------------------------------ scheduled (patient)

  /// Replaces all scheduled dose reminders with reminders for [slots]
  /// (doses not yet taken, in the near future).
  Future<void> scheduleDoseReminders(List<DoseSlot> slots) async {
    if (!_ready) return;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final p in pending) {
        if (p.payload?.startsWith('dose|') ?? false) await _plugin.cancel(id: p.id);
      }

      final now = DateTime.now();
      final mode = await _scheduleMode();
      var count = 0;
      for (final s in slots) {
        if (s.isTaken) continue;
        for (final (n, fireAt) in [
          (1, s.scheduledAt),
          (2, s.scheduledAt.add(AppConfig.secondReminderAfter)),
        ]) {
          if (!fireAt.isAfter(now)) continue;
          if (count >= 60) return; // iOS keeps at most 64 pending notifications
          count++;
          await _plugin.zonedSchedule(
            id: stableId('${s.key}#$n'),
            scheduledDate: tz.TZDateTime.from(fireAt, tz.local),
            title: n == 1 ? 'Time for ${s.medicine.name}' : 'Reminder: ${s.medicine.name} not taken yet',
            body: n == 1
                ? 'Take ${s.medicine.subtitle} (${formatTime(s.time)}). Tap to confirm.'
                : 'Please take your ${formatTime(s.time)} dose. Your guardian is notified after 30 minutes.',
            payload: 'dose|${s.key}',
            notificationDetails: const NotificationDetails(android: _reminders, iOS: _darwinUrgent),
            androidScheduleMode: mode,
          );
        }
      }
    } catch (e) {
      debugPrint('Scheduling reminders failed: $e');
    }
  }

  /// Cancel the reminders of one dose (called when it is taken).
  Future<void> cancelDose(String slotKey) async {
    if (!_ready) return;
    for (final suffix in ['#1', '#2', '#snooze']) {
      await _plugin.cancel(id: stableId('$slotKey$suffix'));
    }
  }

  /// 3.3 Snooze: remind again in 10 minutes.
  Future<void> snooze(DoseSlot s) async {
    if (!_ready) return;
    await _plugin.zonedSchedule(
      id: stableId('${s.key}#snooze'),
      scheduledDate: tz.TZDateTime.now(tz.local).add(AppConfig.snooze),
      title: 'Snoozed: ${s.medicine.name}',
      body: 'Time to take ${s.medicine.subtitle} (${formatTime(s.time)}).',
      payload: 'dose|${s.key}',
      notificationDetails: const NotificationDetails(android: _reminders, iOS: _darwinUrgent),
      androidScheduleMode: await _scheduleMode(),
    );
  }

  Future<void> cancelAll() async {
    if (_ready) await _plugin.cancelAll();
  }

  Future<AndroidScheduleMode> _scheduleMode() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return AndroidScheduleMode.exactAllowWhileIdle;
    final exact = await android.canScheduleExactNotifications() ?? false;
    return exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  // ------------------------------------------------------------ voice (3.3)

  Future<void> speak(String text) async {
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (e) {
      debugPrint('TTS failed: $e');
    }
  }

  /// FNV-1a hash: the same id on every run (String.hashCode is not stable).
  static int stableId(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h & 0x7fffffff;
  }
}
