plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "it.unisa.cenato.cenato"
    // flutter_local_notifications e androidx.core richiedono compileSdk 37.
    // targetSdk resta quello predefinito di Flutter.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Richiesto da flutter_local_notifications (notifiche programmate).
        isCoreLibraryDesugaringEnabled = true
    }

    // Con Flutter 3.50.0 il filtro predefinito di AGP (".*") scarta dall'APK
    // i file che iniziano con un punto, quindi anche .env (flutter/flutter#196444).
    // Stesso elenco predefinito, senza ".*" e "<dir>_*".
    androidResources {
        ignoreAssetsPattern = "!.svn:!.git:!.ds_store:!*.scc:!CVS:!thumbs.db:!picasa.ini:!*~"
    }

    defaultConfig {
        // Identificativo definitivo dell'app (docs/build-android.md).
        applicationId = "it.unisa.cenato.cenato"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Versione presa da pubspec.yaml (version: 1.0.0+1).
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Scelta per la demo d'esame (docs/build-android.md): l'APK di
            // release è firmato con la chiave di debug, così si installa
            // direttamente sul telefono senza keystore nel repository. Per una
            // pubblicazione sullo store serve una chiave di firma propria,
            // da tenere fuori da Git (key.properties è già ignorato).
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
