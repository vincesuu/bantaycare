import '../models/care_models.dart';

/// All people, notes, and tasks in this fixture are fictional.
abstract final class DemoCareData {
  static const patient = Patient(
    id: 'elena',
    name: 'Elena Cruz',
    about: 'Enjoys music, quiet mornings, and calls with family.',
  );

  static const caregivers = [
    Caregiver(id: 'ana', name: 'Ana Santos', role: 'Outgoing caregiver'),
    Caregiver(id: 'marco', name: 'Marco Reyes', role: 'Incoming caregiver'),
  ];

  static List<CareTask> tasksFor(DateTime date) => [
    CareTask(
      id: 'comfort',
      assignedCaregiverId: 'ana',
      title: 'Morning comfort check',
      details: 'Check that Elena has what she needs for a comfortable morning.',
      scheduledAt: DateTime(date.year, date.month, date.day, 7, 30),
      completion: CareRecord(
        caregiverId: 'ana',
        recordedAt: DateTime(date.year, date.month, date.day, 7, 35),
      ),
    ),
    CareTask(
      id: 'drink',
      assignedCaregiverId: 'marco',
      title: 'Offer a drink',
      details: 'Ask Elena what she would like to drink.',
      scheduledAt: DateTime(date.year, date.month, date.day, 9),
    ),
    CareTask(
      id: 'lunch',
      assignedCaregiverId: 'marco',
      title: 'Help set up lunch',
      details: 'Set the table and check whether Elena needs anything.',
      scheduledAt: DateTime(date.year, date.month, date.day, 12),
    ),
    CareTask(
      id: 'call',
      assignedCaregiverId: 'marco',
      title: 'Family video call',
      details: 'Help Elena connect with her family on the tablet.',
      scheduledAt: DateTime(date.year, date.month, date.day, 16),
    ),
  ];

  static Handover handoverFor(DateTime date) => Handover(
    id: 'handover-demo',
    outgoingCaregiverId: 'ana',
    incomingCaregiverId: 'marco',
    note:
        'Elena enjoyed a quiet morning listening to music. Her water bottle '
        'is on the bedside table. Please check in at lunchtime and help set '
        'up her family video call this afternoon.',
    writtenAt: DateTime(date.year, date.month, date.day, 8),
    pendingTaskSnapshot: tasksFor(date)
        .where((task) => !task.isComplete)
        .toList(),
  );
}
