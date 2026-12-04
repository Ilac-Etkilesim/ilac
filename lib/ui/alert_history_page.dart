import 'package:flutter/material.dart';

import '../models/alert_event.dart';
import '../services/alert_service.dart';
import 'medication_app.dart';

/// Uyarı geçmişi ekranı (Issue #75): hasta ve yakın için olay listesi.
///
/// Hangi olayların görüneceğine sunucu (RLS) karar verir; ekran gelen listeyi
/// tarih sırasıyla gösterir. Renk tek başına bilgi taşımaz: her olayda ikon +
/// başlık metni birlikte yer alır.
class AlertHistoryPage extends StatefulWidget {
  const AlertHistoryPage({super.key, this.service = const AlertService()});

  final AlertService service;

  @override
  State<AlertHistoryPage> createState() => _AlertHistoryPageState();
}

class _AlertHistoryPageState extends State<AlertHistoryPage> {
  late Future<AlertListResult> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.service.loadHistory();
  }

  Future<void> _reload() async {
    final next = widget.service.loadHistory();
    setState(() {
      _future = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Uyarı Geçmişi',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      ),
      body: FutureBuilder<AlertListResult>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final result = snap.data ??
              const AlertListResult.failed('Uyarı geçmişi alınamadı.');
          if (result.isFailed) return _buildError(result.error!);
          return RefreshIndicator(
            onRefresh: _reload,
            child: _buildList(result),
          );
        },
      ),
    );
  }

  Widget _buildError(String message) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.cloud_off_rounded, size: 56, color: Color(0xFF64748B)),
        const SizedBox(height: 16),
        Text(
          message,
          key: const Key('alert_history_error'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 52,
          child: ElevatedButton(
            key: const Key('alert_history_retry'),
            onPressed: _reload,
            child: const Text('Yeniden Dene', style: TextStyle(fontSize: 18)),
          ),
        ),
      ],
    );
  }

  Widget _buildList(AlertListResult result) {
    final children = <Widget>[
      if (result.isDemo)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text(
            'TEMSİLİ EKRAN — örnek olaylar gösteriliyor, gerçek hesap bağlı değil.',
            key: Key('alert_history_demo_label'),
            style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF8D5B16)),
          ),
        ),
    ];

    if (result.events.isEmpty) {
      children.add(const _EmptyState());
    } else {
      for (final e in result.events) {
        children.add(_AlertTile(event: e));
        children.add(const SizedBox(height: 12));
      }
    }

    children.add(const Padding(
      padding: EdgeInsets.only(top: 8),
      child: Text(
        'Bu liste yalnızca sistemin kaydettiği olayları gösterir ve eksiksiz olmayabilir. '
        'Tıbbi tavsiye değildir; ilaçlarınızla ilgili sorular için eczacınıza veya hekiminize danışın.',
        key: Key('alert_history_footer'),
        style: TextStyle(fontSize: 14, height: 1.4, color: Color(0xFF475569)),
      ),
    ));

    return ListView(
      // RefreshIndicator boş listede de çalışsın.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: children,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      key: Key('alert_history_empty'),
      padding: EdgeInsets.symmetric(vertical: 32),
      child: Column(children: [
        Icon(Icons.inbox_outlined, size: 56, color: Color(0xFF64748B)),
        SizedBox(height: 12),
        Text(
          'Henüz kayıtlı bir uyarı yok.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: kNavy),
        ),
        SizedBox(height: 8),
        Text(
          'Ciddi bir etkileşim kuralı eşleştiğinde veya bir dozun alımı belirlenen sürede '
          'onaylanmadığında burada görünür. Liste boş olması bir sorun olmadığını kanıtlamaz.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, height: 1.4),
        ),
      ]),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.event});

  final AlertEvent event;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color fg, Color bg) = switch (event.kind) {
      AlertKind.majorInteraction =>
        (Icons.report_rounded, const Color(0xFFB91C1C), const Color(0xFFFEE2E2)),
      AlertKind.unconfirmedDose =>
        (Icons.schedule_rounded, const Color(0xFFB45309), const Color(0xFFFEF3C7)),
      AlertKind.unknown =>
        (Icons.notifications_none_rounded, const Color(0xFF334155), const Color(0xFFF1F5F9)),
    };

    return Container(
      key: Key('alert_tile_${event.id}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: fg.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg, size: 30, semanticLabel: event.title),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: fg)),
                const SizedBox(height: 4),
                Text(
                  [
                    formatAlertTime(event.createdAt),
                    if (event.patientName != null) event.patientName!,
                  ].join(' · '),
                  style: const TextStyle(fontSize: 14, color: Color(0xFF475569)),
                ),
                if (event.message.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(event.message,
                      style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600)),
                ],
                if (event.kind == AlertKind.majorInteraction) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Bu ilaçları birlikte kullanmadan önce eczacınıza veya hekiminize danışın.',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ],
                if (event.kind == AlertKind.unconfirmedDose) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Bu, ilacın alınmadığı anlamına gelmez; yalnızca onay gelmediğini gösterir.',
                    style: TextStyle(fontSize: 14, height: 1.35),
                  ),
                ],
                if (event.isDemo) ...[
                  const SizedBox(height: 6),
                  const Text('DEMO',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.blueGrey)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Bugün 09:05", "Dün 18:30" veya "02.12.2026 14:00".
String formatAlertTime(DateTime t, [DateTime? now]) {
  final n = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final hm = '${two(t.hour)}:${two(t.minute)}';
  final day = DateTime(t.year, t.month, t.day);
  final today = DateTime(n.year, n.month, n.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Bugün $hm';
  if (diff == 1) return 'Dün $hm';
  return '${two(t.day)}.${two(t.month)}.${t.year} $hm';
}
