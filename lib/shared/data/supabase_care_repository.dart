import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/care_models.dart';
import 'cloud_repository.dart';

class SupabaseCareRepository implements CloudRepository {
  SupabaseCareRepository(this.client, this.userId);
  final SupabaseClient client;
  final String userId;

  void _checkIdentity() {
    if (client.auth.currentUser?.id != userId) {
      throw StateError('Your account changed. Sign in again.');
    }
  }

  Future<dynamic> _rpc(String name, Map<String, dynamic> params) async {
    _checkIdentity();
    try {
      return await client.rpc(name, params: params);
    } on PostgrestException catch (error) {
      if (error.code == 'P0001' || error.code == '42501') {
        throw CloudRuleFailure(error.message);
      }
      rethrow;
    }
  }

  @override
  Future<AccountProfile> profile() async {
    _checkIdentity();
    final row = await client
        .from('profiles')
        .select()
        .eq('id', userId)
        .single();
    return AccountProfile(
      id: row['id'],
      name: row['display_name'],
      role: row['role'],
    );
  }

  @override
  Future<List<CircleSummary>> circles() async {
    _checkIdentity();
    final rows = await client
        .from('care_circles')
        .select('id, profiles!patient_id(display_name)')
        .order('created_at');
    return rows
        .map(
          (row) => CircleSummary(
            id: row['id'],
            patientName: row['profiles']['display_name'],
          ),
        )
        .toList();
  }

  @override
  Future<String> createCircle(String about) async =>
      await _rpc('create_care_circle', {'p_about': about}) as String;
  @override
  Future<String> redeemInvite(String code) async =>
      await _rpc('redeem_circle_invite', {'p_code': code}) as String;
  @override
  Future<CircleInvite> createInvite(String circleId) async {
    final row = await _rpc('create_circle_invite', {'p_circle_id': circleId});
    return CircleInvite(
      row['code'],
      DateTime.parse(row['expires_at']).toLocal(),
    );
  }

  @override
  Future<CircleData> readCircle(String circleId) async {
    final data = await _rpc('read_care_circle', {'p_circle_id': circleId});
    return decodeCircle(data as Map<String, dynamic>);
  }

  static CircleData decodeCircle(Map<String, dynamic> data) {
    final members = (data['members'] as List)
        .map(
          (p) =>
              Caregiver(id: p['id'], name: p['display_name'], role: p['role']),
        )
        .toList();
    CareTask task(dynamic t, {bool snapshot = false}) => CareTask(
      id: t[snapshot ? 'task_id' : 'id'],
      title: t['title'],
      details: t['instructions'],
      scheduledAt: DateTime.parse(t['scheduled_at']).toLocal(),
      assignedCaregiverId: t['assigned_to'],
      completion: snapshot || t['completed_at'] == null
          ? null
          : CareRecord(
              caregiverId: t['completed_by'],
              recordedAt: DateTime.parse(t['completed_at']).toLocal(),
            ),
    );
    final patient = members.firstWhere(
      (p) => p.id == data['circle']['patient_id'],
    );
    return CircleData(
      patient: Patient(
        id: patient.id,
        name: patient.name,
        about: data['circle']['about'],
      ),
      members: members,
      tasks: (data['tasks'] as List).map((t) => task(t)).toList(),
      handovers: (data['handovers'] as List)
          .map(
            (h) => Handover(
              id: h['id'],
              outgoingCaregiverId: h['sender_id'],
              incomingCaregiverId: h['recipient_id'],
              note: h['note'],
              writtenAt: DateTime.parse(h['sent_at']).toLocal(),
              pendingTaskSnapshot: (data['snapshots'] as List)
                  .where((s) => s['handover_id'] == h['id'])
                  .map((s) => task(s, snapshot: true))
                  .toList(),
              acknowledgment: h['acknowledged_at'] == null
                  ? null
                  : CareRecord(
                      caregiverId: h['acknowledged_by'],
                      recordedAt: DateTime.parse(h['acknowledged_at'])
                          .toLocal(),
                    ),
            ),
          )
          .toList(),
    );
  }

  @override
  Future<String> saveTask(
    String circleId, {
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  }) async => await _rpc('save_care_task', {
    'p_circle_id': circleId,
    'p_task_id': id,
    'p_title': title.trim(),
    'p_instructions': details.trim(),
    'p_scheduled_at': scheduledAt.toUtc().toIso8601String(),
    'p_assigned_to': assignedCaregiverId,
  }) as String;
  @override
  Future<void> completeTask(String circleId, String id) async {
    await _rpc('complete_care_task', {
      'p_circle_id': circleId,
      'p_task_id': id,
    });
  }

  @override
  Future<void> sendHandover(
    String circleId,
    String recipientId,
    String note,
  ) async {
    await _rpc('send_care_handover', {
      'p_circle_id': circleId,
      'p_recipient_id': recipientId,
      'p_note': note.trim(),
    });
  }

  @override
  Future<void> acknowledge(String circleId, String id) async {
    await _rpc('acknowledge_care_handover', {
      'p_circle_id': circleId,
      'p_handover_id': id,
    });
  }
}
