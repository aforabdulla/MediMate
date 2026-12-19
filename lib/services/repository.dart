import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

/// All Supabase reads and writes in one place.
class Repository {
  SupabaseClient get db => Supabase.instance.client;

  // ---------------------------------------------------------------- auth (1.1)

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    required UserRole role,
    String? phone,
  }) =>
      db.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': fullName.trim(), 'role': role.name, 'phone': phone?.trim()},
      );

  Future<AuthResponse> signIn(String email, String password) =>
      db.auth.signInWithPassword(email: email.trim(), password: password);

  Future<void> signOut() => db.auth.signOut();

  // ------------------------------------------------------------- profile (1.2)

  Future<Profile?> fetchProfile(String id) async {
    final row = await db.from('profiles').select().eq('id', id).maybeSingle();
    return row == null ? null : Profile.fromJson(row);
  }

  Future<Profile> updateProfile(String id, {String? fullName, String? phone, String? emergencyContact}) async {
    final row = await db
        .from('profiles')
        .update({'full_name': fullName, 'phone': phone, 'emergency_contact': emergencyContact})
        .eq('id', id)
        .select()
        .single();
    return Profile.fromJson(row);
  }

  // ------------------------------------------------------ care group (1.3, 1.4)

  Future<CareGroup?> fetchMyGroup(Profile me) async {
    final column = me.isGuardian ? 'guardian_id' : 'patient_id';
    final row = await db
        .from('care_groups')
        .select()
        .eq(column, me.id)
        .order('created_at')
        .limit(1)
        .maybeSingle();
    return row == null ? null : CareGroup.fromJson(row);
  }

  Future<CareGroup> createGroup(String name, String timezone) async {
    final row = await db.rpc('create_care_group', params: {'p_name': name, 'p_timezone': timezone});
    return CareGroup.fromJson(Map<String, dynamic>.from(row as Map));
  }

  Future<CareGroup> joinGroup(String code) async {
    final row = await db.rpc('join_care_group', params: {'p_code': code});
    return CareGroup.fromJson(Map<String, dynamic>.from(row as Map));
  }

  Future<String> regenerateCode(String groupId) async =>
      await db.rpc('regenerate_join_code', params: {'p_group': groupId}) as String;

  Future<void> renameGroup(String groupId, String name) =>
      db.from('care_groups').update({'name': name}).eq('id', groupId);

  Future<void> leaveGroup() => db.rpc('leave_care_group');

  Future<void> removePatient(String groupId) => db.rpc('remove_patient', params: {'p_group': groupId});

  // ------------------------------------------------------------ medicines (2.1)

  Future<List<Medicine>> fetchMedicines(String groupId) async {
    final rows = await db.from('medicines').select().eq('group_id', groupId).order('created_at');
    return rows.map(Medicine.fromJson).toList();
  }

  Future<Medicine> addMedicine(Medicine m) async =>
      Medicine.fromJson(await db.from('medicines').insert(m.toWriteJson()).select().single());

  Future<Medicine> updateMedicine(Medicine m) async =>
      Medicine.fromJson(await db.from('medicines').update(m.toWriteJson()).eq('id', m.id).select().single());

  Future<void> deleteMedicine(String id) => db.from('medicines').delete().eq('id', id);

  // ------------------------------------------------------------ dose logs (3.2)

  Future<List<DoseLog>> fetchLogs(String groupId, DateTime from) async {
    final rows = await db
        .from('dose_logs')
        .select()
        .eq('group_id', groupId)
        .gte('scheduled_date', dateKey(from))
        .order('scheduled_date', ascending: false);
    return rows.map(DoseLog.fromJson).toList();
  }

  Future<DoseLog> upsertLog(DoseLog log) async => DoseLog.fromJson(
        await db
            .from('dose_logs')
            .upsert(log.toUpsertJson(), onConflict: 'medicine_id,scheduled_date,scheduled_time')
            .select()
            .single(),
      );

  Future<void> deleteLog(String medicineId, String date, String time) => db
      .from('dose_logs')
      .delete()
      .eq('medicine_id', medicineId)
      .eq('scheduled_date', date)
      .eq('scheduled_time', time);

  /// Fallback for 4.2 when the server-side cron job is not available.
  Future<void> markMissed(String groupId) => db.rpc('mark_missed_doses', params: {'p_group': groupId});

  // --------------------------------------------------------------- alerts

  Future<List<AppAlert>> fetchAlerts(String groupId) async {
    final rows =
        await db.from('alerts').select().eq('group_id', groupId).order('created_at', ascending: false).limit(100);
    return rows.map(AppAlert.fromJson).toList();
  }

  Future<AppAlert> sendAlert(String groupId, String senderId, AlertType type, String message) async =>
      AppAlert.fromJson(
        await db
            .from('alerts')
            .insert({'group_id': groupId, 'sender_id': senderId, 'type': type.dbName, 'message': message})
            .select()
            .single(),
      );

  Future<void> acknowledgeAlert(String id) =>
      db.from('alerts').update({'acknowledged_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
}
