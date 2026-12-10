import 'package:ilac_yakinlik_takip/core/invite_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:ilac_yakinlik_takip/models/caregiver_link.dart';
import 'package:ilac_yakinlik_takip/services/caregiver_management_service.dart';
import 'package:ilac_yakinlik_takip/ui/caregiver_management_page.dart';

class _FakeInviteSource implements CaregiverManagementSource {
  _FakeInviteSource({
    required this.code,
    required this.expiresAt,
  });

  final String code;
  final DateTime expiresAt;

  @override
  Future<List<Map<String, dynamic>>> fetchLinkedCaregivers() async {
    return [];
  }

  @override
  Future<dynamic> createCaregiverInvite() async {
    return {
      'code': code,
      'expires_at': expiresAt.toIso8601String(),
    };
  }

  @override
  Future<void> revokeCaregiverLink(CaregiverLink link) async {}
}

void main() {
  Future<void> createInvite(
    WidgetTester tester, {
    String code = 'ABCD-2345',
    bool expired = false,
    bool demo = false,
  }) async {
    await tester.binding.setSurfaceSize(const Size(480, 1800));

    addTearDown(
      () => tester.binding.setSurfaceSize(null),
    );

    final service = demo
        ? const CaregiverManagementService()
        : CaregiverManagementService(
            source: _FakeInviteSource(
              code: code,
              expiresAt: DateTime.now().add(
                Duration(minutes: expired ? -15 : 15),
              ),
            ),
          );

    await tester.pumpWidget(
      MaterialApp(
        home: CaregiverManagementPage(service: service),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const Key('create_invite_button')),
    );

    await tester.pumpAndSettle();
  }

  group('Hasta davet QR gösterimi', () {
    testWidgets(
      'Geçerli davet kodunda QR gösterilir',
      (tester) async {
        await createInvite(tester);

        expect(find.byType(QrImageView), findsOneWidget);
        expect(find.text('ABCD-2345'), findsOneWidget);
      },
    );
    testWidgets(
      'Davet kodundan doğru QR içeriği oluşturulur',
      (tester) async {
        await createInvite(tester);

        expect(find.byType(QrImageView), findsOneWidget);
        expect(buildInviteQrPayload('ABCD-2345'),
        'ILAC-INVITE:ABCD-2345',
         );
      },
    );

    testWidgets(
      'Geçersiz davet kodunda QR gösterilmez',
      (tester) async {
        await createInvite(
          tester,
          code: 'ABCD-IO01',
        );

        expect(find.byType(QrImageView), findsNothing);
      },
    );

    testWidgets(
      'Süresi dolmuş davette QR gösterilmez',
      (tester) async {
        await createInvite(
          tester,
          expired: true,
        );

        expect(find.byType(QrImageView), findsNothing);
      },
    );

    testWidgets(
      'Demo davetinde gerçek QR gösterilmez',
      (tester) async {
        await createInvite(
          tester,
          demo: true,
        );

        expect(
          find.byKey(const Key('invite_code_card')),
          findsOneWidget,
        );

        expect(find.byType(QrImageView), findsNothing);
      },
    );
  });
}