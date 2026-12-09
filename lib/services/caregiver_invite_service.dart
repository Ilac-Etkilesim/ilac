import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/invite_parser.dart';

class AcceptInviteResult {
  const AcceptInviteResult({required this.isOk, required this.message});

  final bool isOk;
  final String message;
}

class CaregiverInviteService {
  const CaregiverInviteService();

  Future<AcceptInviteResult> acceptInvite(String rawCode) async {
    final code = normalizeInviteCode(rawCode);

    if (code == null) {
      return const AcceptInviteResult(
        isOk: false,
        message: 'Geçersiz davet kodu.',
      );
    }

    try {
      final client = Supabase.instance.client;

      if (client.auth.currentUser == null) {
        return const AcceptInviteResult(
          isOk: false,
          message: 'Davet kabul etmek için giriş yapmalısınız.',
        );
      }

      final response = await client.rpc(
        'accept_caregiver_invite',
        params: {'p_code': code},
      );

      if (response is Map) {
        final result = response['result'];

        if (result == 'baglandi') {
          return const AcceptInviteResult(
            isOk: true,
            message: 'Hasta ile yakın bağlantısı kuruldu.',
          );
        }

        if (result == 'zaten_bagli') {
          return const AcceptInviteResult(
            isOk: true,
            message: 'Bu hastaya zaten bağlısınız.',
          );
        }
      }

      return const AcceptInviteResult(
        isOk: false,
        message: 'Bağlantı doğrulanamadı.',
      );
    } on PostgrestException catch (error) {
      final message = error.message.toLowerCase();

      if (message.contains('kendi_davet_kodun')) {
        return const AcceptInviteResult(
          isOk: false,
          message: 'Kendi davet kodunuzu kullanamazsınız.',
        );
      }

      if (message.contains('davet_kodu_gecersiz')) {
        return const AcceptInviteResult(
          isOk: false,
          message: 'Davet kodu geçersiz, kullanılmış veya süresi dolmuş.',
        );
      }

      return const AcceptInviteResult(
        isOk: false,
        message: 'Davet kabul edilemedi. Tekrar deneyin.',
      );
    } catch (_) {
      return const AcceptInviteResult(
        isOk: false,
        message:
            'Bağlantı kurulamadı. Oturumunuzu ve internet bağlantınızı kontrol edin.',
      );
    }
  }
}
