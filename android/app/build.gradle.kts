import java.io.FileInputStream
import java.util.Properties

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

// Sürüm (release) imzası: android/key.properties varsa kalıcı anahtarla imzalanır.
// Bu dosya ve anahtar Git'e girmez (.gitignore); yalnızca Sürüm workflow'u
// GitHub secret'larından oluşturur. Dosya yoksa (yerel `flutter run --release`,
// normal CI) eskisi gibi debug anahtarıyla imzalanır.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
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

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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
