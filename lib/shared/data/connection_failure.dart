import 'dart:async';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'connection_failure_stub.dart'
    if (dart.library.io) 'connection_failure_io.dart'
    as platform;

/// Only transport failures qualify for offline access. HTTP/SQL/Auth denials,
/// server errors and malformed responses must never be mistaken for offline.
bool isConnectionFailure(Object error) =>
    error is CloudConnectionFailure ||
    error is TimeoutException ||
    error is ClientException ||
    platform.isSocketFailure(error) ||
    (error is AuthRetryableFetchException && error.statusCode == null);

class CloudConnectionFailure implements Exception {
  const CloudConnectionFailure();
}
