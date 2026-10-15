import 'dart:async';

import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/models/task_recurrence.dart';

// Fictional, test-only accounts. Production never constructs this backend.
class FakeAuthRepository implements AuthRepository {
  @override
  AuthIdentity? get localIdentity => user;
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
  @override
  Future<String> createRecurringTask(
    String circleId,
    RecurringTaskInput input,
  ) async =>
      throw UnimplementedError('Use a recurrence-aware fake for these tests.');
  @override
  Future<void> stopRecurringTask(String circleId, String recurrenceId) async =>
      throw UnimplementedError('Use a recurrence-aware fake for these tests.');
  FakeCloudRepository({this.userId = 'caregiver', this.role = 'caregiver'});
  final String userId;
  final String role;
  bool joined = false;
  bool inviteUsed = false;
  bool failWrite = false;
  bool failRead = false;
  int readCount = 0;
  int completionCalls = 0;
  int deletionCalls = 0;
  int acknowledgmentCalls = 0;
  int handoverCalls = 0;
  int cancellationCalls = 0;
  int removalCalls = 0;
  int redemptionCalls = 0;
  Completer<CircleData>? pendingRead;
  final subscriptions = <FakeCircleSubscription>[];
  @override
  CircleSubscription watchCircle(
    String circleId, {
    required void Function(CircleUpdate update) onUpdate,
    required void Function(CircleConnection connection) onConnection,
  }) {
    final subscription = FakeCircleSubscription(
      userId: userId,
      circleId: circleId,
      onUpdate: onUpdate,
      onConnection: onConnection,
    );
    subscriptions.add(subscription);
    return subscription;
  }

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
      identities: data.identities,
      recurrences: data.recurrences,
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
  Future<void> deleteTask(String circleId, String id) async {
    deletionCalls++;
    _write();
    if (!joined ||
        circleId != 'circle' ||
        !data.members.any((m) => m.id == userId) ||
        (userId != data.patient.id && role != 'caregiver')) {
      throw const CloudRuleFailure(
        'You do not have access to this care circle.',
      );
    }
    if (!data.tasks.any((t) => t.id == id && !t.isComplete)) {
      throw const CloudRuleFailure(
        'This task is missing or already complete. Refresh your care data.',
      );
    }
    data = CircleData(
      patient: data.patient,
      identities: data.identities,
      recurrences: data.recurrences,
      members: data.members,
      tasks: data.tasks.where((t) => t.id != id).toList(),
      handovers: data.handovers,
    );
  }

  @override
  Future<String> sendHandover(
    String circleId,
    String recipientId,
    String note,
  ) async {
    handoverCalls++;
    _write();
    if (!joined ||
        circleId != 'circle' ||
        role != 'caregiver' ||
        !data.members.any((m) => m.id == userId) ||
        recipientId == userId ||
        !data.members.any(
          (m) => m.id == recipientId && m.role == 'caregiver',
        )) {
      throw const CloudRuleFailure(
        'Choose a different caregiver in this care circle.',
      );
    }
    if (note.trim().isEmpty) {
      throw const CloudRuleFailure('Enter a handover note.');
    }
    final id = 'server-handover-$handoverCalls';
    data = CircleData(
      patient: data.patient,
      identities: data.identities,
      recurrences: data.recurrences,
      members: data.members,
      tasks: data.tasks,
      handovers: [
        Handover(
          id: id,
          outgoingCaregiverId: userId,
          incomingCaregiverId: recipientId,
          note: note.trim(),
          writtenAt: DateTime.utc(2030, 1, 2),
          pendingTaskSnapshot: data.tasks.where((t) => !t.isComplete).toList(),
        ),
        ...data.handovers,
      ],
    );
    return id;
  }

  @override
  Future<void> acknowledge(String circleId, String id) async {
    _write();
    acknowledgmentCalls++;
    final h = data.handovers.firstWhere((h) => h.id == id);
    if (h.incomingCaregiverId != userId || !h.isAwaiting) {
      throw StateError('Recipient only');
    }
    data = CircleData(
      patient: data.patient,
      identities: data.identities,
      recurrences: data.recurrences,
      members: data.members,
      tasks: data.tasks,
      handovers: [
        for (final record in data.handovers)
          if (record.id == id)
            record.acknowledge(
              CareRecord(
                caregiverId: userId,
                recordedAt: DateTime.utc(2030, 1, 2),
              ),
            )
          else
            record,
      ],
    );
  }

  @override
  Future<void> removeCaregiver(String circleId, String caregiverId) async {
    removalCalls++;
    _write();
    if (!joined ||
        circleId != 'circle' ||
        userId != data.patient.id ||
        caregiverId == data.patient.id ||
        !data.members.any((m) => m.id == userId) ||
        !data.members.any(
          (m) => m.id == caregiverId && m.role == 'caregiver',
        )) {
      throw const CloudRuleFailure(
        'Only the patient owner can remove a caregiver member.',
      );
    }
    data = CircleData(
      patient: data.patient,
      identities: [
        ...data.identities,
        ...data.members.where((m) => m.id == caregiverId),
      ],
      members: data.members.where((m) => m.id != caregiverId).toList(),
      tasks: [
        for (final t in data.tasks)
          if (t.assignedCaregiverId == caregiverId && !t.isComplete)
            CareTask(
              id: t.id,
              title: t.title,
              details: t.details,
              scheduledAt: t.scheduledAt,
              assignedCaregiverId: null,
            )
          else
            t,
      ],
      handovers: data.handovers,
    );
  }

  @override
  Future<void> cancelHandover(String circleId, String id, String reason) async {
    cancellationCalls++;
    _write();
    if (!joined ||
        circleId != 'circle' ||
        !data.members.any((m) => m.id == userId)) {
      throw const CloudRuleFailure(
        'You do not have access to this care circle.',
      );
    }
    final h = data.handovers.where((h) => h.id == id).firstOrNull;
    if (h == null || h.outgoingCaregiverId != userId || !h.isAwaiting) {
      throw const CloudRuleFailure(
        'Only the sender can cancel an awaiting handover. It may already be acknowledged or canceled.',
      );
    }
    if (reason.trim().isEmpty) {
      throw const CloudRuleFailure('Enter a cancellation reason.');
    }
    data = CircleData(
      patient: data.patient,
      identities: data.identities,
      recurrences: data.recurrences,
      members: data.members,
      tasks: data.tasks,
      handovers: [
        for (final record in data.handovers)
          if (record.id == id)
            record.cancel(
              HandoverCancellation(
                caregiverId: userId,
                recordedAt: DateTime.utc(2030, 1, 2, 3, 4, 5, 123, 456),
                reason: reason.trim(),
              ),
            )
          else
            record,
      ],
    );
  }
}

class FakeCircleSubscription implements CircleSubscription {
  FakeCircleSubscription({
    required this.userId,
    required this.circleId,
    required this.onUpdate,
    required this.onConnection,
  });
  final String userId;
  final String circleId;
  final void Function(CircleUpdate) onUpdate;
  final void Function(CircleConnection) onConnection;
  bool closed = false;
  int closeCalls = 0;
  @override
  Future<void> close() async {
    closed = true;
    closeCalls++;
  }
}
