import 'package:flutter/material.dart';
import '../services/dose_storage.dart';
import '../services/notification_service.dart';
import 'medication_app.dart';

class DemoDose {
  DemoDose(
    this.id,
    this.label,
    this.dose,
    this.time,
    this.period, {
    this.taken = false,
  });
  final int id;
  final String label;
  final String dose;
  final String time;
  final String period;
  bool taken;
}

class PatientPage extends StatefulWidget {
  const PatientPage({super.key});

  @override
  State<PatientPage> createState() => _PatientPageState();
}

class _PatientPageState extends State<PatientPage> {
  final DoseStorage _doseStorage = const DoseStorage();
  bool _loading = true;
  bool _loadingReminders = true;
  Map<int, String?>? _pendingReminderTimes;

  int _reminderId(DemoDose dose) =>
      NotificationService.dailyReminderId(dose.id);

  bool? _hasReminder(DemoDose dose) =>
      _pendingReminderTimes?.containsKey(_reminderId(dose));

  String _reminderTime(DemoDose dose) =>
      _pendingReminderTimes?[_reminderId(dose)] ?? dose.time;

  final doses = [
    DemoDose(1, 'Örnek İlaç A', '1 tablet · demo', '08:00', 'Sabah'),
    DemoDose(2, 'Örnek İlaç B', '1 tablet · demo', '09:00', 'Sabah'),
    DemoDose(3, 'Örnek İlaç C', '1 tablet · demo', '13:00', 'Öğle'),
    DemoDose(4, 'Örnek İlaç A', '1 tablet · demo', '20:00', 'Akşam'),
  ];
  bool sending = false;
  final Map<int, GlobalKey> _doseKeys = {};
  int? _highlightedDoseId;


  @override
  void initState() {
    super.initState();

    for (final dose in doses) {
      _doseKeys[dose.id] = GlobalKey();
    }

    NotificationService.instance.selectedDoseId
        .addListener(_onNotificationTap);

    _loadDoses();
    _loadReminders();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _onNotificationTap();
      }
    });
  }

  void _onNotificationTap() {
    if (!mounted) return;

    final notifier = NotificationService.instance.selectedDoseId;
    final doseId = notifier.value;

    if (doseId == null) return;

    if (!_doseKeys.containsKey(doseId)) {
      notifier.value = null;
      return;
    }

    setState(() {
      _highlightedDoseId = doseId;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || notifier.value != doseId) return;

      final cardContext = _doseKeys[doseId]?.currentContext;

      if (cardContext != null) {
        Scrollable.ensureVisible(
          cardContext,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
          alignment: 0.2,
        );
      }

      if (notifier.value == doseId) {
        notifier.value = null;
      }
    });
  }

  @override
  void dispose() {
    NotificationService.instance.selectedDoseId
        .removeListener(_onNotificationTap);

    super.dispose();
  }



  Future<void> _loadDoses() async {
    final takenIds = await _doseStorage.loadTaken(DateTime.now());
    if (!mounted) return;
    setState(() {
      for (final dose in doses) {
        dose.taken = takenIds.contains(dose.id);
      }
      _loading = false;
    });
  }

  Future<void> _loadReminders() async {
    try {
      final times = await NotificationService.instance.pendingReminderTimes(
        doses.map(_reminderId).toSet(),
      );
      if (!mounted) return;
      _pendingReminderTimes = times;
    } catch (error) {
      debugPrint('Hatırlatma durumu okunamadı: $error');
    } finally {
      if (mounted) setState(() => _loadingReminders = false);
    }
  }

  Future<void> _toggleDose(DemoDose dose) async {
    final taken = !dose.taken;
    setState(() => dose.taken = taken);
    final takenIds = doses.where((d) => d.taken).map((d) => d.id).toSet();
    await _doseStorage.saveTaken(DateTime.now(), takenIds);
    if (!taken) return;

    try {
      await NotificationService.instance.cancelSnooze(_reminderId(dose));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ertelenen hatırlatma iptal edilemedi.')),
      );
    }
  }

  Future<void> _scheduleReminder(DemoDose dose) async {
    setState(() => sending = true);

    try {
      final parts = _reminderTime(dose).split(':');
      final selectedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(
          hour: int.parse(parts[0]),
          minute: int.parse(parts[1]),
        ),
        helpText: 'Hatırlatma saati',
      );
      if (!mounted || selectedTime == null) return;

      final time =
          '${selectedTime.hour.toString().padLeft(2, '0')}:'
          '${selectedTime.minute.toString().padLeft(2, '0')}';
      final result = await NotificationService.instance
          .scheduleDailyMedication(
            id: _reminderId(dose),
            medicationName: dose.label,
            hour: selectedTime.hour,
            minute: selectedTime.minute,
          );

      if (!mounted) return;

      if (result == DailyReminderResult.exact ||
          result == DailyReminderResult.approximate) {
        _pendingReminderTimes?[_reminderId(dose)] = time;
      }

      final message = switch (result) {
        DailyReminderResult.exact =>
          '${dose.label} için günlük hatırlatma saat $time için kuruldu.',
        DailyReminderResult.approximate =>
          '${dose.label} için günlük hatırlatma yaklaşık $time için kuruldu. '
              'Kesin alarm izni kapalı olduğundan bildirim gecikebilir.',
        DailyReminderResult.notificationPermissionDenied =>
          'Hatırlatma kurulamadı. Ayarlardan bildirimlere izin verin.',
        DailyReminderResult.unsupportedPlatform =>
          'Günlük hatırlatma bu cihazda desteklenmiyor.',
      };

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Hatırlatma hatası: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _cancelReminder(DemoDose dose) async {
    setState(() => sending = true);

    try {
      await NotificationService.instance.cancelMedication(_reminderId(dose));

      if (!mounted) return;
      _pendingReminderTimes?.remove(_reminderId(dose));

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${dose.label} hatırlatması iptal edildi.')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('İptal hatası: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }



  Future<void> _testNotification() async {
    setState(() => sending = true);
    try {
      final granted = await NotificationService.instance.showTestNotification();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            granted
                ? 'Deneme bildirimi gönderildi.'
                : 'Bildirim izni verilmedi, bildirim gösterilemedi. Telefon ayarlarından izni açın.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bildirim denemesi başarısız: $e')),
      );
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final taken = doses.where((d) => d.taken).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 104),
      children: [
        Text(
          'Bugünün ilaçları',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        const Text(
          'Aşağıdaki kayıtlar örnektir, gerçek hasta verisi değildir.',
          style: TextStyle(color: Color(0xFF526783), fontSize: 15),
        ),
        const SizedBox(height: 18),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: Text(
                'Yükleniyor...',
                style: TextStyle(color: Color(0xFF526783)),
              ),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const Icon(Icons.today_outlined, color: kBlue, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Bugün $taken / ${doses.length} doz onaylandı',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ...['Sabah', 'Öğle', 'Akşam'].map(
          (period) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 0, 10),
                child: Text(
                  period,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              ...doses
                  .where((d) => d.period == period)
                  .map(
                    (dose) => Card(
                      key: _doseKeys[dose.id],
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: _highlightedDoseId == dose.id
                              ? kBlue
                              : const Color(0xFFE1E9F3),
                          width: _highlightedDoseId == dose.id ? 2.5 : 1,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                color: dose.taken
                                    ? const Color(0xFFE2F5EB)
                                    : const Color(0xFFEAF2FD),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              width: 53,
                              height: 53,
                              child: Icon(
                                dose.taken
                                    ? Icons.check_circle
                                    : Icons.medication,
                                color: dose.taken
                                    ? const Color(0xFF14794D)
                                    : kBlue,
                                size: 30,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dose.label,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'Doz saati: ${dose.time} · ${dose.dose}',
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  if (_hasReminder(dose) == true)
                                    Text(
                                      'Hatırlatma: ${_reminderTime(dose)}',
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  Text(
                                    dose.taken
                                        ? 'Alındı olarak işaretlendi (demo)'
                                        : 'Onay bekliyor (demo)',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF526783),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            PopupMenuButton<String>(
                              enabled: !sending && !_loadingReminders,
                              icon: Icon(
                                _hasReminder(dose) == true
                                    ? Icons.notifications
                                    : Icons.notifications_outlined,
                              ),
                              tooltip: _hasReminder(dose) == true
                                  ? 'Hatırlatma kurulu'
                                  : 'İlaç hatırlatması',
                              onSelected: (value) async {
                                if (value == 'schedule') {
                                  await _scheduleReminder(dose);
                                } else if (value == 'cancel') {
                                  await _cancelReminder(dose);
                                }
                              },
                              itemBuilder: (context) {
                                final scheduled = _hasReminder(dose);
                                return [
                                  PopupMenuItem(
                                    value: 'schedule',
                                    child: Text(
                                      scheduled == true
                                          ? 'Hatırlatma saatini değiştir'
                                          : 'Hatırlatma kur',
                                    ),
                                  ),
                                  if (scheduled != false)
                                    const PopupMenuItem(
                                      value: 'cancel',
                                      child: Text('Hatırlatmayı iptal et'),
                                    ),
                                ];
                              },
                            ),
                            SizedBox(
                              height: 50,
                              child: FilledButton.tonal(
                                onPressed: () => _toggleDose(dose),
                                child: Text(dose.taken ? 'Geri al' : 'İçtim'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: sending ? null : _testNotification,
          icon: const Icon(Icons.notifications_active_outlined),
          label: const Text('Telefonuma deneme bildirimi gönder'),

        ),

        const SizedBox(height: 12),
        const Text(
          'Not: Doz onayları yalnızca bu cihazda tutulur, gerçek kayıt/senkronizasyon ve yakına bildirim yoktur.',
          style: TextStyle(color: Color(0xFF526783), fontSize: 13),
        ),
      ],
    );
  }
}
