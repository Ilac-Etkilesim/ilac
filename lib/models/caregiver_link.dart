import 'package:flutter/foundation.dart';

/// Hastanın yakınıyla paylaşmak üzere ürettiği tek kullanımlık davet kodu
/// (Issue #100, S6-02 `create_caregiver_invite()` sözleşmesi).
@immutable
class CaregiverInvite {
  const CaregiverInvite({
    required this.code,
    required this.expiresAt,
    this.isDemo = false,
  });

  final String code;
  final DateTime expiresAt;
  final bool isDemo;

  /// Sunucudan gelen `jsonb` nesnesini veya tek satırlık tablo listesini ayrıştırır.
  /// Eksik veya bozuk veride `null` döner.
  static CaregiverInvite? tryFromRpcResponse(dynamic raw) {
    Map<String, dynamic>? map;
    if (raw is Map) {
      map = Map<String, dynamic>.from(raw);
    } else if (raw is List && raw.isNotEmpty && raw.first is Map) {
      map = Map<String, dynamic>.from(raw.first as Map);
    }
    if (map == null) return null;

    final rawCode = map['code'] ?? map['invite_code'];
    if (rawCode is! String || rawCode.trim().isEmpty) return null;

    final rawExpiry = map['expires_at'] ?? map['valid_until'];
    final parsedExpiry =
        rawExpiry == null ? null : DateTime.tryParse('$rawExpiry');
    if (parsedExpiry == null) return null;

    return CaregiverInvite(
      code: rawCode.trim(),
      expiresAt: parsedExpiry.toLocal(),
    );
  }
}

/// Hastaya aktif olarak bağlı bir yakın kaydı (`caregiver_links` + `profiles`).
@immutable
class CaregiverLink {
  const CaregiverLink({
    required this.id,
    required this.caregiverId,
    required this.caregiverName,
    required this.connectedAt,
    this.isDemo = false,
  });

  final String id;
  final String caregiverId;
  final String caregiverName;
  final DateTime connectedAt;
  final bool isDemo;

  static CaregiverLink? tryFromJson(Map<String, dynamic> json) {
    // `list_my_caregivers()` satırı `link_id` ve `caregiver_display_name` taşır.
    final id = json['link_id'] ?? json['id'];
    final caregiverId = json['caregiver_id'];
    if (id is! String || id.trim().isEmpty) return null;
    if (caregiverId is! String || caregiverId.trim().isEmpty) return null;

    final rawDate =
        json['connected_at'] ?? json['accepted_at'] ?? json['created_at'];
    final parsedDate = rawDate == null ? null : DateTime.tryParse('$rawDate');
    if (parsedDate == null) return null;

    final nested = json['caregiver'];
    final rawName = (nested is Map ? nested['display_name'] : null) ??
        json['caregiver_display_name'] ??
        json['caregiver_name'] ??
        json['display_name'];
    final cleanName =
        rawName is String && rawName.trim().isNotEmpty ? rawName.trim() : null;

    return CaregiverLink(
      id: id.trim(),
      caregiverId: caregiverId.trim(),
      caregiverName: cleanName ?? 'İsimsiz Yakın',
      connectedAt: parsedDate.toLocal(),
    );
  }
}

/// Davet kodunun kalan süresini ve son geçerlilik saatini kullanıcıya okunur
/// Türkçe metin olarak üretir.
String formatInviteExpiry(DateTime expiresAt, [DateTime? now]) {
  final current = now ?? DateTime.now();
  final diff = expiresAt.difference(current);
  String two(int v) => v.toString().padLeft(2, '0');
  final hm = '${two(expiresAt.hour)}:${two(expiresAt.minute)}';

  if (diff.isNegative || diff.inSeconds <= 0) {
    return 'Süresi doldu ($hm)';
  }
  if (diff.inMinutes < 1) {
    return '1 dakikadan az kaldı (Son geçerlilik: $hm)';
  }
  if (diff.inHours < 1) {
    final minutes = diff.inMinutes;
    return '$minutes dakika geçerli (Son geçerlilik: $hm)';
  }
  if (diff.inHours < 24) {
    final hours = diff.inHours;
    final remMin = diff.inMinutes % 60;
    final durText = remMin == 0 ? '$hours saat' : '$hours saat $remMin dakika';
    return '$durText geçerli (Son geçerlilik: $hm)';
  }
  return 'Son geçerlilik: '
      '${two(expiresAt.day)}.${two(expiresAt.month)}.${expiresAt.year} $hm';
}

/// Bağlantı tarihini okunur Türkçe biçimde döndürür.
String formatConnectionDate(DateTime date, [DateTime? now]) {
  final current = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final hm = '${two(date.hour)}:${two(date.minute)}';
  final day = DateTime(date.year, date.month, date.day);
  final today = DateTime(current.year, current.month, current.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Bugün $hm';
  if (diff == 1) return 'Dün $hm';
  return '${two(date.day)}.${two(date.month)}.${date.year} $hm';
}
