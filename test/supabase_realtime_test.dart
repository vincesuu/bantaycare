import 'dart:async';

import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/supabase_care_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// These spies exercise the installed Dart adapter without opening a socket.
void main() {
  late _Client client;
  setUp(() => client = _Client());
  tearDown(() async {
    await client.dispose();
    client.testAuth.dispose();
  });

  test(
    'only active-circle INSERT/UPDATE signals for the bound user are accepted',
    () async {
      final updates = <CircleUpdate>[];
      final repository = SupabaseCareRepository(client, 'caregiver');
      final watch = repository.watchCircle(
        'circle',
        onUpdate: updates.add,
        onConnection: (_) {},
      );
      final channel = client.channels.single;
      expect(channel.events, [
        PostgresChangeEvent.insert,
        PostgresChangeEvent.update,
      ]);
      expect(channel.schema, 'public');
      expect(channel.table, 'care_circle_updates');
      expect(channel.filters.map((filter) => filter.toString()), [
        'circle_id=eq.circle',
        'circle_id=eq.circle',
      ]);
      channel.emit(circleId: 'other-circle');
      channel.emit(userId: 'another-user');
      expect(updates, isEmpty);
      channel.emit();
      channel.emit(member: false);
      expect(updates.map((update) => update.circleId), ['circle', 'circle']);
      expect(updates.map((update) => update.membershipRevoked), [false, true]);
      await watch.close();
    },
  );

  test('SDK reconnect statuses are mapped and close suppresses callbacks before leave finishes', () async {
    final updates = <CircleUpdate>[];
    final connections = <CircleConnection>[];
    final watch = SupabaseCareRepository(client, 'caregiver').watchCircle(
      'circle',
      onUpdate: updates.add,
      onConnection: connections.add,
    );
    final channel = client.channels.single;
    for (final status in [
      RealtimeSubscribeStatus.subscribed,
      RealtimeSubscribeStatus.channelError,
      RealtimeSubscribeStatus.timedOut,
      RealtimeSubscribeStatus.closed,
      RealtimeSubscribeStatus.subscribed,
    ]) {
      channel.status!(status, null);
    }
    expect(connections, [
      CircleConnection.connected,
      CircleConnection.disconnected,
      CircleConnection.disconnected,
      CircleConnection.disconnected,
      CircleConnection.connected,
    ]);
    channel.system!({'extension': 'postgres_changes', 'status': 'ok'});
    expect(connections.last, CircleConnection.connected);
    client.leave = Completer<String>();
    final closing = watch.close();
    channel.emit();
    channel.status!(RealtimeSubscribeStatus.subscribed, null);
    expect(updates, isEmpty);
    channel.system!({'extension': 'postgres_changes', 'status': 'ok'});
    expect(connections, hasLength(6));
    await watch.close();
    expect(client.removed, [channel]);
    client.leave!.complete('ok');
    await closing;
  });

  test(
    'an account change prevents old callbacks and rejects old subscriptions',
    () async {
      final oldUpdates = <CircleUpdate>[];
      final oldRepository = SupabaseCareRepository(client, 'caregiver');
      final oldWatch = oldRepository.watchCircle(
        'circle',
        onUpdate: oldUpdates.add,
        onConnection: (_) {},
      );
      client.testAuth.userId = 'recipient';
      client.channels.single.emit();
      expect(oldUpdates, isEmpty);
      expect(
        () => oldRepository.watchCircle(
          'circle',
          onUpdate: (_) {},
          onConnection: (_) {},
        ),
        throwsA(isA<CloudAccessFailure>()),
      );
      final newUpdates = <CircleUpdate>[];
      final newWatch = SupabaseCareRepository(
        client,
        'recipient',
      ).watchCircle('circle', onUpdate: newUpdates.add, onConnection: (_) {});
      client.channels.last.emit(userId: 'recipient');
      expect(newUpdates, hasLength(1));
      await oldWatch.close();
      await newWatch.close();
    },
  );

  test('failed subscribe cleans up and repository replacement uses a unique channel', () async {
    client.failSubscribe = true;
    expect(
      () => SupabaseCareRepository(
        client,
        'caregiver',
      ).watchCircle('circle', onUpdate: (_) {}, onConnection: (_) {}),
      throwsStateError,
    );
    expect(client.removed, [client.channels.single]);
    client.failSubscribe = false;
    final watch = SupabaseCareRepository(
      client,
      'caregiver',
    ).watchCircle('circle', onUpdate: (_) {}, onConnection: (_) {});
    expect(
      client.channels.map((channel) => channel.name).toSet(),
      hasLength(2),
    );
    await watch.close();
  });
}

class _Auth extends GoTrueClient {
  _Auth() : super(autoRefreshToken: false);
  String? userId = 'caregiver';
  @override
  User? get currentUser => userId == null
      ? null
      : User(
          id: userId!,
          appMetadata: const {},
          userMetadata: const {},
          aud: 'authenticated',
          createdAt: '2026-10-11T00:00:00Z',
        );
}

class _Client extends SupabaseClient {
  _Client()
    : super(
        'https://example.supabase.co',
        'test-public-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
  final testAuth = _Auth();
  final channels = <_Channel>[];
  final removed = <RealtimeChannel>[];
  Completer<String>? leave;
  bool failSubscribe = false;
  @override
  GoTrueClient get auth => testAuth;
  @override
  RealtimeChannel channel(
    String name, {
    RealtimeChannelConfig opts = const RealtimeChannelConfig(),
  }) {
    final channel = _Channel(name, realtime, failSubscribe);
    channels.add(channel);
    return channel;
  }

  @override
  Future<String> removeChannel(RealtimeChannel channel) async {
    removed.add(channel);
    if (leave != null) return leave!.future;
    return 'ok';
  }
}

class _Channel extends RealtimeChannel {
  _Channel(this.name, RealtimeClient socket, this.failSubscribe)
    : super(name, socket);
  final String name;
  final bool failSubscribe;
  String? schema;
  String? table;
  final events = <PostgresChangeEvent>[];
  final filters = <PostgresChangeFilter>[];
  void Function(PostgresChangePayload)? change;
  void Function(RealtimeSubscribeStatus, Object?)? status;
  void Function(dynamic)? system;
  @override
  RealtimeChannel onSystemEvents(void Function(dynamic payload) callback) {
    system = callback;
    return this;
  }

  @override
  RealtimeChannel onPostgresChanges({
    required PostgresChangeEvent event,
    String? schema,
    String? table,
    PostgresChangeFilter? filter,
    List<PostgresChangeFilter>? filters,
    List<String>? select,
    required void Function(PostgresChangePayload payload) callback,
  }) {
    this.schema = schema;
    this.table = table;
    events.add(event);
    if (filter != null) this.filters.add(filter);
    change = callback;
    return this;
  }

  @override
  RealtimeChannel subscribe([
    void Function(RealtimeSubscribeStatus, Object?)? callback,
    Duration? timeout,
  ]) {
    if (failSubscribe) throw StateError('Socket unavailable');
    status = callback;
    return this;
  }

  void emit({
    String circleId = 'circle',
    String userId = 'caregiver',
    bool member = true,
  }) => change!(
    PostgresChangePayload(
      schema: 'public',
      table: 'care_circle_updates',
      commitTimestamp: DateTime.utc(2030),
      eventType: PostgresChangeEvent.update,
      newRecord: {
        'circle_id': circleId,
        'user_id': userId,
        'is_member': member,
      },
      oldRecord: const {},
      errors: null,
    ),
  );
}
