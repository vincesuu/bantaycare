import 'dart:async';

import 'package:bantaycare/features/circle_tools/circle_tools_repository.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/models/circle_tools.dart';

import 'fake_authenticated_backend.dart';

class FakeCircleToolsRepository extends FakeCloudRepository
    implements CircleToolsRepository {
  FakeCircleToolsRepository({
    super.userId = 'patient',
    super.role = 'patient',
  }) {
    joined = true;
    data = copy(identities: data.members.toList());
  }
  Object? toolsFailure;
  Object? readFailure;
  String? reportCircleOverride;
  bool denyVerification = false;
  int nameWrites = 0,
      summaryWrites = 0,
      contactWrites = 0,
      activityReads = 0,
      reportReads = 0,
      verifications = 0;
  CareActivity? cursor;
  Completer<ActivityPageData>? delayedActivity;
  Completer<CareReport>? delayedReport;
  final events = <CareActivity>[
    for (var i = 3; i > 0; i--)
      CareActivity(
        id: '$i',
        timestamp: '2030-01-02T01:00:00.12345${i}Z',
        kind: i == 3 ? 'task_deleted' : 'task_created',
        actorName: 'Test Caregiver',
        entityId: 'task-$i',
        title: 'Activity $i',
      ),
  ];
  CircleData copy({
    Patient? patient,
    List<Caregiver>? members,
    List<Caregiver>? identities,
    List<EmergencyContact>? contacts,
  }) => CircleData(
    patient: patient ?? data.patient,
    members: members ?? data.members,
    identities: identities ?? data.identities,
    tasks: data.tasks,
    recurrences: data.recurrences,
    handovers: data.handovers,
    contacts: contacts ?? data.contacts,
  );
  void check() {
    if (toolsFailure != null) throw toolsFailure!;
  }

  @override
  Future<CircleData> readCircle(String circleId) {
    if (readFailure != null) throw readFailure!;
    return super.readCircle(circleId);
  }

  void owner() {
    check();
    if (role != 'patient') {
      throw const CloudAccessFailure('Patient owner required.');
    }
  }

  @override
  Future<AccountProfile> profile() async => AccountProfile(
    id: userId,
    name: data.members.firstWhere((m) => m.id == userId).name,
    role: role,
  );
  @override
  Future<void> saveDisplayName(String name) async {
    check();
    nameWrites++;
    data = copy(
      members: [
        for (final member in data.members)
          member.id == userId
              ? Caregiver(id: member.id, name: name.trim(), role: member.role)
              : member,
      ],
      patient: role == 'patient'
          ? Patient(
              id: data.patient.id,
              name: name.trim(),
              about: data.patient.about,
            )
          : null,
    );
  }

  @override
  Future<void> savePatientSummary(String circleId, String about) async {
    owner();
    summaryWrites++;
    data = copy(
      patient: Patient(
        id: data.patient.id,
        name: data.patient.name,
        about: about.trim(),
      ),
    );
  }

  @override
  Future<String> saveEmergencyContact(
    String circleId, {
    String? id,
    required String name,
    required String relationship,
    required String phone,
  }) async {
    owner();
    contactWrites++;
    final value = EmergencyContact(
      id: id ?? 'contact-$contactWrites',
      name: name.trim(),
      relationship: relationship.trim(),
      phone: phone.trim(),
    );
    data = copy(
      contacts: [...data.contacts.where((c) => c.id != value.id), value],
    );
    return value.id;
  }

  @override
  Future<void> deleteEmergencyContact(String circleId, String id) async {
    owner();
    contactWrites++;
    data = copy(contacts: data.contacts.where((c) => c.id != id).toList());
  }

  @override
  Future<ActivityPageData> readActivity(
    String circleId, {
    CareActivity? before,
  }) async {
    check();
    activityReads++;
    cursor = before;
    if (delayedActivity != null) return delayedActivity!.future;
    return before == null
        ? ActivityPageData(events.take(2).toList(), events.length > 2)
        : ActivityPageData(events.skip(2).toList(), false);
  }

  @override
  Future<CareReport> readReport(
    String circleId,
    String start,
    String end,
    String timeZone,
  ) async {
    owner();
    reportReads++;
    if (delayedReport != null) return delayedReport!.future;
    return report(
      circleId: reportCircleOverride ?? circleId,
      start: start,
      end: end,
      timeZone: timeZone,
    );
  }

  CareReport report({
    String circleId = 'circle',
    String start = '2030-01-01',
    String end = '2030-01-02',
    String timeZone = 'Asia/Manila',
  }) => CareReport(
    circleId: circleId,
    start: start,
    end: end,
    timeZone: timeZone,
    verifiedAt: DateTime.utc(2030, 1, 2),
    data: data,
    snapshotCurrentTasks: const {},
  );
  @override
  Future<void> verifyReportAccess(String circleId) async {
    owner();
    verifications++;
    if (denyVerification) throw const CloudAccessFailure('Access revoked.');
  }
}
