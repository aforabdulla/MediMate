import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

// ---------------------------------------------------------------------------
// Date / time helpers shared by all models
// ---------------------------------------------------------------------------

final _dateFmt = DateFormat('yyyy-MM-dd');

String dateKey(DateTime d) => _dateFmt.format(d);

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime parseDate(String s) => DateTime.parse(s);

/// Parses Postgres `time` values such as "08:00:00" or "8:00".
TimeOfDay parseTime(String s) {
  final parts = s.split(':');
  return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
}

String timeKey(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';

String formatTime(TimeOfDay t) {
  final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.period == DayPeriod.am ? 'AM' : 'PM'}';
}

int minutesOf(TimeOfDay t) => t.hour * 60 + t.minute;

DateTime at(DateTime day, TimeOfDay t) => DateTime(day.year, day.month, day.day, t.hour, t.minute);

// ---------------------------------------------------------------------------
// Profile (1.2)
// ---------------------------------------------------------------------------

enum UserRole { guardian, patient }

class Profile {
  final String id;
  final String fullName;
  final String? phone;
  final String? emergencyContact;
  final UserRole role;

  const Profile({
    required this.id,
    required this.fullName,
    required this.role,
    this.phone,
    this.emergencyContact,
  });

  bool get isGuardian => role == UserRole.guardian;

  String get displayName => fullName.trim().isEmpty ? (isGuardian ? 'Guardian' : 'Patient') : fullName;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    return parts.take(2).map((p) => p.isEmpty ? '' : p[0].toUpperCase()).join();
  }

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        fullName: (j['full_name'] as String?) ?? '',
        phone: j['phone'] as String?,
        emergencyContact: j['emergency_contact'] as String?,
        role: j['role'] == 'guardian' ? UserRole.guardian : UserRole.patient,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'phone': phone,
        'emergency_contact': emergencyContact,
        'role': role.name,
      };
}

// ---------------------------------------------------------------------------
// Care group (1.3)
// ---------------------------------------------------------------------------

class CareGroup {
  final String id;
  final String name;
  final String guardianId;
  final String? patientId;
  final String joinCode;
  final String timezone;

  const CareGroup({
    required this.id,
    required this.name,
    required this.guardianId,
    required this.joinCode,
    required this.timezone,
    this.patientId,
  });

  bool get hasPatient => patientId != null;

  factory CareGroup.fromJson(Map<String, dynamic> j) => CareGroup(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? 'My Care Group',
        guardianId: j['guardian_id'] as String,
        patientId: j['patient_id'] as String?,
        joinCode: j['join_code'] as String,
        timezone: (j['timezone'] as String?) ?? 'UTC',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'guardian_id': guardianId,
        'patient_id': patientId,
        'join_code': joinCode,
        'timezone': timezone,
      };
}

// ---------------------------------------------------------------------------
// Medicine (2.1, 2.7)
// ---------------------------------------------------------------------------

const medicineForms = ['Tablet', 'Capsule', 'Syrup', 'Injection', 'Drops', 'Inhaler', 'Cream'];

class Medicine {
  final String id;
  final String groupId;
  final String name;
  final String dose;
  final String form;
  final String? instructions;
  final DateTime startDate;
  final DateTime? endDate;
  final List<TimeOfDay> times;
  final int? stockCount;
  final bool stockAlert;
  final int lowStockDays;
  final bool isActive;
  final DateTime createdAt;

  const Medicine({
    required this.id,
    required this.groupId,
    required this.name,
    required this.dose,
    required this.form,
    required this.startDate,
    required this.times,
    required this.createdAt,
    this.instructions,
    this.endDate,
    this.stockCount,
    this.stockAlert = false,
    this.lowStockDays = 7,
    this.isActive = true,
  });

  String get subtitle => [dose, form].where((s) => s.isNotEmpty).join(' • ');

  /// Times sorted from morning to night.
  List<TimeOfDay> get sortedTimes => [...times]..sort((a, b) => minutesOf(a).compareTo(minutesOf(b)));

  bool activeOn(DateTime day) {
    final d = dateOnly(day);
    if (!isActive) return false;
    if (d.isBefore(dateOnly(startDate))) return false;
    if (endDate != null && d.isAfter(dateOnly(endDate!))) return false;
    return true;
  }

  /// Number of days the current stock will last, or null when not tracked.
  int? get daysLeft => stockCount == null || times.isEmpty ? null : stockCount! ~/ times.length;

  bool get isLowStock => stockCount != null && daysLeft! <= lowStockDays;

  factory Medicine.fromJson(Map<String, dynamic> j) => Medicine(
        id: j['id'] as String,
        groupId: j['group_id'] as String,
        name: j['name'] as String,
        dose: (j['dose'] as String?) ?? '',
        form: (j['form'] as String?) ?? 'Tablet',
        instructions: j['instructions'] as String?,
        startDate: parseDate(j['start_date'] as String),
        endDate: j['end_date'] == null ? null : parseDate(j['end_date'] as String),
        times: ((j['times'] as List?) ?? const []).map((t) => parseTime(t as String)).toList(),
        stockCount: j['stock_count'] as int?,
        stockAlert: (j['stock_alert'] as bool?) ?? false,
        lowStockDays: (j['low_stock_days'] as int?) ?? 7,
        isActive: (j['is_active'] as bool?) ?? true,
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        ...toWriteJson(),
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  /// Columns the guardian sets when adding or editing a medicine.
  Map<String, dynamic> toWriteJson() => {
        'group_id': groupId,
        'name': name.trim(),
        'dose': dose.trim(),
        'form': form,
        'instructions': (instructions?.trim().isEmpty ?? true) ? null : instructions!.trim(),
        'start_date': dateKey(startDate),
        'end_date': endDate == null ? null : dateKey(endDate!),
        'times': sortedTimes.map(timeKey).toList(),
        'stock_count': stockCount,
        'stock_alert': stockAlert,
        'low_stock_days': lowStockDays,
        'is_active': isActive,
      };
}

// ---------------------------------------------------------------------------
// Dose log (3.2, 2.5)
// ---------------------------------------------------------------------------

enum LogStatus { taken, missed }

class DoseLog {
  final String? id;
  final String groupId;
  final String medicineId;
  final DateTime scheduledDate;
  final TimeOfDay scheduledTime;
  final LogStatus status;
  final DateTime? takenAt;
  final String? note;
  final String? updatedBy;

  /// True while the log only exists on this device (offline, 4.4).
  final bool unsynced;

  const DoseLog({
    required this.groupId,
    required this.medicineId,
    required this.scheduledDate,
    required this.scheduledTime,
    required this.status,
    this.id,
    this.takenAt,
    this.note,
    this.updatedBy,
    this.unsynced = false,
  });

  String get key => slotKey(medicineId, scheduledDate, scheduledTime);

  DateTime get scheduledAt => at(scheduledDate, scheduledTime);

  factory DoseLog.fromJson(Map<String, dynamic> j) => DoseLog(
        id: j['id'] as String?,
        groupId: j['group_id'] as String,
        medicineId: j['medicine_id'] as String,
        scheduledDate: parseDate(j['scheduled_date'] as String),
        scheduledTime: parseTime(j['scheduled_time'] as String),
        status: j['status'] == 'taken' ? LogStatus.taken : LogStatus.missed,
        takenAt: j['taken_at'] == null ? null : DateTime.parse(j['taken_at'] as String).toLocal(),
        note: j['note'] as String?,
        updatedBy: j['updated_by'] as String?,
        unsynced: (j['_unsynced'] as bool?) ?? false,
      );

  /// Row sent to Supabase (upsert on medicine + date + time).
  Map<String, dynamic> toUpsertJson() => {
        'group_id': groupId,
        'medicine_id': medicineId,
        'scheduled_date': dateKey(scheduledDate),
        'scheduled_time': timeKey(scheduledTime),
        'status': status.name,
        'taken_at': takenAt?.toUtc().toIso8601String(),
        'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
        'updated_by': updatedBy,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        ...toUpsertJson(),
        '_unsynced': unsynced,
      };

  DoseLog copyWith({String? id, bool? unsynced}) => DoseLog(
        id: id ?? this.id,
        groupId: groupId,
        medicineId: medicineId,
        scheduledDate: scheduledDate,
        scheduledTime: scheduledTime,
        status: status,
        takenAt: takenAt,
        note: note,
        updatedBy: updatedBy,
        unsynced: unsynced ?? this.unsynced,
      );
}

String slotKey(String medicineId, DateTime date, TimeOfDay time) =>
    '$medicineId|${dateKey(date)}|${timeKey(time)}';

// ---------------------------------------------------------------------------
// Dose slot: one scheduled dose with its computed status
// ---------------------------------------------------------------------------

enum DoseStatus {
  taken('Taken', Color(0xFF22A45D), Color(0xFFE6F6EC)),
  dueNow('Due Now', Color(0xFF1E6BF1), Color(0xFFEAF1FE)),
  upcoming('Upcoming', Color(0xFF6B7591), Color(0xFFF1F3F8)),
  missed('Missed', Color(0xFFE5484D), Color(0xFFFDECEC));

  final String label;
  final Color color;
  final Color soft;
  const DoseStatus(this.label, this.color, this.soft);

  /// Guardian view groups "due now" and "upcoming" as Pending (2.2).
  String get guardianLabel => this == dueNow || this == upcoming ? 'Pending' : label;
  Color get guardianColor => this == dueNow || this == upcoming ? const Color(0xFFF0A202) : color;
  Color get guardianSoft => this == dueNow || this == upcoming ? const Color(0xFFFFF5DB) : soft;
}

class DoseSlot {
  final Medicine medicine;
  final DateTime scheduledAt;
  final DoseLog? log;
  final DoseStatus status;

  const DoseSlot({required this.medicine, required this.scheduledAt, required this.status, this.log});

  TimeOfDay get time => TimeOfDay.fromDateTime(scheduledAt);
  DateTime get date => dateOnly(scheduledAt);
  String get key => slotKey(medicine.id, date, time);
  bool get isTaken => status == DoseStatus.taken;
}

// ---------------------------------------------------------------------------
// Alerts (2.3, 2.4, 3.4, 4.2, 2.7)
// ---------------------------------------------------------------------------

enum AlertType {
  reminder('Reminder', Icons.notifications_active_rounded),
  emergency('Emergency', Icons.warning_amber_rounded),
  sos('SOS', Icons.sos_rounded),
  missed('Missed dose', Icons.cancel_rounded),
  lowStock('Low stock', Icons.inventory_2_rounded);

  final String label;
  final IconData icon;
  const AlertType(this.label, this.icon);

  String get dbName => this == lowStock ? 'low_stock' : name;

  static AlertType fromDb(String s) => s == 'low_stock'
      ? lowStock
      : AlertType.values.firstWhere((t) => t.name == s, orElse: () => reminder);
}

class AppAlert {
  final String id;
  final String groupId;
  final AlertType type;
  final String? senderId;
  final String? medicineId;
  final String message;
  final DateTime createdAt;
  final DateTime? acknowledgedAt;

  const AppAlert({
    required this.id,
    required this.groupId,
    required this.type,
    required this.message,
    required this.createdAt,
    this.senderId,
    this.medicineId,
    this.acknowledgedAt,
  });

  bool get isOpen => acknowledgedAt == null;

  factory AppAlert.fromJson(Map<String, dynamic> j) => AppAlert(
        id: j['id'] as String,
        groupId: j['group_id'] as String,
        type: AlertType.fromDb(j['type'] as String),
        senderId: j['sender_id'] as String?,
        medicineId: j['medicine_id'] as String?,
        message: (j['message'] as String?) ?? '',
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        acknowledgedAt:
            j['acknowledged_at'] == null ? null : DateTime.parse(j['acknowledged_at'] as String).toLocal(),
      );
}
