import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:printing/printing.dart';
import 'package:timezone/data/latest_all.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import '../../shared/models/task_recurrence.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_field_hints.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import 'care_report_pdf.dart';
import 'circle_tools_access.dart';

class CareReportPage extends StatefulWidget {
  const CareReportPage({
    super.key,
    required this.access,
    this.exporter,
    this.showPdfPreview = true,
  });
  final CircleToolsAccess access;
  final CareReportExporter? exporter;
  final bool showPdfPreview;
  @override
  State<CareReportPage> createState() => _CareReportPageState();
}

class _CareReportPageState extends State<CareReportPage> {
  final _form = GlobalKey<FormState>();
  final _zone = TextEditingController(text: 'UTC');
  late final DateTime _today = widget.access.session.date;
  late DateTime _end = DateTime(_today.year, _today.month, _today.day);
  late DateTime _start = DateTime(_end.year, _end.month, _end.day - 6);
  late final _exporter = widget.exporter ?? PdfCareReportExporter();
  Uint8List? _bytes;
  bool _busy = false;
  String? _error;
  int _epoch = 0, _revision = 0;
  @override
  void initState() {
    super.initState();
    zones.initializeTimeZones();
    _revision = widget.access.session.syncRevision;
    widget.access.session.addListener(_changed);
    _getZone();
  }

  Future<void> _getZone() async {
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      if (mounted && _zone.text == 'UTC' && !_busy && _bytes == null) {
        setState(() => _zone.text = local.identifier);
      }
    } catch (_) {
      /* Explicit visible UTC remains editable. */
    }
  }

  void _changed() {
    if (!widget.access.online ||
        _revision != widget.access.session.syncRevision) {
      _revision = widget.access.session.syncRevision;
      _epoch++;
      _bytes = null;
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _pick(bool start) async {
    final date = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
    );
    if (!mounted || date == null) return;
    setState(() {
      if (start) {
        _start = date;
      } else {
        _end = date;
      }
      _bytes = null;
      _epoch++;
    });
  }

  Future<void> _generate({bool export = false}) async {
    if (_busy || !_form.currentState!.validate() || !widget.access.online) {
      return;
    }
    if (_end.isBefore(_start) ||
        DateTime.utc(_end.year, _end.month, _end.day)
                .difference(DateTime.utc(_start.year, _start.month, _start.day))
                .inDays >
            365) {
      setState(
        () => _error = 'Choose a reporting period of 1-366 calendar days.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    final epoch = ++_epoch;
    setState(() {
      _busy = true;
      _error = null;
      _bytes = null;
    });
    try {
      final report = await widget.access.run(
        () => widget.access.repository.readReport(
          widget.access.session.circleId,
          scheduleDate(_start),
          scheduleDate(_end),
          _zone.text.trim(),
        ),
      );
      if (!mounted || epoch != _epoch || !widget.access.online) return;
      if (report.circleId != widget.access.session.circleId ||
          report.data.patient.id != widget.access.session.activeCaregiver.id) {
        throw StateError('Report scope mismatch');
      }
      final bytes = await _exporter
          .generate(report)
          .timeout(const Duration(seconds: 60));
      if (!mounted || epoch != _epoch || !widget.access.online) return;
      // Verify again after PDF generation; never hand an old cached preview to
      // the OS without an online owner/membership/suspension check.
      await widget.access.run(
        () => widget.access.repository.verifyReportAccess(
          widget.access.session.circleId,
        ),
      );
      if (!mounted || epoch != _epoch || !widget.access.online) return;
      if (export) {
        final shared = await _exporter.share(bytes);
        if (!mounted || epoch != _epoch) return;
        if (!shared) throw StateError('Export unavailable');
      }
      setState(() => _bytes = bytes);
    } catch (error) {
      if (mounted && epoch == _epoch) {
        setState(() => _error = circleToolsError(error));
      }
    } finally {
      if (mounted && epoch == _epoch) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _epoch++;
    widget.access.session.removeListener(_changed);
    _zone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.access.session;
    if (!session.isLoaded) return CareUnavailablePage(session: session);
    return Scaffold(
      appBar: AppBar(title: const Text('Care report')),
      body: SafeArea(
        child: CarePage(
          sheet: true,
          children: [
            const CarePageHeader(
              title: 'Care report',
              subtitle: 'Schedule, completion and handover history.',
            ),
            const SizedBox(height: 20),
            const Text(
              'Only the patient owner can preview/export reports. Each action requires fresh online verification. Exported files remain outside the app’s control and cannot be recalled after sharing.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Tasks are filtered by scheduled date; handovers by sent date. Dates are inclusive in the selected time zone. Current statuses and original snapshots are labeled separately.',
            ),
            if (!widget.access.online)
              const Text('Connect and refresh care data to preview or export.'),
            const SizedBox(height: 16),
            Form(
              key: _form,
              child: Column(
                children: [
                  ListTile(
                    title: const Text('Start date'),
                    subtitle: Text(scheduleDate(_start)),
                    trailing: const Icon(Icons.calendar_today_outlined),
                    onTap: _busy ? null : () => _pick(true),
                  ),
                  ListTile(
                    title: const Text('End date'),
                    subtitle: Text(scheduleDate(_end)),
                    trailing: const Icon(Icons.calendar_today_outlined),
                    onTap: _busy ? null : () => _pick(false),
                  ),
                  TextFormField(
                    key: const ValueKey('report-zone'),
                    controller: _zone,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _generate(),
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Reporting time zone',
                      hintText: CareFieldHints.timeZone,
                      helperText: 'For example, Asia/Manila or UTC',
                    ),
                    onChanged: (_) => setState(() {
                      _bytes = null;
                      _epoch++;
                    }),
                    validator: (v) {
                      try {
                        tz.getLocation(v!.trim());
                        return null;
                      } catch (_) {
                        return 'Enter a valid time zone.';
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (_busy)
              const CareLoading('Verifying access and preparing your PDF…'),
            if (_error != null) CareFeedback(_error!),
            FilledButton(
              key: const ValueKey('preview-report'),
              onPressed:
                  _busy || !widget.access.online || !widget.access.isOwner
                  ? null
                  : () => _generate(),
              child: const Text('Preview PDF'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('export-report'),
              onPressed:
                  _busy || !widget.access.online || !widget.access.isOwner
                  ? null
                  : () => _generate(export: true),
              icon: const Icon(Icons.ios_share),
              label: const Text('Export PDF'),
            ),
            const SizedBox(height: 16),
            if (_bytes != null &&
                widget.access.online &&
                widget.access.isOwner) ...[
              const Text(
                'Preview verified online. Export will fetch and verify again.',
              ),
              if (widget.showPdfPreview)
                SizedBox(
                  height: 440,
                  child: PdfPreview(
                    key: ValueKey(_bytes),
                    build: (_) async => _bytes!,
                    useActions: false,
                    allowPrinting: false,
                    allowSharing: false,
                    canChangeOrientation: false,
                    canChangePageFormat: false,
                    canDebug: false,
                    onError: (_, _) => const Center(
                      child: Text(
                        'PDF preview could not render. Try generating it again.',
                      ),
                    ),
                  ),
                )
              else
                const Text('PDF generated.'),
            ],
          ],
        ),
      ),
    );
  }
}
