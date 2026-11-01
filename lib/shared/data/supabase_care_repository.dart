import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/care_models.dart';
import '../models/task_recurrence.dart';
import 'cloud_repository.dart';
import 'connection_failure.dart';
import '../models/circle_tools.dart';
import '../../features/circle_tools/circle_tools_repository.dart';

class SupabaseCareRepository implements CloudRepository, CircleToolsRepository {
  SupabaseCareRepository(this.client, this.userId, {this.onAccessDenied});
  final SupabaseClient client;
  final String userId;
  final Future<void> Function()? onAccessDenied;
  static int _watchId = 0;

  Future<void> _checkAccountStatus() async {
    try {
      await onAccessDenied?.call();
    } catch (_) {
      // A failed secondary status check must never turn confirmed denial into
      // a transport failure that permits cached access.
    }
  }

  void _checkIdentity() {
    if (client.auth.currentUser?.id != userId) {
      throw const CloudAccessFailure(
        'Your account changed. Sign in again.',
        authentication: true,
      );
    }
  }

  Future<T> _guard<T>(Future<T> Function() read) async {
    _checkIdentity();
    try {
      final result = await read();
      _checkIdentity();
      return result;
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        await _checkAccountStatus();
        throw CloudAccessFailure(error.message);
      }
      if (error.code == 'PGRST116') {
        await _checkAccountStatus();
        throw const CloudAccessFailure(
          'Your account profile is unavailable. Sign out and sign in online again.',
          authentication: true,
        );
      }
      if ([
        'PGRST301',
        'PGRST302',
        'PGRST303',
        '401',
        '403',
      ].contains(error.code)) {
        throw const CloudAccessFailure(
          'Your session is no longer authorized. Sign in again.',
          authentication: true,
        );
      }
      if (error.code == 'P0001') {
        throw CloudRuleFailure(error.message);
      }
      rethrow;
    } on AuthException catch (error) {
      if (isConnectionFailure(error)) rethrow;
      if (['400', '401', '403'].contains(error.statusCode)) {
        throw const CloudAccessFailure(
          'Your session is no longer authorized. Sign in again.',
          authentication: true,
        );
      }
      rethrow;
    }
  }

  Future<dynamic> _rpc(String name, Map<String, dynamic> params) =>
      _guard(() async => await client.rpc(name, params: params));

  @override
  Future<AccountProfile> profile() => _guard(() async {
    _checkIdentity();
    final row = await client
        .from('profiles')
        .select()
        .eq('id', userId)
        .single();
    _checkIdentity();
    return AccountProfile(
      id: row['id'],
      name: row['display_name'],
      role: row['role'],
    );
  });

  @override
  Future<List<CircleSummary>> circles() => _guard(() async {
    _checkIdentity();
    final rows = await client
        .from('care_circles')
        .select('id, profiles!patient_id(display_name)')
        .order('created_at');
    _checkIdentity();
    return rows
        .map(
          (row) => CircleSummary(
            id: row['id'],
            patientName: row['profiles']['display_name'],
          ),
        )
        .toList();
  });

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
    final data = await _rpc('sync_care_circle', {'p_circle_id': circleId});
    return decodeCircle(data as Map<String, dynamic>);
  }

  @override
  CircleSubscription watchCircle(
    String circleId, {
    required void Function(CircleUpdate update) onUpdate,
    required void Function(CircleConnection connection) onConnection,
  }) {
    _checkIdentity();
    final channel = client.channel(
      'care-circle:$userId:$circleId:${++_watchId}',
    );
    final subscription = _SupabaseCircleSubscription(client, channel);
    bool active() =>
        !subscription.closed && client.auth.currentUser?.id == userId;
    // INSERT/UPDATE signals also cover membership DELETE, without subscribing
    // to raw DELETE events (whose RLS/old-row semantics differ from SELECT).
    for (final event in [
      PostgresChangeEvent.insert,
      PostgresChangeEvent.update,
    ]) {
      channel.onPostgresChanges(
        event: event,
        schema: 'public',
        table: 'care_circle_updates',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'circle_id',
          value: circleId,
        ),
        callback: (payload) {
          final row = payload.newRecord;
          if (!active() ||
              row['circle_id'] != circleId ||
              row['user_id'] != userId) {
            return;
          }
          onUpdate(
            CircleUpdate(
              circleId,
              membershipRevoked: row['is_member'] == false,
            ),
          );
        },
      );
    }
    // A channel can join before Postgres replication is ready. Cover that gap.
    channel.onSystemEvents((payload) {
      if (active() &&
          payload is Map &&
          payload['extension'] == 'postgres_changes' &&
          payload['status'] == 'ok') {
        onConnection(CircleConnection.connected);
      }
    });
    try {
      channel.subscribe((status, error) {
        if (!active()) return;
        onConnection(
          status == RealtimeSubscribeStatus.subscribed
              ? CircleConnection.connected
              : CircleConnection.disconnected,
        );
      });
    } catch (_) {
      unawaited(subscription.close());
      rethrow;
    }
    return subscription;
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
      recurrenceId: t['recurrence_id'],
      occurrenceDate: t['occurrence_date'],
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
      contacts: [
        for (final row in data['emergency_contacts'] as List? ?? [])
          EmergencyContact.fromJson(Map<String, dynamic>.from(row)),
      ],
      patient: Patient(
        id: patient.id,
        name: patient.name,
        about: data['circle']['about'],
      ),
      members: members,
      identities: (data['identities'] as List? ?? [])
          .map(
            (p) => Caregiver(
              id: p['id'],
              name: p['display_name'],
              role: p['role'],
            ),
          )
          .toList(),
      tasks: (data['tasks'] as List).map((t) => task(t)).toList(),
      recurrences: [
        for (final row in data['recurrences'] as List? ?? [])
          TaskRecurrence.fromJson(Map<String, dynamic>.from(row)),
      ],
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
              cancellation: h['canceled_at'] == null
                  ? null
                  : HandoverCancellation(
                      caregiverId: h['canceled_by'],
                      recordedAt: DateTime.parse(h['canceled_at']).toLocal(),
                      reason: h['cancellation_reason'],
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
  Future<void> deleteTask(String circleId, String id) async {
    await _rpc('delete_care_task', {'p_circle_id': circleId, 'p_task_id': id});
  }

  @override
  Future<String> sendHandover(
    String circleId,
    String recipientId,
    String note,
  ) async => await _rpc('send_care_handover', {
    'p_circle_id': circleId,
    'p_recipient_id': recipientId,
    'p_note': note.trim(),
  }) as String;

  @override
  Future<void> acknowledge(String circleId, String id) async {
    await _rpc('acknowledge_care_handover', {
      'p_circle_id': circleId,
      'p_handover_id': id,
    });
  }

  @override
  Future<void> cancelHandover(String circleId, String id, String reason) async {
    await _rpc('cancel_care_handover', {
      'p_circle_id': circleId,
      'p_handover_id': id,
      'p_reason': reason.trim(),
    });
  }

  @override
  Future<void> removeCaregiver(String circleId, String caregiverId) async {
    await _rpc('remove_circle_caregiver', {
      'p_circle_id': circleId,
      'p_caregiver_id': caregiverId,
    });
  }

  @override
  Future<String> createRecurringTask(
    String circleId,
    RecurringTaskInput input,
  ) async => await _rpc('create_recurring_care_task', {
    'p_circle_id': circleId,
    'p_title': input.title.trim(),
    'p_instructions': input.details.trim(),
    'p_repeat_kind': input.repeatKind,
    'p_weekdays': input.weekdays,
    'p_start_date': input.startDate,
    'p_local_time': input.localTime,
    'p_time_zone': input.timeZone,
    'p_end_date': input.endDate,
    'p_assigned_to': input.assignedCaregiverId,
  }) as String;
  @override
  Future<void> stopRecurringTask(String circleId, String recurrenceId) async {
    await _rpc('stop_recurring_care_task', {
      'p_circle_id': circleId,
      'p_recurrence_id': recurrenceId,
    });
  }

  @override
  Future<void> saveDisplayName(String name) async {
    await _rpc('save_display_name', {'p_name': name.trim()});
  }

  @override
  Future<void> savePatientSummary(String circleId, String about) async {
    await _rpc('save_patient_summary', {
      'p_circle_id': circleId,
      'p_about': about.trim(),
    });
  }

  @override
  Future<String> saveEmergencyContact(
    String circleId, {
    String? id,
    required String name,
    required String relationship,
    required String phone,
  }) async => await _rpc('save_emergency_contact', {
    'p_circle_id': circleId,
    'p_contact_id': id,
    'p_name': name.trim(),
    'p_relationship': relationship.trim(),
    'p_phone': phone.trim(),
  }) as String;
  @override
  Future<void> deleteEmergencyContact(String circleId, String id) async {
    await _rpc('delete_emergency_contact', {
      'p_circle_id': circleId,
      'p_contact_id': id,
    });
  }

  @override
  Future<ActivityPageData> readActivity(
    String circleId, {
    CareActivity? before,
  }) async => ActivityPageData.fromJson(
    Map<String, dynamic>.from(
      await _rpc('read_care_activity', {
        'p_circle_id': circleId,
        'p_before_at': before?.timestamp,
        'p_before_id': before?.id,
        'p_limit': 20,
      }),
    ),
  );
  @override
  Future<CareReport> readReport(
    String circleId,
    String start,
    String end,
    String timeZone,
  ) async {
    final row = Map<String, dynamic>.from(
      await _rpc('read_care_report', {
        'p_circle_id': circleId,
        'p_start': start,
        'p_end': end,
        'p_time_zone': timeZone,
      }),
    );
    if (row['data']?['circle']?['id'] != circleId ||
        row['data']?['circle']?['patient_id'] != userId) {
      throw const CloudAccessFailure(
        'The report does not belong to this account and circle.',
      );
    }
    return CareReport(
      circleId: circleId,
      start: row['start'],
      end: row['end'],
      timeZone: row['time_zone'],
      verifiedAt: DateTime.parse(row['verified_at']),
      data: decodeCircle(Map<String, dynamic>.from(row['data'])),
      snapshotCurrentTasks: {
        for (final t in row['snapshot_current_tasks'])
          t['id'] as String: t['completed_at'] == null
              ? 'Pending'
              : 'Completed',
      },
    );
  }

  @override
  Future<void> verifyReportAccess(String circleId) async {
    await _rpc('verify_care_report_access', {'p_circle_id': circleId});
  }
}

class _SupabaseCircleSubscription implements CircleSubscription {
  _SupabaseCircleSubscription(this.client, this.channel);
  final SupabaseClient client;
  final RealtimeChannel channel;
  bool closed = false;

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true; // Suppress callbacks before waiting for the socket to leave.
    try {
      await client.removeChannel(channel);
    } catch (_) {
      // A disconnected socket may fail to leave. This handle stays invalid.
    }
  }
}
