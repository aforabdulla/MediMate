import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../logic/schedule_logic.dart';
import '../models/models.dart';
import '../services/local_store.dart';
import '../services/notification_service.dart';
import '../services/repository.dart';

/// Single source of truth for the app.
///
/// Holds the signed-in user, their care group and the group's medicines,
/// dose logs and alerts. Keeps them in sync with Supabase Realtime (4.1),
/// stores ticks offline and syncs them later (4.4), and schedules the
/// patient's reminders (3.3, 4.3).
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState(this.repo, this.local);

  final Repository repo;
  final LocalStore local;
  final notifications = NotificationService.instance;

  // ------------------------------------------------------------------ state

  bool loading = true;
  bool offline = false;
  String? loadError;

  Profile? profile;
  CareGroup? group;

  /// The other member: the patient for a guardian, the guardian for a patient.
  Profile? partner;

  List<Medicine> medicines = [];
  final Map<String, DoseLog> logs = {};
  List<AppAlert> alerts = [];

  int get pendingSync => local.pendingCount;

  bool get isSignedIn => Supabase.instance.client.auth.currentSession != null;
  bool get isGuardian => profile?.isGuardian ?? false;
  String? get userId => Supabase.instance.client.auth.currentUser?.id;

  /// Alerts from the other member, for the UI to show (emergency screens etc).
  final _incoming = StreamController<AppAlert>.broadcast();
  Stream<AppAlert> get incomingAlerts => _incoming.stream;

  /// Doses that just became due while the app is open (voice reminder, 3.3).
  final _dueNow = StreamController<DoseSlot>.broadcast();
  Stream<DoseSlot> get doseDue => _dueNow.stream;

  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<List<ConnectivityResult>>? _netSub;
  RealtimeChannel? _channel;
  String? _channelGroupId;
  Timer? _ticker;
  final Set<String> _announced = {};
  final Set<String> _seenAlerts = {};
  int _tickCount = 0;

  // ------------------------------------------------------------- lifecycle

  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);

    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedOut) _clear();
    });

    _netSub = Connectivity().onConnectivityChanged.listen((results) {
      final nowOffline = results.every((r) => r == ConnectivityResult.none);
      if (offline && !nowOffline) {
        offline = false;
        _onReconnect();
      } else if (nowOffline != offline) {
        offline = nowOffline;
      }
      notifyListeners();
    });
    final initial = await Connectivity().checkConnectivity();
    offline = initial.every((r) => r == ConnectivityResult.none);

    _ticker = Timer.periodic(const Duration(seconds: 30), (_) => _tick());

    if (isSignedIn) {
      await loadUser();
    } else {
      loading = false;
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && isSignedIn) {
      // Catch up on anything missed while in the background.
      refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    _netSub?.cancel();
    _ticker?.cancel();
    _channel?.unsubscribe();
    _incoming.close();
    _dueNow.close();
    super.dispose();
  }

  // ------------------------------------------------------------------ auth

  Future<String?> signUp({
    required String email,
    required String password,
    required String fullName,
    required UserRole role,
    String? phone,
  }) async {
    final res = await repo.signUp(email: email, password: password, fullName: fullName, role: role, phone: phone);
    if (res.session == null) {
      return 'Account created. Please confirm your email, then log in.';
    }
    await loadUser();
    return null;
  }

  Future<void> signIn(String email, String password) async {
    await repo.signIn(email, password);
    await loadUser();
  }

  Future<void> signOut() async {
    await notifications.cancelAll();
    await local.clearQueue();
    await local.clearCache();
    await repo.signOut();
    _clear();
  }

  void _clear() {
    _channel?.unsubscribe();
    _channel = null;
    profile = null;
    group = null;
    partner = null;
    medicines = [];
    logs.clear();
    alerts = [];
    _announced.clear();
    _seenAlerts.clear();
    loading = false;
    notifyListeners();
  }

  // ------------------------------------------------------------- loading

  /// Loads the profile and care group of the signed-in user.
  Future<void> loadUser() async {
    final uid = userId;
    if (uid == null) return;
    loading = true;
    loadError = null;
    notifyListeners();
    try {
      profile = await repo.fetchProfile(uid);
      group = profile == null ? null : await repo.fetchMyGroup(profile!);
      offline = false;
      if (group != null) {
        await _loadGroupData();
      } else {
        _channel?.unsubscribe();
        _channel = null;
      }
      _saveCache();
    } catch (e) {
      if (_isNetworkError(e)) {
        offline = true;
        _restoreCache(uid);
      } else {
        loadError = friendlyError(e);
      }
    }
    loading = false;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (group == null) return loadUser();
    try {
      await _flushQueue();
      await _loadGroupData();
      offline = false;
      _saveCache();
    } catch (e) {
      if (_isNetworkError(e)) offline = true;
    }
    notifyListeners();
  }

  Future<void> _loadGroupData() async {
    final g = group!;
    final me = profile!;
    final partnerId = me.isGuardian ? g.patientId : g.guardianId;

    final results = await Future.wait([
      repo.fetchMedicines(g.id),
      repo.fetchLogs(g.id, DateTime.now().subtract(const Duration(days: 100))),
      repo.fetchAlerts(g.id),
      partnerId == null ? Future.value(null) : repo.fetchProfile(partnerId),
    ]);
    medicines = results[0] as List<Medicine>;
    final serverLogs = results[1] as List<DoseLog>;
    alerts = results[2] as List<AppAlert>;
    partner = results[3] as Profile?;
    _seenAlerts.addAll(alerts.map((a) => a.id));

    // Keep local ticks that are not synced yet on top of the server copy.
    final unsynced = logs.values.where((l) => l.unsynced).toList();
    logs
      ..clear()
      ..addEntries(serverLogs.map((l) => MapEntry(l.key, l)));
    for (final l in unsynced) {
      logs[l.key] = l;
    }

    _subscribe();
    _rescheduleReminders();
    // Fallback missed-dose check in case the server cron job is not set up.
    if (me.isGuardian && g.hasPatient) unawaited(repo.markMissed(g.id).catchError((_) {}));
  }

  // ------------------------------------------------------- realtime (4.1)

  void _subscribe() {
    final g = group;
    if (g == null) return;
    if (_channel != null && _channelGroupId == g.id) return;
    _channel?.unsubscribe();

    PostgresChangeFilter byGroup() =>
        PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'group_id', value: g.id);

    _channelGroupId = g.id;
    _channel = Supabase.instance.client
        .channel('group-${g.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'care_groups',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: g.id),
          callback: _onGroupChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'medicines',
          filter: byGroup(),
          callback: (_) => _reloadMedicines(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'dose_logs',
          filter: byGroup(),
          callback: _onLogChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'alerts',
          filter: byGroup(),
          callback: _onAlertChange,
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed && offline) {
            offline = false;
            _onReconnect();
          }
        });
  }

  void _onGroupChange(PostgresChangePayload p) {
    if (p.eventType == PostgresChangeEvent.delete) {
      loadUser();
      return;
    }
    final updated = CareGroup.fromJson(p.newRecord);
    final before = group;
    group = updated;
    final me = profile;
    if (me != null && !me.isGuardian && updated.patientId != me.id) {
      // The guardian removed this patient from the group.
      loadUser();
      return;
    }
    if (before?.patientId != updated.patientId) {
      refresh(); // a patient joined or left
    }
    _saveCache();
    notifyListeners();
  }

  Future<void> _reloadMedicines() async {
    final g = group;
    if (g == null) return;
    try {
      medicines = await repo.fetchMedicines(g.id);
      _rescheduleReminders();
      _saveCache();
      notifyListeners();
    } catch (_) {}
  }

  void _onLogChange(PostgresChangePayload p) {
    if (p.eventType == PostgresChangeEvent.delete) {
      if (p.oldRecord.containsKey('medicine_id')) {
        final old = DoseLog.fromJson(p.oldRecord);
        if (!(logs[old.key]?.unsynced ?? false)) logs.remove(old.key);
      } else {
        refresh();
        return;
      }
    } else {
      final log = DoseLog.fromJson(p.newRecord);
      logs[log.key] = log;
      if (log.status == LogStatus.taken) notifications.cancelDose(log.key);
    }
    _saveCache();
    notifyListeners();
  }

  void _onAlertChange(PostgresChangePayload p) {
    if (p.eventType == PostgresChangeEvent.delete) return;
    final alert = AppAlert.fromJson(p.newRecord);
    final i = alerts.indexWhere((a) => a.id == alert.id);
    if (i >= 0) {
      alerts[i] = alert;
    } else {
      alerts.insert(0, alert);
    }
    if (p.eventType == PostgresChangeEvent.insert && _seenAlerts.add(alert.id)) {
      _handleIncoming(alert);
    }
    notifyListeners();
  }

  /// Notify this user about an alert from the other member or the system.
  void _handleIncoming(AppAlert a) {
    if (a.senderId == userId) return;
    if (DateTime.now().difference(a.createdAt).inMinutes.abs() > 5) return;
    final who = partner?.displayName ?? (isGuardian ? 'Your patient' : 'Your guardian');

    if (isGuardian) {
      switch (a.type) {
        case AlertType.sos:
          notifications.showAlert(a, title: 'SOS: $who needs help!', body: 'Tap to open and call now.');
        case AlertType.missed:
          notifications.showAlert(a, title: 'Missed dose', body: '$who: ${a.message}');
        case AlertType.lowStock:
          notifications.showAlert(a, title: 'Low stock', body: a.message);
        default:
          return;
      }
    } else {
      switch (a.type) {
        case AlertType.reminder:
          notifications.showAlert(a, title: 'Reminder from $who', body: a.message);
          notifications.speak(a.message.isEmpty ? '$who reminds you to take your medicine.' : a.message);
        case AlertType.emergency:
          notifications.showAlert(a, title: 'Emergency alert from $who', body: a.message);
        default:
          return;
      }
    }
    _incoming.add(a);
  }

  // ------------------------------------------------------------ care group

  Future<void> createGroup(String name) async {
    group = await repo.createGroup(name, notifications.localTimezone);
    await _loadGroupData();
    _saveCache();
    notifyListeners();
  }

  Future<void> joinGroup(String code) async {
    group = await repo.joinGroup(code);
    await _loadGroupData();
    _saveCache();
    notifyListeners();
  }

  Future<void> regenerateCode() async {
    final g = group!;
    final code = await repo.regenerateCode(g.id);
    group = CareGroup(
      id: g.id,
      name: g.name,
      guardianId: g.guardianId,
      patientId: g.patientId,
      joinCode: code,
      timezone: g.timezone,
    );
    _saveCache();
    notifyListeners();
  }

  Future<void> leaveGroup() async {
    await repo.leaveGroup();
    await notifications.cancelAll();
    await loadUser();
  }

  Future<void> removePatient() async {
    await repo.removePatient(group!.id);
    await refresh();
  }

  Future<void> updateProfile({String? fullName, String? phone, String? emergencyContact}) async {
    profile = await repo.updateProfile(
      profile!.id,
      fullName: fullName,
      phone: phone,
      emergencyContact: emergencyContact,
    );
    _saveCache();
    notifyListeners();
  }

  // --------------------------------------------------------- medicines (2.1)

  Future<void> saveMedicine(Medicine m, {required bool isNew}) async {
    final saved = isNew ? await repo.addMedicine(m) : await repo.updateMedicine(m);
    medicines = [...medicines.where((x) => x.id != saved.id), saved];
    _saveCache();
    notifyListeners();
  }

  Future<void> deleteMedicine(Medicine m) async {
    await repo.deleteMedicine(m.id);
    medicines = medicines.where((x) => x.id != m.id).toList();
    logs.removeWhere((_, l) => l.medicineId == m.id);
    _saveCache();
    notifyListeners();
  }

  Medicine? medicineById(String id) => medicines.where((m) => m.id == id).firstOrNull;

  // ------------------------------------------------ dose confirmation (3.2)

  /// Marks a dose as taken. Saved locally first so it works offline (4.4).
  Future<void> markTaken(DoseSlot slot, {String? note}) async {
    final log = DoseLog(
      groupId: group!.id,
      medicineId: slot.medicine.id,
      scheduledDate: slot.date,
      scheduledTime: slot.time,
      status: LogStatus.taken,
      takenAt: DateTime.now(),
      note: note,
      updatedBy: userId,
      unsynced: true,
    );
    logs[log.key] = log;
    notifications.cancelDose(log.key);
    _saveCache();
    notifyListeners();

    await local.enqueue({'op': 'upsert', 'log': log.toUpsertJson()});
    await _flushQueue();
  }

  /// Un-ticks a dose that was marked by mistake.
  Future<void> undoTaken(DoseSlot slot) async {
    logs.remove(slot.key);
    _saveCache();
    notifyListeners();
    await local.enqueue({
      'op': 'delete',
      'medicine_id': slot.medicine.id,
      'date': dateKey(slot.date),
      'time': timeKey(slot.time),
    });
    await _flushQueue();
    _rescheduleReminders();
  }

  Future<void> snooze(DoseSlot slot) => notifications.snooze(slot);

  bool _flushing = false;

  /// Sends queued offline changes to Supabase, oldest first.
  Future<void> _flushQueue() async {
    if (_flushing) return;
    _flushing = true;
    try {
      for (final op in local.pending) {
        try {
          if (op.data['op'] == 'upsert') {
            final saved = await repo.upsertLog(DoseLog.fromJson(Map<String, dynamic>.from(op.data['log'])));
            logs[saved.key] = saved;
          } else if (op.data['op'] == 'delete') {
            await repo.deleteLog(op.data['medicine_id'], op.data['date'], op.data['time']);
          }
          await local.remove(op.key);
        } catch (e) {
          if (_isNetworkError(e)) {
            offline = true;
            break; // try again when the connection returns
          }
          debugPrint('Dropping change the server rejected: $e');
          await local.remove(op.key);
        }
      }
    } finally {
      _flushing = false;
      _saveCache();
      notifyListeners();
    }
  }

  Future<void> _onReconnect() async {
    await _flushQueue();
    await refresh();
  }

  // ---------------------------------------------- alerts (2.3, 2.4, 3.4)

  Future<AppAlert> sendAlert(AlertType type, String message) async {
    final a = await repo.sendAlert(group!.id, userId!, type, message);
    _seenAlerts.add(a.id);
    if (!alerts.any((x) => x.id == a.id)) alerts.insert(0, a);
    notifyListeners();
    return a;
  }

  Future<void> acknowledge(AppAlert a) async {
    await repo.acknowledgeAlert(a.id);
    final i = alerts.indexWhere((x) => x.id == a.id);
    if (i >= 0) {
      alerts[i] = AppAlert(
        id: a.id,
        groupId: a.groupId,
        type: a.type,
        senderId: a.senderId,
        medicineId: a.medicineId,
        message: a.message,
        createdAt: a.createdAt,
        acknowledgedAt: DateTime.now(),
      );
    }
    notifyListeners();
  }

  AppAlert? alertById(String id) => alerts.where((a) => a.id == id).firstOrNull;

  int get openAlertCount => alerts.where((a) => a.isOpen && a.senderId != userId).length;

  // ------------------------------------------------------ computed views

  DateTime get now => DateTime.now();

  List<DoseSlot> slotsFor(DateTime day) => ScheduleLogic.slotsForDay(day, medicines, logs, now);

  List<DoseSlot> get todaySlots => slotsFor(now);

  DoseSlot? get nextDose => ScheduleLogic.nextDose(todaySlots);

  DoseSlot? slotByKey(String key) {
    final parts = key.split('|');
    if (parts.length != 3) return null;
    final day = parseDate(parts[1]);
    return slotsFor(day).where((s) => s.key == key).firstOrNull;
  }

  Adherence adherence(int days) => ScheduleLogic.adherence(days, medicines, logs, now);

  int get streak => ScheduleLogic.streak(medicines, logs, now);

  List<DoseLog> get recentLogs {
    final list = logs.values.toList()..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
    return list;
  }

  // ------------------------------------------------- reminders (3.3, 4.3)

  void _rescheduleReminders() {
    if (isGuardian || group == null) return;
    final today = dateOnly(now);
    final slots = [
      ...slotsFor(today),
      ...slotsFor(today.add(const Duration(days: 1))),
    ];
    notifications.scheduleDoseReminders(slots);
  }

  /// Runs every 30 seconds: refreshes statuses and speaks due reminders.
  void _tick() {
    if (group == null) return;
    _tickCount++;
    if (!isGuardian) {
      final n = now;
      for (final s in todaySlots) {
        final dueFor = n.difference(s.scheduledAt);
        if (s.status == DoseStatus.dueNow && !dueFor.isNegative && dueFor.inMinutes < 2 && _announced.add(s.key)) {
          notifications.speak('It is time to take ${s.medicine.name}, ${s.medicine.dose}.');
          _dueNow.add(s);
        }
      }
    } else if (_tickCount % 10 == 0 && group!.hasPatient && !offline) {
      repo.markMissed(group!.id).catchError((_) {});
    }
    if (local.pendingCount > 0 && !offline) _flushQueue();
    notifyListeners(); // statuses change with time
  }

  // ------------------------------------------------------- cache (4.4)

  void _saveCache() {
    final uid = userId;
    if (uid == null) return;
    local.put('user', uid);
    local.put('profile', profile?.toJson());
    local.put('group', group?.toJson());
    local.put('partner', partner?.toJson());
    local.put('medicines', medicines.map((m) => m.toJson()).toList());
    local.put('logs', logs.values.map((l) => l.toJson()).toList());
  }

  void _restoreCache(String uid) {
    if (local.get<String>('user') != uid) return;
    final p = local.get<Map<String, dynamic>>('profile');
    final g = local.get<Map<String, dynamic>>('group');
    final pa = local.get<Map<String, dynamic>>('partner');
    profile = p == null ? null : Profile.fromJson(p);
    group = g == null ? null : CareGroup.fromJson(g);
    partner = pa == null ? null : Profile.fromJson(pa);
    medicines = (local.get<List>('medicines') ?? [])
        .map((m) => Medicine.fromJson(Map<String, dynamic>.from(m as Map)))
        .toList();
    logs
      ..clear()
      ..addEntries((local.get<List>('logs') ?? [])
          .map((l) => DoseLog.fromJson(Map<String, dynamic>.from(l as Map)))
          .map((l) => MapEntry(l.key, l)));
    _rescheduleReminders();
  }

  // ------------------------------------------------------------ helpers

  static bool _isNetworkError(Object e) =>
      e is! PostgrestException && e is! AuthApiException && e is! FormatException && e is! TypeError;

  static String friendlyError(Object e) {
    if (e is AuthException) return e.message;
    if (e is PostgrestException) {
      if (e.code == '42501') {
        return 'The database is not allowing this yet. Run the grants SQL file in Supabase, then try again.';
      }
      var msg = e.message;
      if (msg.trim().startsWith('{')) {
        try {
          msg = (jsonDecode(msg) as Map)['message']?.toString() ?? msg;
        } catch (_) {}
      }
      return msg;
    }
    if (_isNetworkError(e)) return 'No internet connection. Please try again.';
    return e.toString();
  }
}
