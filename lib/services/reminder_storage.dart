
import 'package:shared_preferences/shared_preferences.dart';

class ReminderStorage {
  const ReminderStorage();

  static const ReminderStorage instance = ReminderStorage();

  static String _key(String userId) {
    return 'managed_reminders_$userId';
  }

  Future<Set<int>> loadManagedDoseIds(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final rawList = prefs.getStringList(_key(userId));

    if (rawList == null) {
      return <int>{};
    }

    return rawList
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
  }

  Future<void> saveManagedDoseIds(
      String userId,
      Set<int> doseIds,
      ) async {
    final prefs = await SharedPreferences.getInstance();

    final values = doseIds
        .map((id) => id.toString())
        .toList();

    final saved = await prefs.setStringList(
      _key(userId),
      values,
    );

    if (!saved) {
      throw StateError('Hatırlatma kayıtları saklanamadı.');
    }
  }

  Future<void> clearManagedDoseIds(String userId) async {
    final prefs = await SharedPreferences.getInstance();

    final removed = await prefs.remove(_key(userId));

    if (!removed) {
      throw StateError('Hatırlatma kayıtları silinemedi.');
    }
  }
}
