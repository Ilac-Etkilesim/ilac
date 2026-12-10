
class ReminderDose {
  const ReminderDose({
    required this.id,
    required this.hour,
    required this.minute,
    required this.isActive,
  });

  final int id;
  final int hour;
  final int minute;
  final bool isActive;

  String get time =>
      '${hour.toString().padLeft(2, '0')}:'
          '${minute.toString().padLeft(2, '0')}';
}

class ReminderPlan {
  const ReminderPlan({
    required this.toSchedule,
    required this.toCancel,
  });

  final List<ReminderDose> toSchedule;
  final Set<int> toCancel;
}

class ReminderPlanner {
  static ReminderPlan createPlan({
    required List<ReminderDose> doses,
    required Map<int, String?> existingReminders,
  }) {
    final activeDoses = {
      for (final dose in doses)
        if (dose.isActive) dose.id: dose,
    };

    final toSchedule = <ReminderDose>[];
    final toCancel = <int>{};

    for (final dose in activeDoses.values) {
      if (existingReminders[dose.id] != dose.time) {
        toSchedule.add(dose);
      }
    }

    for (final id in existingReminders.keys) {
      if (!activeDoses.containsKey(id)) {
        toCancel.add(id);
      }
    }

    return ReminderPlan(
      toSchedule: toSchedule,
      toCancel: toCancel,
    );
  }
}
