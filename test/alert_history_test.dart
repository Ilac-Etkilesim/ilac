import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/models/alert_event.dart';
import 'package:ilac_yakinlik_takip/services/alert_service.dart';
import 'package:ilac_yakinlik_takip/ui/alert_history_page.dart';

class _FakeSource implements AlertSource {
  _FakeSource(this.rows, {this.fail = false});
  List<Map<String, dynamic>> rows;
  bool fail;
  int calls = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchAlerts({int limit = 100}) async {
    calls++;
    if (fail) throw Exception('ağ yok');
    return rows;
  }
}

Map<String, dynamic> row(String id, String kind, String created,
        {String msg = 'Örnek mesaj',
        String? patient,
        String? eventKey,
        String patientId = 'p1'}) =>
    {
      'id': id,
      'patient_id': patientId,
      if (eventKey != null) 'event_key': eventKey,
      'kind': kind,
      'safe_message': msg,
      'created_at': created,
      if (patient != null) 'patient': {'display_name': patient},
    };

void main() {
  group('AlertEvent.tryFromJson', () {
    test('türler ayrı eşlenir, bilinmeyen tür gizlenmez', () {
      expect(AlertEvent.tryFromJson(row('1', 'major_interaction', '2026-12-04T09:00:00Z'))!.kind,
          AlertKind.majorInteraction);
      expect(AlertEvent.tryFromJson(row('2', 'unconfirmed_dose', '2026-12-04T09:00:00Z'))!.kind,
          AlertKind.unconfirmedDose);
      expect(AlertEvent.tryFromJson(row('3', 'yeni_tur', '2026-12-04T09:00:00Z'))!.kind,
          AlertKind.unknown);
    });

    test('bozuk satır null döner', () {
      expect(AlertEvent.tryFromJson({'id': '1'}), isNull);
      expect(AlertEvent.tryFromJson(row('1', 'major_interaction', 'tarih-degil')), isNull);
    });

    test('hasta adı okunur', () {
      final e = AlertEvent.tryFromJson(
          row('1', 'unconfirmed_dose', '2026-12-04T09:00:00Z', patient: 'Ayşe'))!;
      expect(e.patientName, 'Ayşe');
    });
  });

  group('AlertService', () {
    test('olaylar yeniden eskiye sıralanır, bozuk satır atlanır', () async {
      final service = AlertService(
        source: _FakeSource([
          row('eski', 'unconfirmed_dose', '2026-12-01T09:00:00Z'),
          {'id': 'bozuk'},
          row('yeni', 'major_interaction', '2026-12-04T09:00:00Z'),
        ]),
      );
      final r = await service.loadHistory();
      expect(r.isFailed, isFalse);
      expect(r.events.map((e) => e.id), ['yeni', 'eski']);
    });

    test('aynı olay iki yakın için iki satır olsa da hastaya bir kez gösterilir',
        () async {
      final service = AlertService(
        source: _FakeSource([
          row('y1', 'unconfirmed_dose', '2026-12-04T09:00:00Z',
              eventKey: 'unconfirmed_dose:m1:2026-12-04'),
          row('y2', 'unconfirmed_dose', '2026-12-04T09:00:00Z',
              eventKey: 'unconfirmed_dose:m1:2026-12-04'),
          row('y3', 'major_interaction', '2026-12-03T09:00:00Z',
              eventKey: 'major_interaction:a:b'),
        ]),
      );
      final r = await service.loadHistory();
      expect(r.events, hasLength(2));
      expect(r.events.map((e) => e.eventKey),
          ['unconfirmed_dose:m1:2026-12-04', 'major_interaction:a:b']);
    });

    test('event_key yoksa satırlar birleştirilmez, hiçbir olay gizlenmez',
        () async {
      final service = AlertService(
        source: _FakeSource([
          row('a', 'unconfirmed_dose', '2026-12-04T09:00:00Z'),
          row('b', 'unconfirmed_dose', '2026-12-04T09:00:00Z'),
          row('c', 'unconfirmed_dose', '2026-12-04T09:00:00Z', eventKey: '  '),
        ]),
      );
      final r = await service.loadHistory();
      expect(r.events.map((e) => e.id), containsAll(['a', 'b', 'c']));
      expect(r.events, hasLength(3));
    });

    test('aynı event_key farklı hastalarda ayrı olay sayılır', () async {
      final service = AlertService(
        source: _FakeSource([
          row('1', 'unconfirmed_dose', '2026-12-04T09:00:00Z',
              eventKey: 'k', patientId: 'p1'),
          row('2', 'unconfirmed_dose', '2026-12-04T09:00:00Z',
              eventKey: 'k', patientId: 'p2'),
        ]),
      );
      final r = await service.loadHistory();
      expect(r.events, hasLength(2));
    });

    test('ağ hatası istisna fırlatmaz, "alınamadı" döner', () async {
      final r = await AlertService(source: _FakeSource([], fail: true)).loadHistory();
      expect(r.isFailed, isTrue);
      expect(r.events, isEmpty);
    });
  });

  test('formatAlertTime: bugün, dün ve tarih', () {
    final now = DateTime(2026, 12, 4, 12);
    expect(formatAlertTime(DateTime(2026, 12, 4, 9, 5), now), 'Bugün 09:05');
    expect(formatAlertTime(DateTime(2026, 12, 3, 18, 30), now), 'Dün 18:30');
    expect(formatAlertTime(DateTime(2026, 12, 1, 14, 0), now), '01.12.2026 14:00');
  });

  group('AlertHistoryPage', () {
    Future<void> pump(WidgetTester tester, AlertSource source) async {
      await tester.binding.setSurfaceSize(const Size(480, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        home: AlertHistoryPage(service: AlertService(source: source)),
      ));
      await tester.pumpAndSettle();
    }

    String allText(WidgetTester tester) => tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join(' | ')
        .toLowerCase();

    testWidgets('olaylar ikon ve başlıkla, yeniden eskiye listelenir', (tester) async {
      await pump(
        tester,
        _FakeSource([
          row('a', 'unconfirmed_dose', '2026-12-01T09:00:00Z', patient: 'Ayşe'),
          row('b', 'major_interaction', '2026-12-04T09:00:00Z', msg: 'A ile B arasında kural var.'),
        ]),
      );
      expect(find.text('Ciddi etkileşim uyarısı'), findsOneWidget);
      expect(find.text('Doz alımı onaylanmadı'), findsOneWidget);
      expect(find.byIcon(Icons.report_rounded), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.textContaining('Ayşe'), findsOneWidget);

      final yB = tester.getTopLeft(find.byKey(const Key('alert_tile_b'))).dy;
      final yA = tester.getTopLeft(find.byKey(const Key('alert_tile_a'))).dy;
      expect(yB < yA, isTrue, reason: 'yeni olay üstte olmalı');
    });

    testWidgets('etkileşim uyarısında eczacı notu var, güvenlik garantisi yok', (tester) async {
      await pump(tester, _FakeSource([row('b', 'major_interaction', '2026-12-04T09:00:00Z')]));
      expect(find.textContaining('eczacınıza veya hekiminize danışın'), findsWidgets);
      final text = allText(tester);
      expect(text.contains('güvenli'), isFalse, reason: text);
      expect(text.contains('etkileşim yok'), isFalse, reason: text);
    });

    testWidgets('onaylanmayan doz "alınmadı" demez', (tester) async {
      await pump(tester, _FakeSource([row('a', 'unconfirmed_dose', '2026-12-04T09:00:00Z')]));
      expect(find.textContaining('alınmadığı anlamına gelmez'), findsOneWidget);
      expect(allText(tester).contains('alınmadı.'), isFalse);
    });

    testWidgets('boş liste açıklanır', (tester) async {
      await pump(tester, _FakeSource([]));
      expect(find.byKey(const Key('alert_history_empty')), findsOneWidget);
      expect(find.text('Henüz kayıtlı bir uyarı yok.'), findsOneWidget);
    });

    testWidgets('hata durumunda mesaj ve "Yeniden Dene" çalışır', (tester) async {
      final source = _FakeSource([], fail: true);
      await pump(tester, source);
      expect(find.byKey(const Key('alert_history_error')), findsOneWidget);

      source
        ..fail = false
        ..rows = [row('a', 'unconfirmed_dose', '2026-12-04T09:00:00Z')];
      await tester.tap(find.byKey(const Key('alert_history_retry')));
      await tester.pumpAndSettle();
      expect(source.calls, 2);
      expect(find.text('Doz alımı onaylanmadı'), findsOneWidget);
    });

    testWidgets('izin kaldırılınca (RLS boş döndürür) eski olaylar görünmez', (tester) async {
      // İzni sunucu uygular: can_view_patient() false olunca satır gelmez.
      // Ekran önbellek tutmadığı için yeniden açılışta liste boş görünür.
      await pump(tester, _FakeSource([]));
      expect(find.byType(Container).evaluate().where((e) =>
          e.widget.key is ValueKey<String> &&
          (e.widget.key as ValueKey<String>).value.startsWith('alert_tile_')), isEmpty);
      expect(find.byKey(const Key('alert_history_empty')), findsOneWidget);
    });
  });

  testWidgets('Supabase bağlı değilse DEMO olaylar etiketli gösterilir', (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AlertHistoryPage()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('alert_history_demo_label')), findsOneWidget);
    expect(find.text('DEMO'), findsNWidgets(2));
  });
}
