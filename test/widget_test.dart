import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medimate/logic/schedule_logic.dart';
import 'package:medimate/models/models.dart';
import 'package:medimate/services/notification_service.dart';

Medicine med({
  String id = 'm1',
  List<TimeOfDay> times = const [TimeOfDay(hour: 8, minute: 0), TimeOfDay(hour: 20, minute: 0)],
  DateTime? start,
  DateTime? end,
  bool active = true,
}) =>
    Medicine(
      id: id,
      groupId: 'g1',
      name: 'Metformin',
      dose: '500mg',
      form: 'Tablet',
      startDate: start ?? DateTime(2026, 1, 1),
      endDate: end,
      times: times,
      createdAt: DateTime(2025, 12, 1),
      isActive: active,
    );

DoseLog taken(String medId, DateTime day, TimeOfDay t) => DoseLog(
      groupId: 'g1',
      medicineId: medId,
      scheduledDate: day,
      scheduledTime: t,
      status: LogStatus.taken,
      takenAt: at(day, t),
    );

void main() {
  const eight = TimeOfDay(hour: 8, minute: 0);
  const twenty = TimeOfDay(hour: 20, minute: 0);
  final day = DateTime(2026, 3, 10);

  group('statusFor', () {
    final when = at(day, eight);
    test('upcoming more than 30 minutes before', () {
      expect(ScheduleLogic.statusFor(when, null, when.subtract(const Duration(minutes: 31))), DoseStatus.upcoming);
    });
    test('due now around the dose time', () {
      expect(ScheduleLogic.statusFor(when, null, when.subtract(const Duration(minutes: 30))), DoseStatus.dueNow);
      expect(ScheduleLogic.statusFor(when, null, when.add(const Duration(minutes: 29))), DoseStatus.dueNow);
    });
    test('missed 30 minutes after', () {
      expect(ScheduleLogic.statusFor(when, null, when.add(const Duration(minutes: 30))), DoseStatus.missed);
    });
    test('a taken log wins', () {
      final log = taken('m1', day, eight);
      expect(ScheduleLogic.statusFor(when, log, when.add(const Duration(hours: 5))), DoseStatus.taken);
    });
  });

  group('slotsForDay', () {
    test('one slot per time, sorted', () {
      final slots = ScheduleLogic.slotsForDay(day, [med()], {}, at(day, eight));
      expect(slots.map((s) => s.time), [eight, twenty]);
    });
    test('respects start date, end date and paused medicines', () {
      expect(ScheduleLogic.slotsForDay(day, [med(start: DateTime(2026, 3, 11))], {}, day), isEmpty);
      expect(ScheduleLogic.slotsForDay(day, [med(end: DateTime(2026, 3, 9))], {}, day), isEmpty);
      expect(ScheduleLogic.slotsForDay(day, [med(active: false)], {}, day), isEmpty);
    });
  });

  group('streak', () {
    test('counts complete days and ignores an unfinished today', () {
      final m = med(times: const [eight], start: DateTime(2026, 3, 8));
      final logs = {
        for (final d in [8, 9]) slotKey('m1', DateTime(2026, 3, d), eight): taken('m1', DateTime(2026, 3, d), eight),
      };
      // Today (10th) at 7:00: the 8:00 dose is still upcoming.
      expect(ScheduleLogic.streak([m], logs, DateTime(2026, 3, 10, 7)), 2);
    });
    test('a missed day breaks it', () {
      final m = med(times: const [eight], start: DateTime(2026, 3, 8));
      final logs = {slotKey('m1', DateTime(2026, 3, 9), eight): taken('m1', DateTime(2026, 3, 9), eight)};
      // The 8th has no log and is long past, so it is missed.
      expect(ScheduleLogic.streak([m], logs, DateTime(2026, 3, 10, 7)), 1);
    });
  });

  test('adherence rate counts only finished doses', () {
    final m = med(times: const [eight, twenty], start: day);
    final logs = {slotKey('m1', day, eight): taken('m1', day, eight)};
    // At 21:00 the 20:00 dose is still due (not missed), so 1 of 1 finished.
    final a = ScheduleLogic.adherence(1, [m], logs, at(day, const TimeOfDay(hour: 20, minute: 10)));
    expect(a.taken, 1);
    expect(a.missed, 0);
    expect(a.rate, 1.0);
  });

  test('time helpers round-trip', () {
    expect(timeKey(const TimeOfDay(hour: 8, minute: 5)), '08:05:00');
    expect(parseTime('08:05:00'), const TimeOfDay(hour: 8, minute: 5));
    expect(formatTime(const TimeOfDay(hour: 0, minute: 30)), '12:30 AM');
    expect(formatTime(const TimeOfDay(hour: 13, minute: 0)), '1:00 PM');
  });

  test('notification ids are stable', () {
    expect(NotificationService.stableId('abc'), NotificationService.stableId('abc'));
    expect(NotificationService.stableId('abc'), isNot(NotificationService.stableId('abd')));
  });
}
