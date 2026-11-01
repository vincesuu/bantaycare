import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/supabase_care_repository.dart';
import 'package:bantaycare/shared/models/circle_tools.dart';
import 'package:bantaycare/features/circle_tools/circle_tools_access.dart';

class _Auth extends GoTrueClient {
  _Auth() : super(autoRefreshToken: false);
  @override
  User get currentUser => User(
    id: 'patient',
    aud: 'authenticated',
    appMetadata: {},
    userMetadata: {},
    createdAt: '2030-01-01T00:00:00Z',
  );
}

class _Client extends SupabaseClient {
  _Client(http.Client transport)
    : super(
        'https://example.supabase.co',
        'test-public-placeholder',
        httpClient: transport,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
  final testAuth = _Auth();
  @override
  GoTrueClient get auth => testAuth;
}

void main() {
  test(
    'missing migration is explained separately from a connectivity failure',
    () {
      expect(
        circleToolsError(
          const PostgrestException(
            message: 'Missing function',
            code: 'PGRST202',
          ),
        ),
        contains('migration 010'),
      );
    },
  );
  test('profile RPC sends only a display name, never a role or arbitrary account ID', () async {
    late http.Request sent;
    final client = _Client(
      MockClient((request) async {
        sent = request;
        return http.Response(
          'null',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    addTearDown(client.testAuth.dispose);
    await SupabaseCareRepository(
      client,
      'patient',
    ).saveDisplayName('  New Name  ');
    expect(sent.url.path, endsWith('/save_display_name'));
    expect(jsonDecode(sent.body), {'p_name': 'New Name'});
  });
  test('activity cursor retains microseconds and large opaque IDs in real HTTP parameters', () async {
    late Map<String, dynamic> params;
    final client = _Client(
      MockClient((request) async {
        params = jsonDecode(request.body);
        return http.Response(
          '{"events":[],"page_size":20}',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    addTearDown(client.testAuth.dispose);
    const cursor = CareActivity(
      id: '9007199254740993',
      timestamp: '2030-01-01T00:00:00.123456+00:00',
      kind: 'task_deleted',
      actorName: 'Owner',
      entityId: 'task',
    );
    await SupabaseCareRepository(
      client,
      'patient',
    ).readActivity('circle', before: cursor);
    expect(params['p_circle_id'], 'circle');
    expect(params['p_before_at'], cursor.timestamp);
    expect(params['p_before_id'], cursor.id);
  });
  test(
    'real report adapter rejects data for another circle or patient',
    () async {
      final document = {
        'circle': {'id': 'foreign', 'patient_id': 'another-patient'},
      };
      final client = _Client(
        MockClient(
          (request) async => http.Response(
            jsonEncode({'data': document}),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      addTearDown(client.dispose);
      addTearDown(client.testAuth.dispose);
      await expectLater(
        SupabaseCareRepository(
          client,
          'patient',
        ).readReport('circle', '2030-01-01', '2030-01-02', 'UTC'),
        throwsA(isA<CloudAccessFailure>()),
      );
    },
  );
}
