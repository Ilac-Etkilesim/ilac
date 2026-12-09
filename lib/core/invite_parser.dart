const String inviteQrPrefix = 'ILAC-INVITE:';

String? normalizeInviteCode(String raw) {
  final code = raw
      .trim()
      .toUpperCase()
      .replaceAll(RegExp(r'[\s-]'), '');

  if (!RegExp(r'^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}$')
      .hasMatch(code)) {
    return null;
  }

  return '${code.substring(0, 4)}-${code.substring(4)}';
}

String? buildInviteQrPayload(String code) {
  final normalized = normalizeInviteCode(code);

  if (normalized == null) return null;

  return '$inviteQrPrefix$normalized';
}

String? parseInviteQr(String raw) {
  final value = raw.trim();

  if (!value.startsWith(inviteQrPrefix)) {
    return null;
  }

  return normalizeInviteCode(
    value.substring(inviteQrPrefix.length),
  );
}