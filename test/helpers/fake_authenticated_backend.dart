import 'dart:async';

import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/models/care_models.dart';

// Fictional, test-only accounts. Production never constructs this backend.
class FakeAuthRepository implements AuthRepository {
  final events = StreamController<AuthNotice>.broadcast(sync: true);
  AuthIdentity? user;
  Object? failure;
  Completer<AuthIdentity?>? restoration;
  int signupCalls = 0;
  int resetCalls = 0;
  int resendCalls = 0;
  String? registeredName;
  String? registeredRole;
  String? updatedPassword;
  @override
  Stream<AuthNotice> get changes => events.stream;
  void emit(AuthIdentity? value, {bool recovery = false}) {
    user = value;
    events.add(AuthNotice(value, recovery: recovery));
  }

  void _check() {
    if (failure != null) throw failure!;
  }

  @override
  Future<AuthIdentity?> restore() async {
    _check();
    return restoration == null ? user : await restoration!.future;
  }

  @override
  Future<AuthIdentity> login(String email, String password) async {
    _check();
    user = AuthIdentity('caregiver', email);
    return user!;
  }

  @override
  Future<AuthIdentity?> signup(
    String email,
    String password,
    String name,
    String role,
  ) async {
    _check();
    signupCalls++;
    registeredName = name;
    registeredRole = role;
    return null;
  }

  @override
  Future<void> resetPassword(String email) async {
    _check();
    resetCalls++;
  }

  @override
  Future<void> resendConfirmation(String email) async {
    _check();
    resendCalls++;
  }

  @override
  Future<void> updatePassword(String password) async {
    _check();
    updatedPassword = password;
  }

  @override
  Future<void> logout() async {
    _check();
    emit(null);
  }
}

class FakeCloudRepository implements CloudRepository {
  FakeCloudRepository({this.userId = 'caregiver', this.role = 'caregiver'});
  final String userId;
  final String role;
  bool joined = false;
  bool inviteUsed = false;
  bool failWrite = false;
  bool failRead = false;
  int readCount = 0;
  int completionCalls = 0;
  int acknowledgmentCalls = 0;
  int redemptionCalls = 0;
  Completer<CircleData>? pendingRead;
  CircleData data = CircleData(
    patient: const Patient(id: 'patient', name: 'Test Patient', about: ''),
    members: const [
      Caregiver(id: 'patient', name: 'Test Patient', role: 'patient'),
      Caregiver(id: 'caregiver', name: 'Test Caregiver', role: 'caregiver'),
      Caregiver(id: 'recipient', name: 'Test Recipient', role: 'caregiver'),
    ],
    tasks: [
      CareTask(
        id: 'task',
        title: 'A care task',
        details: 'Original instructions',
        scheduledAt: DateTime(2030, 1, 2, 9),
        assignedCaregiverId: 'recipient',
      ),
    ],
    handovers: [
      Handover(
        id: 'handover',
        outgoingCaregiverId: 'caregiver',
        incomingCaregiverId: 'recipient',
        note: 'Review care',
        writtenAt: DateTime(2030),
        pendingTaskSnapshot: [
          CareTask(
            id: 'task',
            title: 'Original task',
            details: 'Original instructions',
            scheduledAt: DateTime(2030, 1, 2, 9),
            assignedCaregiverId: 'recipient',
          ),
        ],
      ),
    ],
  );
  @override
  Future<AccountProfile> profile() async =>
      AccountProfile(id: userId, name: 'Test $userId', role: role);
  @override
  Future<List<CircleSummary>> circles() async => joined
      ? [const CircleSummary(id: 'circle', patientName: 'Test Patient')]
      : [];
  @override
  Future<String> createCircle(String about) async {
    if (role != 'patient') throw StateError('Patient only');
    joined = true;
    return 'circle';
  }

  @override
  Future<String> redeemInvite(String code) async {
    redemptionCalls++;
    if (code != '0123456789abcdef0123456789abcdef' || inviteUsed) {
      throw StateError('Invalid invite');
    }
    inviteUsed = true;
    joined = true;
    return 'circle';
  }

  @override
  Future<CircleInvite> createInvite(String circleId) async =>
      CircleInvite('0123456789abcdef0123456789abcdef', DateTime(2030));
  @override
  Future<CircleData> readCircle(String circleId) async {
    readCount++;
    if (failRead || !joined || circleId != 'circle') {
      throw StateError('Access unavailable');
    }
    return pendingRead == null ? data : await pendingRead!.future;
  }

  void _write() {
    if (failWrite) throw StateError('Connection failed');
  }

  @override
  Future<String> saveTask(
    String circleId, {
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  }) async {
    _write();
    return id ?? 'new-task';
  }

  @override
  Future<void> completeTask(String circleId, String id) async {
    _write();
    completionCalls++;
    data = CircleData(
      patient: data.patient,
      members: data.members,
      tasks: [
        for (final t in data.tasks)
          if (t.id == id)
            t.complete(
              CareRecord(
                caregiverId: userId,
                recordedAt: DateTime.utc(2030, 1, 2),
              ),
            )
          else
            t,
      ],
      handovers: data.handovers,
    );
  }

  @override
  Future<void> sendHandover(
    String circleId,
    String recipientId,
    String note,
  ) async {
    _write();
  }

  @override
  Future<void> acknowledge(String circleId, String id) async {
    _write();
    acknowledgmentCalls++;
    final h = data.handovers.firstWhere((h) => h.id == id);
    if (h.incomingCaregiverId != userId || h.acknowledgment != null) {
      throw StateError('Recipient only');
    }
    data = CircleData(
      patient: data.patient,
      members: data.members,
      tasks: data.tasks,
      handovers: [
        h.acknowledge(
          CareRecord(caregiverId: userId, recordedAt: DateTime.utc(2030, 1, 2)),
        ),
      ],
    );
  }
}
