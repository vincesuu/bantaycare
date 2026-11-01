import '../../shared/data/cloud_repository.dart';
import '../../shared/data/connection_failure.dart';
import '../../shared/state/cloud_care_session.dart';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'circle_tools_repository.dart';

class CircleToolsAccess {
  const CircleToolsAccess({required this.session, required this.repository});
  final CloudCareSession session;
  final CircleToolsRepository repository;
  bool get isOwner =>
      session.isLoaded && session.activeCaregiver.id == session.patient.id;
  bool get online => session.isLoaded && !session.isReadOnly;
  Future<T> run<T>(Future<T> Function() work) async {
    if (!online) {
      throw const CloudRuleFailure(
        'Connect and refresh care data before continuing. No offline actions are queued.',
      );
    }
    try {
      final result = await work().timeout(const Duration(seconds: 20));
      if (!session.isLoaded) {
        throw const CloudRuleFailure(
          'Care access changed. Return to your care circles.',
        );
      }
      return result;
    } on CloudAccessFailure catch (error) {
      await session.rejectAccess(error);
      rethrow;
    } catch (error) {
      if (isConnectionFailure(error)) session.reverify();
      rethrow;
    }
  }
}

String circleToolsError(Object error) {
  if (error is CloudRuleFailure) return error.message;
  if (error is PostgrestException &&
      ['PGRST202', '42883', '42P01'].contains(error.code)) {
    return 'These care-circle tools need migration 010. Ask the app administrator to complete setup, then refresh.';
  }
  return 'The request could not be confirmed. Check your connection and refresh before retrying.';
}
