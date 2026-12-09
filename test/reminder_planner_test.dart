
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/reminder_planner.dart';

void main() {
  group('ReminderPlanner', () {
    const activeDose = ReminderDose(
      id: 1,
      hour: 8,
      minute: 0,
      isActive: true,
    );

    const inactiveDose = ReminderDose(
      id: 1,
      hour: 8,
      minute: 0,
      isActive: false,
    );

    test('Yeni aktif doz icin hatirlatma planlanir', () {
      final plan = ReminderPlanner.createPlan(
        doses: [activeDose],
        existingReminders: {},
      );

      expect(plan.toSchedule, [activeDose]);
      expect(plan.toCancel, isEmpty);
    });

    test('Saati degismeyen hatirlatma korunur', () {
      final plan = ReminderPlanner.createPlan(
        doses: [activeDose],
        existingReminders: {1: '08:00'},
      );

      expect(plan.toSchedule, isEmpty);
      expect(plan.toCancel, isEmpty);
    });

    test('Saati degisen doz yeniden planlanir', () {
      final plan = ReminderPlanner.createPlan(
        doses: [activeDose],
        existingReminders: {1: '09:00'},
      );

      expect(plan.toSchedule, [activeDose]);
      expect(plan.toCancel, isEmpty);
    });

    test('Pasife alinan dozun hatirlatmasi iptal edilir', () {
      final plan = ReminderPlanner.createPlan(
        doses: [inactiveDose],
        existingReminders: {1: '08:00'},
      );

      expect(plan.toSchedule, isEmpty);
      expect(plan.toCancel, {1});
    });

    test('Silinen dozun hatirlatmasi iptal edilir', () {
      final plan = ReminderPlanner.createPlan(
        doses: [activeDose],
        existingReminders: {
          1: '08:00',
          2: '09:00',
        },
      );

      expect(plan.toSchedule, isEmpty);
      expect(plan.toCancel, {2});
    });

    test('Bos doz listesinde tum hatirlatmalar iptal edilir', () {
      final plan = ReminderPlanner.createPlan(
        doses: [],
        existingReminders: {
          1: '08:00',
          2: '09:00',
        },
      );

      expect(plan.toSchedule, isEmpty);
      expect(plan.toCancel, {1, 2});
    });

    test('Pasif yeni doz icin hatirlatma kurulmaz', () {
      final plan = ReminderPlanner.createPlan(
        doses: [inactiveDose],
        existingReminders: {},
      );

      expect(plan.toSchedule, isEmpty);
      expect(plan.toCancel, isEmpty);
    });

    test('Birden fazla doz icin dogru plan olusturulur', () {
      const newDose = ReminderDose(
        id: 2,
        hour: 9,
        minute: 30,
        isActive: true,
      );

      const passiveDose = ReminderDose(
        id: 3,
        hour: 13,
        minute: 0,
        isActive: false,
      );

      final plan = ReminderPlanner.createPlan(
        doses: [activeDose, newDose, passiveDose],
        existingReminders: {
          1: '08:00',
          3: '13:00',
          4: '20:00',
        },
      );

      expect(plan.toSchedule, [newDose]);
      expect(plan.toCancel, {3, 4});
    });
  });
}
