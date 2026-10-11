/// The previous version's schema, independent of the current document codec.
Map<String, Object?> legacyCareDocument({bool acknowledged = true}) {
  Map<String, Object> date(DateTime value) => {
    'microsecondsSinceEpoch': value.microsecondsSinceEpoch,
    'isUtc': value.isUtc,
  };
  final written = DateTime.utc(2026, 9, 1, 8, 1, 2, 3, 4);
  final acknowledgedAt = DateTime.utc(2026, 9, 1, 9, 2, 3, 4, 5);
  return {
    'version': 1,
    'seededAt': date(DateTime(2026, 9, 1)),
    'patient': {
      'id': 'elena',
      'name': 'Elena Cruz',
      'about': 'Saved patient details.',
    },
    'caregivers': [
      {'id': 'ana', 'name': 'Ana Santos', 'role': 'Outgoing caregiver'},
      {'id': 'marco', 'name': 'Marco Reyes', 'role': 'Incoming caregiver'},
    ],
    'tasks': [
      {
        'id': 'saved-completed',
        'title': 'A completed saved task',
        'details': 'Keep these instructions.',
        'scheduledAt': date(written),
        'assignedCaregiverId': 'ana',
        'completion': {
          'caregiverId': 'marco',
          'recordedAt': date(acknowledgedAt),
        },
      },
      {
        'id': 'task-8',
        'title': 'An edited saved task',
        'details': 'Keep the new assignment.',
        'scheduledAt': date(DateTime(2026, 9, 2, 12)),
        'assignedCaregiverId': 'ana',
        'completion': null,
      },
    ],
    'handover': {
      'outgoingCaregiverId': 'ana',
      'incomingCaregiverId': 'marco',
      'note': 'A saved note from the first version.',
      'writtenAt': date(written),
      'acknowledgment': acknowledged
          ? {'caregiverId': 'marco', 'recordedAt': date(acknowledgedAt)}
          : null,
    },
    'activeCaregiverId': 'ana',
    'nextTaskId': 9,
  };
}
