import '../config.dart';
import '../models/models.dart';

/// Pure functions that turn medicines + dose logs into schedules,
/// statuses, adherence numbers and streaks. No Flutter or Supabase here,
/// so everything is easy to unit test.
class ScheduleLogic {
  /// Status of one scheduled dose at time [now].
  ///  * a "taken" or "missed" log decides it;
  ///  * otherwise it is Missed 30 minutes after its time (4.2),
  ///  * Due Now from 30 minutes before until 30 minutes after,
  ///  * and Upcoming before that.
  static DoseStatus statusFor(DateTime scheduledAt, DoseLog? log, DateTime now) {
    if (log != null) return log.status == LogStatus.taken ? DoseStatus.taken : DoseStatus.missed;
    if (!now.isBefore(scheduledAt.add(AppConfig.missedAfter))) return DoseStatus.missed;
    if (!now.isBefore(scheduledAt.subtract(AppConfig.missedAfter))) return DoseStatus.dueNow;
    return DoseStatus.upcoming;
  }

  /// All doses of [day], sorted by time. A dose that was scheduled before the
  /// medicine was added is skipped (the server does the same).
  static List<DoseSlot> slotsForDay(
    DateTime day,
    Iterable<Medicine> medicines,
    Map<String, DoseLog> logs,
    DateTime now,
  ) {
    final slots = <DoseSlot>[];
    for (final m in medicines) {
      if (!m.activeOn(day)) continue;
      for (final t in m.times) {
        final when = at(day, t);
        final log = logs[slotKey(m.id, day, t)];
        if (log == null && when.isBefore(m.createdAt)) continue;
        slots.add(DoseSlot(medicine: m, scheduledAt: when, log: log, status: statusFor(when, log, now)));
      }
    }
    slots.sort((a, b) {
      final c = a.scheduledAt.compareTo(b.scheduledAt);
      return c != 0 ? c : a.medicine.name.compareTo(b.medicine.name);
    });
    return slots;
  }

  /// Doses from [from] to [to] (inclusive days).
  static List<DoseSlot> slotsForRange(
    DateTime from,
    DateTime to,
    Iterable<Medicine> medicines,
    Map<String, DoseLog> logs,
    DateTime now,
  ) {
    final result = <DoseSlot>[];
    for (var d = dateOnly(from); !d.isAfter(dateOnly(to)); d = DateTime(d.year, d.month, d.day + 1)) {
      result.addAll(slotsForDay(d, medicines, logs, now));
    }
    return result;
  }

  /// The next dose still to take today (due now first, then upcoming).
  static DoseSlot? nextDose(List<DoseSlot> todaySlots) {
    for (final s in todaySlots) {
      if (s.status == DoseStatus.dueNow) return s;
    }
    for (final s in todaySlots) {
      if (s.status == DoseStatus.upcoming) return s;
    }
    return null;
  }

  /// Adherence for the last [days] days ending today (2.6).
  static Adherence adherence(int days, Iterable<Medicine> medicines, Map<String, DoseLog> logs, DateTime now) {
    final today = dateOnly(now);
    final from = DateTime(today.year, today.month, today.day - (days - 1));
    final slots = slotsForRange(from, today, medicines, logs, now);

    final daily = <DayStats>[];
    for (var d = from; !d.isAfter(today); d = DateTime(d.year, d.month, d.day + 1)) {
      final daySlots = slots.where((s) => s.date == d);
      daily.add(DayStats.of(d, daySlots));
    }

    final perMedicine = <MedicineStats>[];
    for (final m in medicines) {
      final ms = slots.where((s) => s.medicine.id == m.id);
      final taken = ms.where((s) => s.status == DoseStatus.taken).length;
      final missed = ms.where((s) => s.status == DoseStatus.missed).length;
      if (taken + missed > 0 || m.isActive) {
        perMedicine.add(MedicineStats(m, taken, missed));
      }
    }

    return Adherence(
      days: days,
      taken: slots.where((s) => s.status == DoseStatus.taken).length,
      missed: slots.where((s) => s.status == DoseStatus.missed).length,
      daily: daily,
      perMedicine: perMedicine,
      slots: slots,
    );
  }

  /// Day-by-day status for the history calendar (3.5).
  static DayStats dayStats(DateTime day, Iterable<Medicine> medicines, Map<String, DoseLog> logs, DateTime now) =>
      DayStats.of(dateOnly(day), slotsForDay(day, medicines, logs, now));

  /// Consecutive days on which every dose was taken (3.5).
  /// Today counts once all of its doses are taken; an unfinished today does
  /// not break the streak. Days without medicine are skipped.
  static int streak(Iterable<Medicine> medicines, Map<String, DoseLog> logs, DateTime now, {int maxDays = 365}) {
    if (medicines.isEmpty) return 0;
    final earliest = medicines
        .map((m) => dateOnly(m.createdAt).isAfter(dateOnly(m.startDate)) ? dateOnly(m.createdAt) : dateOnly(m.startDate))
        .reduce((a, b) => a.isBefore(b) ? a : b);

    var count = 0;
    final today = dateOnly(now);
    for (var i = 0; i < maxDays; i++) {
      final d = DateTime(today.year, today.month, today.day - i);
      if (d.isBefore(earliest)) break;
      final s = dayStats(d, medicines, logs, now);
      if (s.missed > 0) break;
      if (s.total == 0) continue;
      if (s.taken == s.total) {
        count++;
      } else if (i > 0) {
        break; // a past day with doses not taken (should not happen once marked missed)
      }
    }
    return count;
  }

  static String encouragement(int streak) {
    if (streak == 0) return 'Take today\'s doses to start a new streak.';
    if (streak < 3) return 'Good start! Keep it up.';
    if (streak < 7) return 'Great job! Keep it up!';
    if (streak < 30) return 'Amazing consistency. You\'re doing great!';
    return 'Incredible! A whole month of healthy habits.';
  }
}

class DayStats {
  final DateTime day;
  final int total;
  final int taken;
  final int missed;

  const DayStats(this.day, this.total, this.taken, this.missed);

  factory DayStats.of(DateTime day, Iterable<DoseSlot> slots) => DayStats(
        day,
        slots.length,
        slots.where((s) => s.status == DoseStatus.taken).length,
        slots.where((s) => s.status == DoseStatus.missed).length,
      );

  int get pending => total - taken - missed;
  bool get complete => total > 0 && taken == total;
  double? get rate => taken + missed == 0 ? null : taken / (taken + missed);
}

class MedicineStats {
  final Medicine medicine;
  final int taken;
  final int missed;
  const MedicineStats(this.medicine, this.taken, this.missed);

  double get rate => taken + missed == 0 ? 0 : taken / (taken + missed);
}

class Adherence {
  final int days;
  final int taken;
  final int missed;
  final List<DayStats> daily;
  final List<MedicineStats> perMedicine;
  final List<DoseSlot> slots;

  const Adherence({
    required this.days,
    required this.taken,
    required this.missed,
    required this.daily,
    required this.perMedicine,
    required this.slots,
  });

  /// Share of finished doses (taken + missed) that were taken.
  double get rate => taken + missed == 0 ? 0 : taken / (taken + missed);
}
