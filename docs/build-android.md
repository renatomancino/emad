# Build Android (APK di release)

Scheda Trello: *[MC] Build Android e prove su telefono reale* (fase 6). Requisito: RNF_PA_1. iOS **non** è previsto: serve un Mac, che non abbiamo.

## Configurazione verificata (17/12/2026)

| Voce | Valore | Dove |
|---|---|---|
| Nome sul telefono | **Cenato** (prima era `cenato`) | `android/app/src/main/AndroidManifest.xml`, `android:label` |
| applicationId / namespace | `it.unisa.cenato.cenato` | `android/app/build.gradle.kts` |
| Versione | 1.0.0 (versionCode 1) | `pubspec.yaml`, `version: 1.0.0+1` |
| minSdk / targetSdk | quelli di Flutter (minSdk 24 = Android 7.0; targetSdk 36) | `flutter.minSdkVersion`, `flutter.targetSdkVersion` |
| compileSdk | 37 (richiesto da `flutter_local_notifications` e `androidx.core`) | `build.gradle.kts` |
| Desugaring | attivo (`desugar_jdk_libs` 2.1.4), richiesto dalle notifiche programmate | `build.gradle.kts` |
| Permessi | `INTERNET`, `CAMERA` (fotocamera **non** obbligatoria), `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`. Nessun permesso di posizione, contatti o archivio | `AndroidManifest.xml` |
| Firma | chiave di **debug** (vedi sotto) | `buildTypes.release` |

### Come la build di release legge la configurazione

1. `SUPABASE_URL` e `SUPABASE_ANON_KEY` stanno in `.env`, nella radice del progetto. Il file è ignorato da Git; si crea da `.env.example`.
2. `pubspec.yaml` dichiara `.env` come **asset**, quindi il file entra nell'APK e l'app lo legge all'avvio con `flutter_dotenv` (`lib/core/config/env.dart`).
3. `build.gradle.kts` ridefinisce `ignoreAssetsPattern`. Senza questa modifica, Android Gradle Plugin scarterebbe dall'APK i file che iniziano con un punto, cioè proprio `.env` (problema noto di Flutter 3.50).
4. All'avvio l'app controlla i valori. Si ferma con un messaggio in italiano se `.env` manca, contiene ancora i segnaposto o contiene una chiave segreta (`service_role` / `sb_secret_`).

Nell'APK finisce solo la chiave **pubblica** anon, ed è normale: i dati sono protetti dalle policy RLS (`docs/test-rls.md`), non dal segreto della chiave. La chiave `service_role` non va mai in `.env`.

### Perché la firma è quella di debug

Per la demo d'esame l'APK si installa direttamente sul telefono (sideload). La chiave di debug evita di creare e custodire un keystore. Per pubblicare sul Play Store servirebbe una chiave propria in un `key.properties`. `key.properties`, `*.jks` e `*.keystore` sono già in `.gitignore` e non vanno mai committati.

## Comandi

Prerequisiti: Flutter (la versione in uso dal gruppo), Android SDK con platform 37 e build-tools, JDK 17. Da Android Studio vanno già bene.

```bash
cp .env.example .env
```

Poi inserisci in `.env` l'URL e la chiave **anon** del progetto (Supabase → Project Settings → API).

```bash
flutter pub get
```

```bash
flutter build apk --release
```

Il file prodotto è `build/app/outputs/flutter-apk/app-release.apk`.

### Installazione sul telefono

Con il cavo USB e il debug USB attivo:

```bash
flutter install --release
```

Senza cavo: copia `app-release.apk` sul telefono (Drive, Telegram, cavo) e aprilo. Android chiede di consentire l'installazione da quella app ("origini sconosciute").

## Esito della build in questo ambiente

Prova del 17/12/2026 in un ambiente Linux senza telefono, con Android SDK (platform 37, build-tools 36, NDK 28.2) installato da riga di comando:

- `flutter build apk --release` **riuscito** in circa 6 minuti (il primo build scarica le dipendenze di Gradle): `app-release.apk`, **79,3 MB**, con il codice nativo per `arm64-v8a`, `armeabi-v7a` e `x86_64`.
- Controllo dell'APK con `aapt2 dump badging`: pacchetto `it.unisa.cenato.cenato`, versione 1.0.0, nome **Cenato**. Permessi: quelli del manifest più `VIBRATE`, `ACCESS_NETWORK_STATE` e il permesso interno di AndroidX, aggiunti dai plugin.
- `.env` è dentro l'APK (`assets/flutter_assets/.env`) e contiene solo `SUPABASE_URL` e `SUPABASE_ANON_KEY`.
- **Attenzione**: in quell'ambiente `.env` era la copia di `.env.example`, con i segnaposto. Quell'APK prova che la build funziona, ma all'avvio si fermerebbe con il messaggio "Il file .env contiene ancora i valori di esempio.". L'APK per la demo va costruito sul computer di chi ha il `.env` vero, con i comandi sopra.
- Non provati qui: installazione e uso su un telefono vero (`docs/prova-telefono.md`).

Per ridurre la dimensione si può costruire un APK per architettura: `flutter build apk --release --split-per-abi`. Sui telefoni moderni basta `app-arm64-v8a-release.apk`, di circa un terzo della dimensione.
