import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../app/design_tokens.dart';
import '../../shared/formatters.dart';
import '../../shared/models/care_models.dart';
import '../../shared/models/task_recurrence.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_field_hints.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';
import 'task_deleted_page.dart';
import 'task_detail_page.dart';

class TaskEditorPage extends StatefulWidget {
  const TaskEditorPage({
    super.key,
    required this.session,
    this.task,
    this.initialDate,
  });

  final CareState session;
  final CareTask? task;
  final DateTime? initialDate;

  @override
  State<TaskEditorPage> createState() => _TaskEditorPageState();
}

class _TaskEditorPageState extends State<TaskEditorPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _instructionsController;
  late final TextEditingController _dateController;
  late final TextEditingController _timeController;
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  String? _selectedCaregiverId;
  bool _isSaving = false;
  String _repeatKind = 'none';
  final _weekdays = <int>{};
  final _zoneController = TextEditingController();
  final _endDateController = TextEditingController();
  DateTime? _endDate;
  bool _zoneRequested = false;
  bool get _repeating => !_isEditing && _repeatKind != 'none';

  bool get _isEditing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _selectedDate = calendarDate(
      task?.scheduledAt ?? widget.initialDate ?? widget.session.date,
    );
    _selectedTime = task == null
        ? null
        : TimeOfDay.fromDateTime(task.scheduledAt.toLocal());
    _selectedCaregiverId = task?.assignedCaregiverId;
    _titleController = TextEditingController(text: task?.title ?? '');
    _instructionsController = TextEditingController(text: task?.details ?? '');
    _dateController = TextEditingController(text: dateLabel(_selectedDate!));
    _timeController = TextEditingController(
      text: task == null ? '' : timeLabel(task.scheduledAt.toLocal()),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _instructionsController.dispose();
    _dateController.dispose();
    _timeController.dispose();
    _zoneController.dispose();
    _endDateController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? widget.session.date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      helpText: 'Choose scheduled date',
    );
    if (!mounted || date == null) return;
    setState(() {
      _selectedDate = date;
      _dateController.text = dateLabel(date);
    });
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.fromDateTime(widget.session.date),
      helpText: 'Scheduled time',
      // Material's input picker needs 280dp for its controls. Keep AM/PM and
      // both actions inside a 320dp dialog without shrinking the user's text.
      builder: (context, child) {
        final theme = Theme.of(context);
        return Theme(
          data: theme.copyWith(
            timePickerTheme: theme.timePickerTheme.copyWith(
              padding: MediaQuery.sizeOf(context).width < 360
                  ? const EdgeInsets.symmetric(horizontal: 4, vertical: 24)
                  : null,
              // AM/PM occupy fixed native slots; use the scalable button label
              // style so both letters fit at 200% text without clipping.
              dayPeriodTextStyle: theme.textTheme.labelLarge?.copyWith(
                height: 1.1,
              ),
            ),
          ),
          child: child!,
        );
      },
    );
    if (!mounted || time == null) return;
    setState(() {
      _selectedTime = time;
      _timeController.text = timeLabel(
        DateTime(2000, 1, 1, time.hour, time.minute),
      );
    });
  }

  Future<void> _detectZone() async {
    if (_zoneRequested) return;
    _zoneRequested = true;
    tz_data.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      if (mounted && _zoneController.text.isEmpty) {
        setState(() => _zoneController.text = zone.identifier);
      }
    } catch (_) {
      // Unsupported platforms keep an explicit, required manual zone field.
    }
  }

  Future<void> _pickEndDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _endDate ?? _selectedDate ?? widget.session.date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      helpText: 'Choose final repeat date (inclusive)',
    );
    if (!mounted || date == null) return;
    setState(() {
      _endDate = date;
      _endDateController.text = dateLabel(date);
    });
  }

  Future<void> _save() async {
    if (widget.session.isReadOnly ||
        _isSaving ||
        _formKey.currentState == null) {
      return;
    }
    final invalidFields = _formKey.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      await Scrollable.ensureVisible(
        invalidFields.first.context,
        alignment: 0.1,
        duration: CareMotion.duration(context),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    final date = _selectedDate!;
    final time = _selectedTime!;
    final scheduledAt = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    final savedId = _repeating
        ? await widget.session.createRecurringTask(
            RecurringTaskInput(
              title: _titleController.text,
              details: _instructionsController.text,
              repeatKind: _repeatKind,
              weekdays: _repeatKind == 'daily'
                  ? []
                  : (_weekdays.toList()..sort()),
              startDate: scheduleDate(date),
              localTime:
                  '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00',
              timeZone: _zoneController.text.trim(),
              endDate: _endDate == null ? null : scheduleDate(_endDate!),
              assignedCaregiverId: _selectedCaregiverId!,
            ),
          )
        : await widget.session.submitTask(
            id: widget.task?.id,
            title: _titleController.text,
            details: _instructionsController.text,
            scheduledAt: scheduledAt,
            assignedCaregiverId: _selectedCaregiverId!,
          );
    if (!mounted) return;
    if (savedId == null) {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Task was not confirmed saved. Check the message above and refresh care data.',
          ),
        ),
      );
      return;
    }
    Navigator.of(context).pop(savedId);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      if (!widget.session.isLoaded) {
        return CareUnavailablePage(session: widget.session);
      }
      if (_isEditing &&
          !widget.session.tasks.any((t) => t.id == widget.task!.id)) {
        return TaskDeletedPage(session: widget.session);
      }
      if (_isEditing &&
          widget.session.tasks.any(
            (t) => t.id == widget.task!.id && t.isComplete,
          )) {
        return TaskDetailPage(session: widget.session, taskId: widget.task!.id);
      }
      return _buildForm(context);
    },
  );

  Widget _buildForm(BuildContext context) {
    if (!widget.session.caregivers.any((c) => c.id == _selectedCaregiverId)) {
      _selectedCaregiverId = null;
    }
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit task' : 'Add task')),
      body: SafeArea(
        child: CarePage(
          sheet: true,
          children: [
            SessionStorageStatus(session: widget.session),
            Text(
              '${widget.session.isDemo ? 'Fictional demo - ' : ''}Care for ${widget.session.patient.name}',
            ),
            const SizedBox(height: 8),
            const Text(
              'Title, scheduled date, time, and caregiver are required.',
            ),
            if (widget.task?.isRecurring == true)
              const Text(
                'Recurring task: edits affect only this occurrence. The repeating schedule and other occurrences stay unchanged.',
              ),
            const SizedBox(height: 24),
            Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CareHeading('Task plan', icon: Icons.task_alt_outlined),
                  const SizedBox(height: 20),
                  TextFormField(
                    enabled: !_isSaving && !widget.session.isReadOnly,
                    key: const ValueKey('task-title'),
                    controller: _titleController,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      hintText: CareFieldHints.taskTitle,
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a task title.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  if (!_isEditing && widget.session.supportsRecurrence) ...[
                    DropdownButtonFormField<String>(
                      key: const ValueKey('task-repeat'),
                      initialValue: _repeatKind,
                      isExpanded: true,
                      isDense: false,
                      itemHeight: null,
                      decoration: const InputDecoration(labelText: 'Repeats'),
                      items: const [
                        DropdownMenuItem(
                          value: 'none',
                          child: Text('Does not repeat'),
                        ),
                        DropdownMenuItem(value: 'daily', child: Text('Daily')),
                        DropdownMenuItem(
                          value: 'weekdays',
                          child: Text('Selected weekdays'),
                        ),
                      ],
                      onChanged: widget.session.isReadOnly || _isSaving
                          ? null
                          : (value) {
                              setState(() => _repeatKind = value!);
                              if (_repeating) _detectZone();
                            },
                    ),
                    if (_repeatKind == 'weekdays')
                      FormField<bool>(
                        validator: (_) => _weekdays.isEmpty
                            ? 'Select at least one weekday.'
                            : null,
                        builder: (field) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              children: [
                                for (var day = 1; day <= 7; day++)
                                  FilterChip(
                                    key: ValueKey('repeat-day-$day'),
                                    label: Text(
                                      TaskRecurrence.dayNames[day - 1],
                                    ),
                                    selected: _weekdays.contains(day),
                                    onSelected:
                                        widget.session.isReadOnly || _isSaving
                                        ? null
                                        : (selected) {
                                            setState(() {
                                              selected
                                                  ? _weekdays.add(day)
                                                  : _weekdays.remove(day);
                                            });
                                            field.didChange(true);
                                          },
                                  ),
                              ],
                            ),
                            if (field.errorText != null)
                              Text(
                                field.errorText!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    enabled: !_isSaving && !widget.session.isReadOnly,
                    key: const ValueKey('task-instructions'),
                    maxLength: 5000,
                    controller: _instructionsController,
                    decoration: const InputDecoration(
                      labelText: 'Instructions (optional)',
                      hintMaxLines: 4,
                      hintText: CareFieldHints.taskInstructions,
                      alignLabelWithHint: true,
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 2,
                    maxLines: 4,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    enabled: !_isSaving && !widget.session.isReadOnly,
                    key: const ValueKey('task-date'),
                    controller: _dateController,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: _repeating ? 'Start date' : 'Scheduled date',
                      hintText: 'Choose a date',
                      suffixIcon: IconButton(
                        tooltip: 'Choose scheduled date',
                        onPressed: widget.session.isReadOnly || _isSaving
                            ? null
                            : _pickDate,
                        icon: const Icon(Icons.calendar_today_outlined),
                      ),
                    ),
                    onTap: _pickDate,
                    validator: (value) => _selectedDate == null
                        ? 'Choose a scheduled date.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    enabled: !_isSaving && !widget.session.isReadOnly,
                    key: const ValueKey('task-time'),
                    controller: _timeController,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: _repeating ? 'Local time' : 'Scheduled time',
                      hintText: 'Choose a time',
                      suffixIcon: IconButton(
                        tooltip: 'Choose scheduled time',
                        onPressed: widget.session.isReadOnly || _isSaving
                            ? null
                            : _pickTime,
                        icon: const Icon(Icons.access_time),
                      ),
                    ),
                    onTap: _pickTime,
                    validator: (value) => _selectedTime == null
                        ? 'Choose a scheduled time.'
                        : null,
                  ),
                  const SizedBox(height: 8),
                  if (!_repeating)
                    const Text('Times use this device’s local time.'),
                  if (_repeating) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const ValueKey('task-time-zone'),
                      controller: _zoneController,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      enabled: !_isSaving && !widget.session.isReadOnly,
                      decoration: const InputDecoration(
                        labelText: 'Schedule time zone',
                        hintText: CareFieldHints.timeZone,
                        helperText: 'Detected when available. Check this zone before saving.',
                      ),
                      validator: (value) {
                        try {
                          tz.getLocation(value?.trim() ?? '');
                          return null;
                        } catch (_) {
                          return 'Enter a valid IANA time zone, e.g. Asia/Manila.';
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const ValueKey('task-end-date'),
                      controller: _endDateController,
                      readOnly: true,
                      enabled: !_isSaving && !widget.session.isReadOnly,
                      decoration: const InputDecoration(
                        labelText: 'End date (optional)',
                        hintText: 'Choose a final repeat date',
                        helperText: 'Includes occurrences on this date.',
                        suffixIcon: Icon(Icons.calendar_today_outlined),
                      ),
                      onTap: _pickEndDate,
                      validator: (_) =>
                          _endDate != null &&
                              _selectedDate != null &&
                              _endDate!.isBefore(_selectedDate!)
                          ? 'End date must be on or after the start date.'
                          : null,
                    ),
                    if (_endDate != null)
                      TextButton(
                        onPressed: widget.session.isReadOnly || _isSaving
                            ? null
                            : () => setState(() {
                                _endDate = null;
                                _endDateController.clear();
                              }),
                        child: const Text('Remove end date'),
                      ),
                    const SizedBox(height: 8),
                    const Text(
                      'Syncing creates separate tasks for the next 35 days. Each occurrence is completed, edited or deleted separately.\n\nThe schedule uses this time zone across daylight-saving changes. Missing clock times shift forward; repeated clock times use the later occurrence.',
                    ),
                  ],
                  const SizedBox(height: 16),
                  KeyedSubtree(
                    key: ValueKey(
                      widget.session.caregivers.map((c) => c.id).join(','),
                    ),
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('task-caregiver'),
                      initialValue: _selectedCaregiverId,
                      isExpanded: true,
                      isDense: false,
                      itemHeight: null,
                      decoration: const InputDecoration(
                        labelText: 'Assigned caregiver',
                      ),
                      hint: const Text('Choose a caregiver'),
                      items: [
                        for (final caregiver in widget.session.caregivers)
                          DropdownMenuItem(
                            value: caregiver.id,
                            child: Text(caregiver.name),
                          ),
                      ],
                      onChanged: widget.session.isReadOnly || _isSaving
                          ? null
                          : (id) => setState(() => _selectedCaregiverId = id),
                      validator: (value) =>
                          value == null ||
                              !widget.session.caregivers.any(
                                (c) => c.id == value,
                              )
                          ? 'Choose an assigned caregiver.'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_isSaving) const CareLoading('Saving task…'),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        key: const ValueKey('save-task'),
                        onPressed: widget.session.isReadOnly || _isSaving
                            ? null
                            : _save,
                        child: Text(_isSaving ? 'Saving task…' : 'Save task'),
                      ),
                      TextButton(
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
