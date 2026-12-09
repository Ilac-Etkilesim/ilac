import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/models/caregiver_link.dart';
import 'package:ilac_yakinlik_takip/services/caregiver_management_service.dart';
import 'package:ilac_yakinlik_takip/ui/caregiver_management_page.dart';
import 'package:ilac_yakinlik_takip/ui/medication_app.dart';
import 'package:ilac_yakinlik_takip/ui/patient_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/mock_pending_notifications.dart';

class _FakeCaregiverManagementSource implements CaregiverManagementSource {
  _FakeCaregiverManagementSource({
    List<Map<String, dynamic>>? initialRows,
    this.inviteResponse,
    this.fetchError,
    this.inviteError,
    this.revokeError,
  }) : rows = List<Map<String, dynamic>>.from(initialRows ?? const []);

  List<Map<String, dynamic>> rows;
  dynamic inviteResponse;
  Object? fetchError;
  Object? inviteError;
  Object? revokeError;

  int fetchCalls = 0;
  int inviteCalls = 0;
  final List<String> revokedIds = [];

  /// Doluysa bir sonraki liste isteği, satırların o anki kopyasını alıp bu
  /// tamamlanana kadar bekler (yavaş ağda eski yanıt).
  Completer<void>? holdNextFetch;

  /// Sunucu izni geri aldı ama yanıt kayboldu: satır silinir, yine de hata.
  bool revokeAppliedDespiteError = false;

  @override
  Future<List<Map<String, dynamic>>> fetchLinkedCaregivers() async {
    fetchCalls++;
    if (fetchError != null) throw fetchError!;
    final snapshot = List<Map<String, dynamic>>.from(rows);
    final hold = holdNextFetch;
    if (hold != null) {
      holdNextFetch = null;
      await hold.future;
    }
    return snapshot;
  }

  @override
  Future<dynamic> createCaregiverInvite() async {
    inviteCalls++;
    if (inviteError != null) throw inviteError!;
    return inviteResponse;
  }

  @override
  Future<void> revokeCaregiverLink(CaregiverLink link) async {
    if (revokeError != null) {
      if (revokeAppliedDespiteError) {
        rows.removeWhere((row) => row['id'] == link.id);
      }
      throw revokeError!;
    }
    revokedIds.add(link.id);
    rows.removeWhere((row) => row['id'] == link.id);
  }
}

Map<String, dynamic> _linkRow(
  String id, {
  String caregiverId = 'c1',
  String? name = 'Ahmet Yılmaz',
  String createdAt = '2026-12-05T10:30:00Z',
}) =>
    {
      'id': id,
      'caregiver_id': caregiverId,
      'created_at': createdAt,
      if (name != null) 'caregiver': {'display_name': name},
    };

void main() {
  group('CaregiverInvite ve CaregiverLink modelleri', () {
    test('CaregiverInvite.tryFromRpcResponse Map ve tek satırlık List okur', () {
      final fromMap = CaregiverInvite.tryFromRpcResponse({
        'code': ' K7M9P2 ',
        'expires_at': '2026-12-07T18:30:00Z',
      });
      expect(fromMap, isNotNull);
      expect(fromMap!.code, 'K7M9P2');

      final fromList = CaregiverInvite.tryFromRpcResponse([
        {
          'invite_code': 'AB12CD',
          'valid_until': '2026-12-07T19:00:00Z',
        },
      ]);
      expect(fromList, isNotNull);
      expect(fromList!.code, 'AB12CD');
    });

    test('CaregiverInvite.tryFromRpcResponse eksik veya bozuk veride null döner',
        () {
      expect(CaregiverInvite.tryFromRpcResponse(null), isNull);
      expect(CaregiverInvite.tryFromRpcResponse({'code': ''}), isNull);
      expect(
        CaregiverInvite.tryFromRpcResponse({
          'code': 'ABC123',
          'expires_at': 'tarih-degil',
        }),
        isNull,
      );
    });

    test('CaregiverLink.tryFromJson ad ve bağlantı tarihini okur, boş adda varsayılan kullanır',
        () {
      final link = CaregiverLink.tryFromJson(_linkRow('l1', name: 'Ayşe Demir'));
      expect(link, isNotNull);
      expect(link!.id, 'l1');
      expect(link.caregiverName, 'Ayşe Demir');

      final unnamed = CaregiverLink.tryFromJson(_linkRow('l2', name: '  '));
      expect(unnamed, isNotNull);
      expect(unnamed!.caregiverName, 'İsimsiz Yakın');

      expect(CaregiverLink.tryFromJson({'id': 'l3'}), isNull);
    });

    test('list_my_caregivers() satırını okur (link_id, caregiver_display_name, accepted_at)',
        () {
      final link = CaregiverLink.tryFromJson({
        'link_id': 'l9',
        'caregiver_id': 'c9',
        'caregiver_display_name': 'Ayşe Demir',
        'status': 'active',
        'created_at': '2026-12-01T08:00:00Z',
        'accepted_at': '2026-12-05T10:30:00Z',
        'revoked_at': null,
      });
      expect(link, isNotNull);
      expect(link!.id, 'l9');
      expect(link.caregiverName, 'Ayşe Demir');
      expect(link.connectedAt, DateTime.parse('2026-12-05T10:30:00Z').toLocal());
    });

    test('sunucu hata kodları anlaşılır Türkçe metne çevrilir', () {
      final limit = CaregiverManagementService.mapInviteError(
          Exception('PostgrestException(message: davet_siniri, code: P0001)'));
      expect(limit, contains('en fazla 3'));

      final notFound = CaregiverManagementService.mapRevokeError(
          Exception('PostgrestException(message: baglanti_bulunamadi, code: 42501)'));
      expect(notFound, contains('bulunamadı'));
      expect(notFound.toLowerCase(), isNot(contains('geri alındı')));
    });

    test('formatInviteExpiry ve formatConnectionDate okunur Türkçe üretir', () {
      final now = DateTime(2026, 12, 7, 14, 0);
      expect(
        formatInviteExpiry(DateTime(2026, 12, 7, 14, 15), now),
        contains('15 dakika geçerli'),
      );
      expect(
        formatInviteExpiry(DateTime(2026, 12, 7, 13, 55), now),
        contains('Süresi doldu'),
      );
      expect(
        formatConnectionDate(DateTime(2026, 12, 7, 9, 5), now),
        'Bugün 09:05',
      );
      expect(
        formatConnectionDate(DateTime(2026, 12, 6, 16, 45), now),
        'Dün 16:45',
      );
      expect(
        formatConnectionDate(DateTime(2026, 12, 1, 11, 20), now),
        '01.12.2026 11:20',
      );
    });
  });

  group('CaregiverManagementService', () {
    test('bağlı yakınlar yeniden eskiye sıralanır', () async {
      final source = _FakeCaregiverManagementSource(
        initialRows: [
          _linkRow('eski', name: 'Eski Yakın', createdAt: '2026-12-01T09:00:00Z'),
          _linkRow('yeni', name: 'Yeni Yakın', createdAt: '2026-12-06T09:00:00Z'),
        ],
      );
      final service = CaregiverManagementService(source: source);
      final result = await service.loadLinkedCaregivers();

      expect(result.isFailed, isFalse);
      expect(result.links.map((l) => l.id), ['yeni', 'eski']);
    });

    test('ağ hatasında revokeLink asla "geri alındı" mesajı döndürmez', () async {
      final link = CaregiverLink(
        id: 'l1',
        caregiverId: 'c1',
        caregiverName: 'Ahmet',
        connectedAt: DateTime(2026, 12, 5, 10),
      );
      final errors = [
        Exception('SocketException: Failed host lookup'),
        Exception('PGRST202: Could not find the function revoke_caregiver_link'),
        Exception('permission denied'),
        Exception('bilinmeyen hata'),
      ];

      for (final err in errors) {
        final service = CaregiverManagementService(
          source: _FakeCaregiverManagementSource(revokeError: err),
        );
        final res = await service.revokeLink(link);
        expect(res.isOk, isFalse);
        expect(
          res.error!.toLowerCase(),
          isNot(contains('geri alındı')),
          reason: 'Hata mesajı yanıltıcı olmamalı: ${res.error}',
        );
      }
    });

    test('ağ hatasında iznin durumu bilinmediği söylenir, "değiştirilmedi" denmez',
        () {
      final msg = CaregiverManagementService.mapRevokeError(
          Exception('SocketException: Failed host lookup'));
      expect(msg, contains('doğrulayamadık'));
      expect(msg, isNot(contains('değiştirilmedi')));
      expect(msg, isNot(contains('hâlâ aktif')));
    });

    test('okunamayan satır sessizce atlanmaz, liste hata döner', () async {
      final service = CaregiverManagementService(
        source: _FakeCaregiverManagementSource(initialRows: [
          _linkRow('l1', name: 'Ayşe Demir'),
          {'caregiver_id': 'c2', 'created_at': '2026-12-05T10:30:00Z'},
        ]),
      );
      final res = await service.loadLinkedCaregivers();
      expect(res.isFailed, isTrue);
      expect(res.links, isEmpty);
      expect(res.error, CaregiverManagementService.unexpectedResponseMessage);
    });

    test('kaynak beklenmeyen biçim bildirirse liste hata döner', () async {
      final service = CaregiverManagementService(
        source: _FakeCaregiverManagementSource(
          fetchError: const FormatException('status yok'),
        ),
      );
      final res = await service.loadLinkedCaregivers();
      expect(res.isFailed, isTrue);
      expect(res.error, CaregiverManagementService.unexpectedResponseMessage);
    });

    test('Supabase yapılandırılmamışken DEMO modu döner', () async {
      const service = CaregiverManagementService();
      final links = await service.loadLinkedCaregivers();
      final invite = await service.createInvite();

      expect(links.isDemo, isTrue);
      expect(links.links, isNotEmpty);
      expect(invite.isDemo, isTrue);
      expect(invite.invite, isNotNull);
    });
  });

  group('CaregiverManagementPage', () {
    Future<void> pumpPage(
      WidgetTester tester,
      _FakeCaregiverManagementSource source,
    ) async {
      await tester.binding.setSurfaceSize(const Size(480, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: CaregiverManagementPage(
            service: CaregiverManagementService(source: source),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    String allVisibleText(WidgetTester tester) => tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join(' | ')
        .toLowerCase();

    testWidgets(
      'gizlilik cümlesi, davet oluşturma + süre gösterimi ve kopyalama çalışır',
      (tester) async {
        String? copiedText;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );

        final expiresAt =
            DateTime.now().toUtc().add(const Duration(minutes: 15));
        final source = _FakeCaregiverManagementSource(
          inviteResponse: {
            'code': 'YKN-9421',
            'expires_at': expiresAt.toIso8601String(),
          },
        );

        await pumpPage(tester, source);

        expect(
          find.textContaining('Yalnızca doz onaylarınızı görür'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('caregiver_list_empty')), findsOneWidget);

        final inviteButton = find.byKey(const Key('create_invite_button'));
        expect(
          tester.getSize(inviteButton).height,
          greaterThanOrEqualTo(48.0),
        );

        await tester.tap(inviteButton);
        await tester.pumpAndSettle();

        expect(source.inviteCalls, 1);
        expect(find.byKey(const Key('invite_code_card')), findsOneWidget);
        expect(find.text('YKN-9421'), findsOneWidget);
        expect(find.byKey(const Key('invite_expiry_text')), findsOneWidget);
        expect(find.textContaining('geçerli'), findsOneWidget);

        final copyButton = find.byKey(const Key('copy_invite_button'));
        expect(tester.getSize(copyButton).height, greaterThanOrEqualTo(48.0));
        await tester.tap(copyButton);
        await tester.pumpAndSettle();

        expect(copiedText, 'YKN-9421');
        expect(find.text('Davet kodu kopyalandı.'), findsOneWidget);
      },
    );

    testWidgets(
      'davet süresi ekranda geri sayar ve süre dolunca "Süresi doldu" yazar',
      (tester) async {
        // Gerçek saat yerine elle ilerletilen saat: 30 saniyelik sayaç
        // her tetiklendiğinde metin bu saate göre yeniden hesaplanır.
        var simdi = DateTime(2026, 12, 9, 12, 0);
        final expiresAt = simdi.add(const Duration(minutes: 10));
        final source = _FakeCaregiverManagementSource(
          inviteResponse: {
            'code': 'ABCD-2345',
            'expires_at': expiresAt.toUtc().toIso8601String(),
          },
        );

        await tester.binding.setSurfaceSize(const Size(480, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: CaregiverManagementPage(
              service: CaregiverManagementService(source: source),
              now: () => simdi,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('create_invite_button')));
        await tester.pumpAndSettle();

        final sureKutusu = find.byKey(const Key('invite_expiry_text'));
        String sureMetni() => tester.widget<Text>(sureKutusu).data!;

        final qr = find.byKey(const Key('invite_qr_image'));
        final copy = find.byKey(const Key('copy_invite_button'));
        expect(qr, findsOneWidget);
        expect(sureMetni(), startsWith('10 dakika geçerli'));

        // Saat ilerledi ama sayaç henüz tetiklenmedi: metin değişmez.
        simdi = simdi.add(const Duration(minutes: 4));
        await tester.pump();
        expect(sureMetni(), startsWith('10 dakika geçerli'));

        // 30 saniyelik sayaç tetiklenince metin güncellenir.
        await tester.pump(const Duration(seconds: 30));
        expect(sureMetni(), startsWith('6 dakika geçerli'));

        simdi = expiresAt.subtract(const Duration(seconds: 20));
        await tester.pump(const Duration(seconds: 30));
        expect(sureMetni(), startsWith('1 dakikadan az kaldı'));

        simdi = expiresAt.subtract(const Duration(milliseconds: 1));
        await tester.pump(const Duration(milliseconds: 19999));
        expect(qr, findsOneWidget);

        simdi = expiresAt;
        await tester.pump(const Duration(milliseconds: 1));
        expect(qr, findsNothing);
        expect(tester.widget<OutlinedButton>(copy).onPressed, isNull);
        expect(sureMetni(), startsWith('Süresi doldu'));

        // Süre dolduktan sonra metin sabit kalır.
        await tester.pump(const Duration(minutes: 5));
        expect(sureMetni(), startsWith('Süresi doldu'));
      },
    );

    testWidgets('bağlı yakınlar ad ve bağlantı tarihiyle listelenir',
        (tester) async {
      final source = _FakeCaregiverManagementSource(
        initialRows: [
          _linkRow('l1', name: 'Mehmet Öz', createdAt: '2026-12-03T11:15:00Z'),
          _linkRow('l2', name: 'Fatma Kaya', createdAt: '2026-12-01T08:00:00Z'),
        ],
      );

      await pumpPage(tester, source);

      expect(find.text('Mehmet Öz'), findsOneWidget);
      expect(find.text('Fatma Kaya'), findsOneWidget);
      expect(find.textContaining('Bağlantı tarihi:'), findsNWidgets(2));
    });

    testWidgets(
      '"İzni geri al" onay sorusuyla çalışır; vazgeçince listeden kalkmaz, onaylayınca kalkar',
      (tester) async {
        final source = _FakeCaregiverManagementSource(
          initialRows: [
            _linkRow('l1', name: 'Mehmet Öz'),
          ],
        );

        await pumpPage(tester, source);

        final revokeButton = find.byKey(const Key('revoke_link_l1'));
        expect(tester.getSize(revokeButton).height, greaterThanOrEqualTo(48.0));

        // 1) İptal (Vazgeç) senaryosu
        await tester.tap(revokeButton);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('revoke_confirm_dialog')), findsOneWidget);
        expect(
          find.textContaining('Mehmet Öz adlı yakının izni geri alınsın mı?'),
          findsOneWidget,
        );

        final cancelBtn = find.byKey(const Key('revoke_cancel_button'));
        final confirmBtn = find.byKey(const Key('revoke_confirm_button'));
        expect(tester.getSize(cancelBtn).height, greaterThanOrEqualTo(48.0));
        expect(tester.getSize(confirmBtn).height, greaterThanOrEqualTo(48.0));

        await tester.tap(cancelBtn);
        await tester.pumpAndSettle();

        expect(source.revokedIds, isEmpty);
        expect(find.byKey(const Key('caregiver_link_l1')), findsOneWidget);

        // 2) Onaylama senaryosu
        await tester.tap(revokeButton);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('revoke_confirm_button')));
        await tester.pumpAndSettle();

        expect(source.revokedIds, ['l1']);
        expect(find.byKey(const Key('caregiver_link_l1')), findsNothing);
        expect(find.byKey(const Key('caregiver_list_empty')), findsOneWidget);
        expect(find.text('Mehmet Öz için izin geri alındı.'), findsOneWidget);
      },
    );

    testWidgets(
      'ağ hatasında "geri alındı" denmez ve yakın listeden kaldırılmaz',
      (tester) async {
        final source = _FakeCaregiverManagementSource(
          initialRows: [_linkRow('l1', name: 'Mehmet Öz')],
          revokeError: Exception('SocketException: Failed host lookup'),
        );

        await pumpPage(tester, source);

        await tester.tap(find.byKey(const Key('revoke_link_l1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('revoke_confirm_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('caregiver_link_l1')), findsOneWidget);
        expect(find.byKey(const Key('revoke_error_banner')), findsOneWidget);
        expect(
          allVisibleText(tester).contains('geri alındı'),
          isFalse,
          reason: 'Ağ hatasında "geri alındı" ifadesi asla görünmemeli',
        );
      },
    );

    testWidgets(
      'okunamayan yanıtta "Henüz bağlı bir yakınınız yok" gösterilmez',
      (tester) async {
        final source = _FakeCaregiverManagementSource(initialRows: [
          {'caregiver_id': 'c2', 'created_at': '2026-12-05T10:30:00Z'},
        ]);

        await pumpPage(tester, source);

        expect(find.byKey(const Key('caregiver_list_error')), findsOneWidget);
        expect(find.text('Henüz bağlı bir yakınınız yok.'), findsNothing);
      },
    );

    testWidgets(
      'izin geri alındıktan sonra sonuçlanan eski yenileme yakını geri getirmez',
      (tester) async {
        final source = _FakeCaregiverManagementSource(
          initialRows: [_linkRow('l1', name: 'Mehmet Öz')],
        );
        await pumpPage(tester, source);

        // Onay penceresi açıkken bir yenileme başlar; yanıtı (l1 hâlâ
        // listede) gecikiyor.
        await tester.tap(find.byKey(const Key('revoke_link_l1')));
        await tester.pumpAndSettle();
        final hold = Completer<void>();
        source.holdNextFetch = hold;
        // Kullanıcının aşağı çekip yenilemesiyle aynı çağrı (animasyonsuz).
        unawaited(
          tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh(),
        );
        await tester.pump();
        expect(source.fetchCalls, 2);

        // İzin geri alma, eski yenilemeden önce sonuçlanıyor.
        await tester.tap(find.byKey(const Key('revoke_confirm_button')));
        await tester.pump(const Duration(milliseconds: 500));
        expect(source.revokedIds, ['l1']);
        expect(find.byKey(const Key('caregiver_link_l1')), findsNothing);

        // Eski yanıt şimdi geliyor.
        hold.complete();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('caregiver_link_l1')), findsNothing);
      },
    );

    testWidgets(
      'sunucu işlemi yapmış ama yanıt kaybolmuşsa yenilenen listede eski hata kalmaz',
      (tester) async {
        final source = _FakeCaregiverManagementSource(
          initialRows: [_linkRow('l1', name: 'Mehmet Öz')],
          revokeError: Exception('SocketException: Connection reset'),
        )..revokeAppliedDespiteError = true;

        await pumpPage(tester, source);

        await tester.tap(find.byKey(const Key('revoke_link_l1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('revoke_confirm_button')));
        await tester.pumpAndSettle();

        // Hatadan sonra liste kendiliğinden yenilendi: yakın artık yok,
        // ona ait hata kutusu da kalmadı.
        expect(source.fetchCalls, 2);
        expect(find.byKey(const Key('caregiver_link_l1')), findsNothing);
        expect(find.byKey(const Key('revoke_error_banner')), findsNothing);
      },
    );

    testWidgets('davet oluşturma ağ hatasında hata gösterilir, sahte kod çıkmaz',
        (tester) async {
      final source = _FakeCaregiverManagementSource(
        inviteError: Exception('SocketException: Network is unreachable'),
      );

      await pumpPage(tester, source);

      await tester.tap(find.byKey(const Key('create_invite_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('invite_error_banner')), findsOneWidget);
      expect(find.byKey(const Key('invite_code_card')), findsNothing);
    });

    testWidgets('liste yükleme hatasında Yeniden Dene (en az 48px) çalışır',
        (tester) async {
      final source = _FakeCaregiverManagementSource(
        fetchError: Exception('SocketException: timeout'),
      );

      await pumpPage(tester, source);

      final retryButton = find.byKey(const Key('caregiver_list_retry'));
      expect(find.byKey(const Key('caregiver_list_error')), findsOneWidget);
      expect(tester.getSize(retryButton).height, greaterThanOrEqualTo(48.0));

      source
        ..fetchError = null
        ..rows = [_linkRow('l9', name: 'Zeynep Ak')];

      await tester.tap(retryButton);
      await tester.pumpAndSettle();

      expect(source.fetchCalls, 2);
      expect(find.text('Zeynep Ak'), findsOneWidget);
    });

    testWidgets('HomeShell ve PatientPage üzerinden Yakın Yönetimi ekranı açılır',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      mockPendingNotifications(tester);
      await tester.binding.setSurfaceSize(const Size(480, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final source = _FakeCaregiverManagementSource(
        initialRows: [_linkRow('l1', name: 'Ayşe Can')],
      );
      await tester.pumpWidget(
        MedicationApp(
          caregiverManagementService:
              CaregiverManagementService(source: source),
        ),
      );
      await tester.pumpAndSettle();

      final appBarBtn = find.byKey(const Key('open_caregiver_management'));
      expect(tester.getSize(appBarBtn).height, greaterThanOrEqualTo(48.0));

      // #89'dan sonra hasta ekranı uzun bir liste; düğme görünene kadar kaydır.
      final patientBtn =
          find.byKey(const Key('patient_manage_caregivers_button'));
      await tester.scrollUntilVisible(
        patientBtn,
        300,
        scrollable: find
            .descendant(
              of: find.byType(PatientPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.getSize(patientBtn).height, greaterThanOrEqualTo(48.0));

      await tester.tap(appBarBtn);
      await tester.pumpAndSettle();

      expect(find.byType(CaregiverManagementPage), findsOneWidget);
      expect(find.text('Ayşe Can'), findsOneWidget);
    });
  });

  testWidgets('Supabase bağlı değilse DEMO etiketi ve örnek yakın gösterilir',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: CaregiverManagementPage()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('caregiver_mgmt_demo_label')), findsOneWidget);
    expect(find.text('Örnek Yakın 1'), findsOneWidget);
  });

  testWidgets('DEMO modunda izin geri alma bildirimi DEMO etiketlidir',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: CaregiverManagementPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('revoke_link_demo-link-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('revoke_confirm_button')));
    await tester.pump();

    expect(find.textContaining('DEMO:'), findsOneWidget);
    expect(find.text('Örnek Yakın 1 için izin geri alındı.'), findsNothing);
  });
}
