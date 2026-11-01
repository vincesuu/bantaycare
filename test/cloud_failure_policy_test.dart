import 'dart:convert';

import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/data/supabase_care_repository.dart';
import 'package:bantaycare/features/account_deletion/deletion_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Auth extends GoTrueClient {
  _Auth() : super(autoRefreshToken: false);
  @override
  User get currentUser => User(
    id: 'caregiver',
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2030-01-01T00:00:00Z',
  );
}

class _Client extends SupabaseClient {
  _Client(http.Client transport)
    : super(
        'https://example.supabase.co',
        'fictional-public-key',
        httpClient: transport,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
  final testAuth = _Auth();
  @override
  GoTrueClient get auth => testAuth;
}

void main() {
  test(
    'a secondary status failure never masks confirmed care denial',
    () async {
      final client = _Client(
        MockClient(
          (request) async => http.Response(
            jsonEncode({'code': '42501', 'message': 'Access denied'}),
            403,
            headers: {'content-type': 'application/json'},
            request: request,
          ),
        ),
      );
      addTearDown(client.dispose);
      addTearDown(client.testAuth.dispose);
      final repository = SupabaseCareRepository(
        client,
        'caregiver',
        onAccessDenied: () async => throw const CloudConnectionFailure(),
      );
      await expectLater(
        repository.readCircle('circle'),
        throwsA(isA<CloudAccessFailure>()),
      );
    },
  );

  for (final code in ['PGRST301', 'PGRST302', 'PGRST303', '42501']) {
    test('deletion status maps $code to confirmed access denial', () async {
      final client = _Client(
        MockClient(
          (request) async => http.Response(
            jsonEncode({'code': code, 'message': 'Access denied'}),
            401,
            headers: {'content-type': 'application/json'},
            request: request,
          ),
        ),
      );
      addTearDown(client.dispose);
      addTearDown(client.testAuth.dispose);
      await expectLater(
        SupabaseDeletionRepository(client).status('caregiver'),
        throwsA(isA<CloudAccessFailure>()),
      );
    });
  }

  test('missing own profile is denial rather than offline fallback', () async {
    final client = _Client(
      MockClient(
        (request) async => http.Response(
          jsonEncode({'code': 'PGRST116', 'message': 'No profile'}),
          406,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      ),
    );
    addTearDown(client.dispose);
    addTearDown(client.testAuth.dispose);
    await expectLater(
      SupabaseCareRepository(client, 'caregiver').profile(),
      throwsA(
        isA<CloudAccessFailure>().having(
          (e) => e.authentication,
          'authentication',
          true,
        ),
      ),
    );
  });
  Future<void> check(String code, int status, Matcher matcher) async {
    final client = _Client(
      MockClient(
        (request) async => http.Response(
          jsonEncode({'code': code, 'message': 'Test response'}),
          status,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      ),
    );
    final repository = SupabaseCareRepository(client, 'caregiver');
    try {
      await expectLater(repository.readCircle('circle'), throwsA(matcher));
      await expectLater(repository.profile(), throwsA(matcher));
      await expectLater(repository.circles(), throwsA(matcher));
    } finally {
      await client.dispose();
      client.testAuth.dispose();
    }
  }

  test(
    'RPC and table reads map confirmed membership denial to access failure',
    () async {
      await check(
        '42501',
        403,
        isA<CloudAccessFailure>().having(
          (e) => e.authentication,
          'authentication',
          false,
        ),
      );
    },
  );
  test(
    'RPC and table reads map expired JWT responses to authentication denial',
    () async {
      await check(
        'PGRST301',
        401,
        isA<CloudAccessFailure>().having(
          (e) => e.authentication,
          'authentication',
          true,
        ),
      );
    },
  );
  test(
    'validation and server responses cannot qualify for offline fallback',
    () async {
      await check(
        'P0001',
        400,
        isA<CloudRuleFailure>().having(
          (e) => isConnectionFailure(e),
          'transport',
          false,
        ),
      );
      await check(
        'XX000',
        500,
        isA<PostgrestException>().having(
          (e) => isConnectionFailure(e),
          'transport',
          false,
        ),
      );
    },
  );
  test(
    'real HTTP transport failure remains distinguishable from SQL denial',
    () async {
      final client = _Client(
        MockClient(
          (_) async => throw http.ClientException('Test network unavailable'),
        ),
      );
      try {
        await expectLater(
          SupabaseCareRepository(client, 'caregiver').readCircle('circle'),
          throwsA(predicate<Object>(isConnectionFailure)),
        );
      } finally {
        await client.dispose();
        client.testAuth.dispose();
      }
    },
  );
}
