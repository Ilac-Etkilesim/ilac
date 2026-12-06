import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/alert_event.dart';

/// Olay satırlarını getiren kaynak; testlerde sahte uygulama verilebilir.
abstract class AlertSource {
  Future<List<Map<String, dynamic>>> fetchAlerts({int limit = 100});
}

/// `alerts` tablosunu okuyan kaynak.
///
/// Kimin hangi olayı göreceğine istemci karar vermez: `alerts_read` RLS
/// politikası yalnızca hastanın kendi olaylarını ve `can_view_patient()`
/// doğru dönen (aktif bağlantılı) yakının olaylarını döndürür. İzin geri
/// alınınca geçmiş olaylar da sorguda gelmez. Bu yüzden liste önbelleğe
/// alınmaz, her açılışta yeniden sorulur.
class SupabaseAlertSource implements AlertSource {
  const SupabaseAlertSource(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Map<String, dynamic>>> fetchAlerts({int limit = 100}) async {
    final rows = await _client
        .from('alerts')
        .select('id, patient_id, kind, safe_message, created_at, event_key, '
            'patient:profiles!alerts_patient_id_fkey(display_name)')
        .order('created_at', ascending: false)
        .limit(limit);
    return List<Map<String, dynamic>>.from(rows as List);
  }
}

/// Olay listesi sorgusunun sonucu.
class AlertListResult {
  const AlertListResult.ok(this.events, {this.isDemo = false}) : error = null;
  const AlertListResult.failed(String this.error)
      : events = const [],
        isDemo = false;

  final List<AlertEvent> events;
  final String? error;
  final bool isDemo;

  bool get isFailed => error != null;
}

/// Uyarı geçmişi servisi (Issue #75). Hiçbir koşulda istisna fırlatmaz.
class AlertService {
  const AlertService({AlertSource? source}) : _sourceOverride = source;

  final AlertSource? _sourceOverride;

  AlertSource? get _source {
    if (_sourceOverride != null) return _sourceOverride;
    try {
      return SupabaseAlertSource(Supabase.instance.client);
    } catch (_) {
      return null;
    }
  }

  Future<AlertListResult> loadHistory() async {
    final source = _source;
    if (source == null) {
      return AlertListResult.ok(demoEvents(), isDemo: true);
    }
    try {
      final rows = await source.fetchAlerts();
      final events = rows
          .map(AlertEvent.tryFromJson)
          .whereType<AlertEvent>()
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return AlertListResult.ok(dedupeEvents(events));
    } on PostgrestException catch (_) {
      return const AlertListResult.failed(
          'Uyarı geçmişi alınamadı. Oturumunuzu veya izinlerinizi kontrol edin.');
    } catch (_) {
      return const AlertListResult.failed(
          'Uyarı geçmişi alınamadı. İnternet bağlantınızı kontrol edip yeniden deneyin.');
    }
  }

  /// Aynı olayın yinelenen satırlarını teke indirir; sıra korunur ve ilk
  /// (en yeni) satır kalır.
  ///
  /// Migration 007 bir olayı hastanın **her aktif yakını için ayrı satır**
  /// olarak yazar. `alerts_read` hastaya bu satırların hepsini döndürdüğü
  /// için, iki yakını olan hasta aynı olayı iki kez görürdü. Yakın yalnızca
  /// kendine yazılan satırı gördüğü için onun listesi değişmez.
  ///
  /// Anahtar hasta + `event_key`'dir; `event_key` olmayan satır kendi
  /// kimliğiyle anahtarlanır ve asla başka bir satırla birleştirilmez.
  static List<AlertEvent> dedupeEvents(List<AlertEvent> events) {
    final seen = <String>{};
    return [
      for (final e in events)
        if (seen.add(e.dedupKey)) e,
    ];
  }

  /// Supabase bağlı değilken gösterilen TEMSİLİ olaylar.
  static List<AlertEvent> demoEvents([DateTime? now]) {
    final t = now ?? DateTime.now();
    return [
      AlertEvent(
        id: 'demo-1',
        patientId: 'demo',
        kind: AlertKind.unconfirmedDose,
        message: 'Örnek İlaç A için 09:00 dozunun alımı onaylanmadı.',
        createdAt: t.subtract(const Duration(hours: 2)),
        patientName: 'Örnek Profil 1',
        isDemo: true,
      ),
      AlertEvent(
        id: 'demo-2',
        patientId: 'demo',
        kind: AlertKind.majorInteraction,
        message: 'Örnek İlaç B ile listedeki Örnek İlaç C arasında kayıtlı ciddi bir etkileşim kuralı var.',
        createdAt: t.subtract(const Duration(days: 1, hours: 3)),
        patientName: 'Örnek Profil 1',
        isDemo: true,
      ),
    ];
  }
}
