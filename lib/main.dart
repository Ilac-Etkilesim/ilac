import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'ui/medication_app.dart';
import 'services/alert_push_bridge.dart';
import 'services/auth_service.dart';
import 'services/firebase_push_token_provider.dart';
import 'services/notification_service.dart';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const url = String.fromEnvironment('SUPABASE_URL');
  const publishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  // Demo, Supabase olmadan açılır.
  // Hatalı/bozuk URL-anahtar verilirse bile DEMO ekranı açılabilsin diye hata yutuluyor.
  if (url.isNotEmpty && publishableKey.isNotEmpty) {
    try {
      await Supabase.initialize(
        url: url,
        publishableKey: publishableKey,
      );
    } catch (e) {
      debugPrint('Supabase başlatılamadı, DEMO modunda devam ediliyor: $e');
    }
  } else {
    // En sık karşılaşılan durum: uygulama anahtarsız başlatıldığı için
    // sessizce DEMO modunda açılır. Nedeni görünür olsun diye yazılıyor.
    debugPrint(
      'SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY verilmedi, DEMO modunda '
      'açılıyor. Bağlanmak için: '
      'flutter run --dart-define-from-file=dart_define.json',
    );
  }
  // Firebase yalnızca bildirim (FCM) için gerekiyor. Başlatılamazsa — ör.
  // google-services.json olmadan derlenmiş APK — uygulama DEMO/Supabase
  // akışıyla normal çalışmaya devam eder; yalnızca cihaz kaydı yapılmaz.
  await initializeFirebase();

  try {
    await NotificationService.instance.initialize();
  } catch (e) {
    debugPrint('Bildirim servisi başlatılamadı: $e');
  }

  // Yakın uyarılarının FCM köprüsü (Issue #74). Arayüzden önce kurulur:
  // uygulama bildirime dokunularak kapalıdan açıldıysa o mesaj burada
  // okunur ve ilk ekran onu görebilsin diye beklenir.
  try {
    await AlertPushBridge(hasSession: () => const AuthService().isAuthenticated).start();
  } catch (e) {
    debugPrint('Bildirim köprüsü kurulamadı: $e');
  }

  runApp(const MedicationApp());
}
