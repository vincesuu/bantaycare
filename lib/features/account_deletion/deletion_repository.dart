import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../shared/data/cloud_repository.dart';

class DeletionStatus {
  const DeletionStatus({
    required this.state,
    this.role,
    this.requestedAt,
    this.deadline,
    this.serverNow,
    this.canCancel = false,
    this.retryPending = false,
  });
  final String state;
  final String? role;
  final DateTime? requestedAt;
  final DateTime? deadline;
  final DateTime? serverNow;
  final bool canCancel;
  final bool retryPending;
  bool get restricted => !['active', 'canceled'].contains(state);
  factory DeletionStatus.fromJson(Map<String, dynamic> json) {
    final state = json['status'] as String;
    if (![
      'active',
      'canceled',
      'pending',
      'finalizing',
      'completed',
    ].contains(state)) {
      throw const FormatException('Unknown deletion status.');
    }
    DateTime? date(String key) =>
        json[key] == null ? null : DateTime.parse(json[key]);
    return DeletionStatus(
      state: state,
      role: json['role'],
      requestedAt: date('requested_at'),
      deadline: date('delete_after'),
      serverNow: date('server_now'),
      canCancel: json['can_cancel'] == true,
      retryPending: json['retry_pending'] == true,
    );
  }
}

abstract class DeletionRepository {
  bool get supported;
  Future<DeletionStatus> status(String userId);
  Future<DeletionStatus> request(
    String userId,
    String password,
    String confirmation,
  );
  Future<DeletionStatus> cancel(String userId);

  /// true restricts immediately; null/false causes an authoritative recheck.
  Stream<bool?> watch(String userId);
}

class NoDeletionRepository implements DeletionRepository {
  const NoDeletionRepository();
  @override
  bool get supported => false;
  @override
  Future<DeletionStatus> status(String userId) async =>
      const DeletionStatus(state: 'active');
  @override
  Future<DeletionStatus> request(
    String userId,
    String password,
    String confirmation,
  ) => throw UnsupportedError('Unavailable');
  @override
  Future<DeletionStatus> cancel(String userId) =>
      throw UnsupportedError('Unavailable');
  @override
  Stream<bool?> watch(String userId) => const Stream.empty();
}

class SupabaseDeletionRepository implements DeletionRepository {
  SupabaseDeletionRepository(this.client);
  final SupabaseClient client;
  static int _watchId = 0;
  @override
  bool get supported => true;
  void _identity(String user) {
    if (client.auth.currentUser?.id != user) {
      throw const CloudAccessFailure(
        'Your account changed. Sign in again.',
        authentication: true,
      );
    }
  }

  Future<DeletionStatus> _run(
    String user,
    Future<dynamic> Function() work,
  ) async {
    _identity(user);
    try {
      final value = await work();
      _identity(user);
      return DeletionStatus.fromJson(Map<String, dynamic>.from(value));
    } on PostgrestException catch (e) {
      if (['PGRST202', '42883'].contains(e.code)) {
        throw const CloudRuleFailure(
          'Account deletion setup is incomplete. Contact the app administrator and retry after setup.',
        );
      }
      if (e.code == '42501') throw CloudAccessFailure(e.message);
      if (['PGRST301', 'PGRST302', 'PGRST303', '401', '403'].contains(e.code)) {
        throw const CloudAccessFailure(
          'Your session is no longer authorized. Sign in online again.',
          authentication: true,
        );
      }
      if (e.code == 'P0001') throw CloudRuleFailure(e.message);
      rethrow;
    } on AuthException catch (e) {
      if (['400', '401', '403'].contains(e.statusCode)) {
        throw const CloudAccessFailure(
          'Your session is no longer authorized. Sign in online again.',
          authentication: true,
        );
      }
      rethrow;
    } on FunctionException catch (e) {
      final message = e.details is Map ? e.details['message'] : null;
      throw CloudRuleFailure(
        message is String
            ? message
            : 'Deletion was not confirmed. Check status before retrying.',
      );
    }
  }

  @override
  Future<DeletionStatus> status(String userId) =>
      _run(userId, () async => await client.rpc('get_account_deletion_status'));
  @override
  Future<DeletionStatus> request(
    String userId,
    String password,
    String confirmation,
  ) => _run(
    userId,
    () async => (await client.functions.invoke(
      'account-deletion',
      body: {'password': password, 'confirmation': confirmation},
    )).data,
  );
  @override
  Future<DeletionStatus> cancel(String userId) =>
      _run(userId, () async => await client.rpc('cancel_account_deletion'));
  @override
  Stream<bool?> watch(String userId) {
    late StreamController<bool?> events;
    RealtimeChannel? channel;
    events = StreamController<bool?>(
      onListen: () {
        channel = client.channel('account-status:$userId:${++_watchId}');
        void changed(PostgresChangePayload payload) {
          if (!events.isClosed &&
              client.auth.currentUser?.id == userId &&
              payload.newRecord['user_id'] == userId) {
            events.add(payload.newRecord['restricted'] == true);
          }
        }

        for (final event in [
          PostgresChangeEvent.insert,
          PostgresChangeEvent.update,
        ]) {
          channel!.onPostgresChanges(
            event: event,
            schema: 'public',
            table: 'account_status_updates',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: changed,
          );
        }
        channel!.subscribe((status, _) {
          if (!events.isClosed &&
              status == RealtimeSubscribeStatus.subscribed) {
            events.add(null);
          }
        });
      },
      onCancel: () async {
        if (channel != null) await client.removeChannel(channel!);
      },
    );
    return events.stream;
  }
}
