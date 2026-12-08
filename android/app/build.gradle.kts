plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Firebase (#74). google-services eklentisi yalnizca yapilandirma dosyasi
// varsa uygulanir.
//
// Neden kosullu: depo herkese acik oldugu icin google-services.json
// .gitignore'da (istemci API anahtari sizmasin). Eklenti kosulsuz
// uygulansaydi dosyanin bulunmadigi her ortamda -- CI'daki build-apk dahil --
// derleme processDebugGoogleServices adiminda kirilirdi.
//
// Dosya yoksa APK Firebase'siz derlenir: token uretilmez, cihaz kaydi hic
// denenmez ve kullaniciya hata gosterilmez (bkz. PushTokenYok). Bu durum
// sessizce "bildirim calisiyor" gibi gorunmez.
val googleServicesJson = file("google-services.json")
if (googleServicesJson.exists()) {
    apply(plugin = "com.google.gms.google-services")
} else {
    logger.lifecycle(
        "UYARI: android/app/google-services.json yok. APK Firebase'siz " +
            "derleniyor; bu derlemede bildirim (FCM) calismaz."
    )
}

android {
    namespace = "com.ilacetkilesim.yakinliktakip"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications (zamanlanmış hatırlatmalar) eski Android
        // sürümlerinde java.time API'lerini kullanabilmek için desugaring ister;
        // bu satır olmadan Android derlemesi "checkDebugAarMetadata" adımında kırılır.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.ilacetkilesim.yakinliktakip"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // isCoreLibraryDesugaringEnabled ile birlikte zorunlu (flutter_local_notifications).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
