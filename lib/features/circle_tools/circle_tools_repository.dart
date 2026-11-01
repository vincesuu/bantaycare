import '../../shared/models/circle_tools.dart';
import '../../shared/data/cloud_repository.dart';

class CareReport {
  const CareReport({
    required this.circleId,
    required this.start,
    required this.end,
    required this.timeZone,
    required this.verifiedAt,
    required this.data,
    required this.snapshotCurrentTasks,
  });
  final String circleId, start, end, timeZone;
  final DateTime verifiedAt;
  final CircleData data;
  final Map<String, String> snapshotCurrentTasks;
}

abstract class CircleToolsRepository {
  Future<void> saveDisplayName(String name);
  Future<void> savePatientSummary(String circleId, String about);
  Future<String> saveEmergencyContact(
    String circleId, {
    String? id,
    required String name,
    required String relationship,
    required String phone,
  });
  Future<void> deleteEmergencyContact(String circleId, String id);
  Future<ActivityPageData> readActivity(
    String circleId, {
    CareActivity? before,
  });
  Future<CareReport> readReport(
    String circleId,
    String start,
    String end,
    String timeZone,
  );
  Future<void> verifyReportAccess(String circleId);
}
