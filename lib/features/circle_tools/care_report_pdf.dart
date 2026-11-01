import 'dart:math';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:timezone/data/latest_all.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import 'circle_tools_repository.dart';

abstract class CareReportExporter {
  Future<Uint8List> generate(CareReport report);
  Future<bool> share(Uint8List bytes);
}

class PdfCareReportExporter implements CareReportExporter {
  @override
  Future<Uint8List> generate(CareReport report) async {
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    final pdf = pw.Document(
      compress: true,
      title: 'BantayCare care report',
      author: 'BantayCare',
    );
    final text = careReportLines(report);
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: 1000,
        theme: pw.ThemeData.withFont(base: font, bold: font),
        header: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Text(
            'BantayCare | Care report',
            style: const pw.TextStyle(fontSize: 16),
          ),
        ),
        footer: (context) => pw.Text(
          'Page ${context.pageNumber} of ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 9),
        ),
        build: (_) => [
          for (final line in text.expand(_chunks))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(line, style: const pw.TextStyle(fontSize: 10)),
            ),
        ],
      ),
    );
    return pdf.save();
  }

  @override
  Future<bool> share(Uint8List bytes) =>
      Printing.sharePdf(bytes: bytes, filename: reportExportFilename());
}

// Never overwrite a previous export's native share URI across users/circles.
// The filename reveals no patient/account information.
String reportExportFilename() {
  final random = Random.secure();
  final nonce = List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  return 'bantaycare-report-$nonce.pdf';
}

// Keep long free-text notes splittable across PDF pages without truncation or
// cutting UTF-16 surrogate pairs. Each paragraph is bounded for MultiPage.
Iterable<String> _chunks(String text) sync* {
  for (final line in text.split('\n')) {
    final runes = line.runes.toList();
    if (runes.isEmpty) {
      yield '';
      continue;
    }
    for (var start = 0; start < runes.length; start += 500) {
      yield String.fromCharCodes(runes.skip(start).take(500));
    }
  }
}

List<String> careReportLines(CareReport report) {
  zones.initializeTimeZones();
  final location = tz.getLocation(report.timeZone);
  String stamp(DateTime value) =>
      tz.TZDateTime.from(value, location).toIso8601String();
  String person(String id) =>
      report.data.members.where((p) => p.id == id).firstOrNull?.name ??
      report.data.identities.where((p) => p.id == id).firstOrNull?.name ??
      'Former circle member';
  return [
    'Patient: ${report.data.patient.name}',
    'Period: ${report.start} through ${report.end} (inclusive)',
    'Time zone: ${report.timeZone}; timestamps include UTC offsets.',
    'Verified online: ${stamp(report.verifiedAt)}',
    'Names use current member profiles and retained circle labels for former members. Action identities and timestamps are preserved; profile edits do not rewrite historical IDs.',
    'Tasks are selected by scheduled date; handovers by sent date. Statuses are current at verification. Completion/acknowledgment/cancellation times may fall outside the reporting period.',
    'Only saved task occurrences are included. Future repeating occurrences beyond the generation horizon are not predicted.',
    'Exported copies remain outside BantayCare’s control. Share only with intended recipients.',
    'TASK SCHEDULES AND COMPLETIONS (${report.data.tasks.length})',
    if (report.data.tasks.isEmpty) 'No tasks scheduled in this period.',
    for (final task in report.data.tasks) ...[
      '${task.title} | ${task.isComplete
          ? 'Completed'
          : task.scheduledAt.isBefore(report.verifiedAt)
          ? 'Overdue'
          : 'Pending'}${task.isRecurring ? ' | Recurring occurrence' : ''}',
      'Scheduled: ${stamp(task.scheduledAt)} | Assigned: ${task.assignedCaregiverId == null
          ? task.isComplete
                ? 'Unassigned when completed'
                : 'Needs assignment'
          : person(task.assignedCaregiverId!)}',
      if (task.details.isNotEmpty) 'Instructions: ${task.details}',
      if (task.completion case final record?)
        'Completed by ${person(record.caregiverId)} at ${stamp(record.recordedAt)}',
    ],
    'HANDOVER HISTORY (${report.data.handovers.length})',
    if (report.data.handovers.isEmpty) 'No handovers sent in this period.',
    for (final handover in report.data.handovers) ...[
      '${handover.isCanceled
          ? 'Canceled'
          : handover.acknowledgment != null
          ? 'Acknowledged'
          : 'Awaiting acknowledgment'} | ${person(handover.outgoingCaregiverId)} to ${person(handover.incomingCaregiverId)}',
      'Sent: ${stamp(handover.writtenAt)}',
      if (handover.isAwaiting &&
          !report.data.members.any((m) => m.id == handover.incomingCaregiverId))
        'Recipient is no longer a member and cannot acknowledge.',
      'Original note: ${handover.note}',
      if (handover.acknowledgment case final record?)
        'Acknowledged by ${person(record.caregiverId)} at ${stamp(record.recordedAt)}',
      if (handover.cancellation case final record?)
        'Canceled by ${person(record.caregiverId)} at ${stamp(record.recordedAt)} | Reason: ${record.reason}',
      'Original pending-task snapshot (${handover.pendingTaskSnapshot?.length ?? 0}) — unchanged since sending:',
      for (final task in handover.pendingTaskSnapshot ?? []) ...[
        '${task.title} | Scheduled: ${stamp(task.scheduledAt)} | Original assignment: ${task.assignedCaregiverId == null ? 'Needs assignment' : person(task.assignedCaregiverId!)}',
        if (task.details.isNotEmpty) 'Original instructions: ${task.details}',
        'Current task status: ${report.snapshotCurrentTasks[task.id] ?? 'Task deleted'}',
      ],
    ],
  ];
}
