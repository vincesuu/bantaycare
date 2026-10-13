import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';

import '../../shared/formatters.dart';
import '../../shared/models/care_models.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';
import 'task_deleted_page.dart';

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
      helpText: 'Choose scheduled time',
    );
    if (!mounted || time == null) return;
    setState(() {
      _selectedTime = time;
      _timeController.text = timeLabel(
        DateTime(2000, 1, 1, time.hour, time.minute),
      );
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
    final savedId = await widget.session.submitTask(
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
          children: [
            SessionStorageStatus(session: widget.session),
            Text(
              '${widget.session.isDemo ? 'Fictional demo - ' : ''}Care for ${widget.session.patient.name}',
            ),
            const SizedBox(height: 8),
            const Text(
              'Title, scheduled date, time, and caregiver are required.',
            ),
            const SizedBox(height: 24),
            Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    enabled: !_isSaving && !widget.session.isReadOnly,
                    key: const ValueKey('task-title'),
                    controller: _titleController,
                    maxLength: 200,
                    decoration: const InputDecoration(labelText: 'Title'),
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a task title.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    enabled: !_isSaving && !widget.session.isReadOnly,
                    key: const ValueKey('task-instructions'),
                    maxLength: 5000,
                    controller: _instructionsController,
                    decoration: const InputDecoration(
                      labelText: 'Instructions (optional)',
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
                      labelText: 'Scheduled date',
                      hintText: 'Choose a date',
                      suffixIcon: IconButton(
                        tooltip: 'Choose scheduled date',
                        onPressed: widget.session.isReadOnly ? null : _pickDate,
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
                      labelText: 'Scheduled time',
                      hintText: 'Choose a time',
                      suffixIcon: IconButton(
                        tooltip: 'Choose scheduled time',
                        onPressed: widget.session.isReadOnly ? null : _pickTime,
                        icon: const Icon(Icons.access_time),
                      ),
                    ),
                    onTap: _pickTime,
                    validator: (value) => _selectedTime == null
                        ? 'Choose a scheduled time.'
                        : null,
                  ),
                  const SizedBox(height: 8),
                  const Text('Times use this device’s local time.'),
                  const SizedBox(height: 16),
                  KeyedSubtree(
                    key: ValueKey(
                      widget.session.caregivers.map((c) => c.id).join(','),
                    ),
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('task-caregiver'),
                      initialValue: _selectedCaregiverId,
                      isExpanded: true,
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
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        key: const ValueKey('save-task'),
                        onPressed: widget.session.isReadOnly || _isSaving
                            ? null
                            : _save,
                        child: const Text('Save task'),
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
