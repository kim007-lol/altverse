# Setup Google Sign-In (dan push token) — apa yang ditaruh di mana

Kondisi hari ini: **tidak ada kredensial**. Tombol Google di layar login/register
disembunyikan karena backend menjawab `GET /api/v1/auth/google/config` →
`{enabled: false}` (atau endpoint-nya 404 / server mati — hasilnya sama: tombol
tidak tampil, tidak ada dialog error). Tidak ada paket Google/Firebase di
`pubspec.yaml`, dan tidak ada perubahan Gradle.

Semua already-built interface ada di:

| File | Isi |
|---|---|
| `lib/core/services/google_auth_client.dart` | kontrak `GoogleAuthClient` + `UnconfiguredGoogleAuthClient` (seam) |
| `lib/core/services/auth_provider.dart` | `googleSignIn()`, `refreshGoogleAuthConfig()`, `googleSignInEnabled`, `_persistSession()` |
| `lib/core/services/push_token_service.dart` | `registerDeviceToken()` (seam token FCM) |
| `lib/features/auth/screens/login_screen.dart` | widget `GoogleAuthSection` (dipakai login & register) |
| `lib/core/constants/api_endpoints.dart` | `googleConfig`, `googleSignIn`, `notificationDeviceToken` |

## 1. Sisi backend (syarat mutlak)

Backend harus mengaktifkan route-nya dan memvalidasi ID token Google:

- `GET /api/v1/auth/google/config` → `{success, data: {enabled: true, client_id: "<oid>..."}}`
- `POST /api/v1/auth/google` body `{"id_token": "<Google ID token>"}` →
  balasan yang **sama bentuknya dengan `auth/login`**: `data.access_token`,
  `data.refresh_token`, `data.user`.

Selama `enabled` false, app tidak akan pernah menampilkan tombolnya.

## 2. `.env` (frontend/.env — salin dari `.env.example`)

```
GOOGLE_CLIENT_ID=1234567890-abcdefg.apps.googleusercontent.com
```

Client id ini **harus sama** dengan yang diizinkan backend (audience). Kalau
beda, backend menolak token dan user melihat pesan error.

Optional (development): `GOOGLE_AUTH_FORCE_BUTTON=true` memaksa tombol tampil
untuk menata layout. Menekan tombol itu tetap menanyakan izin ke backend, jadi
tidak ada login palsu yang bisa terjadi.

## 3. Kredensial Android — letak file

Letakkan `google-services.json` hasil download dari Google Cloud Console
(project yang sama dengan client id di langkah 2) di:

```
frontend/android/app/google-services.json      <-- nama & lokasi persis
```

**Baru setelah file itu ada**, uncomment satu baris di
`frontend/android/app/build.gradle.kts` (blok `plugins { ... }`):

```kotlin
id("com.google.gms.google-services")
```

> JEBAKAN: menyalakan plugin `com.google.gms.google-services` **tanpa**
> `google-services.json` membuat build Gradle gagal
> ("The Google Services Plugin cannot function without a google-services.json
> file"). File JSON dan baris Gradle harus masuk commit yang sama. Kode Dart di
> repo ini sengaja tidak menyentuh `build.gradle.kts`.

iOS (kalau ditargetkan): `frontend/ios/Runner/GoogleService-Info.plist` dan
`CFBundleURLTypes` berisi reversed client id (`REVERSED_CLIENT_ID` dari file
plist) di `frontend/ios/Runner/Info.plist`.

## 4. Dependensi + implementasi seam (satu-satunya kode yang ditulis)

```yaml
# pubspec.yaml
  google_sign_in: ^7.0.0        # atau google_sign_in_android untuk CredentialExtractor
```

Tambah satu kelas di `lib/core/services/google_auth_client.dart` dengan
**kontrak yang sama** (tidak ada layar yang perlu diubah):

```dart
class GoogleSignInAuthClient implements GoogleAuthClient {
  @override
  bool get isConfigured => googleEnvValue(googleClientIdEnvKey) != null;

  @override
  Future<String?> requestIdToken() async {
    final account = await GoogleSignIn(scopes: const ['email'])
        .init()
        .authenticate();          // v7 API; v6: authentication.fetchIdToken
    return account?.idToken;      // null = user membatalkan (JANGAN lempar)
  }
}
```

`requestIdToken()` mengembalikan `null` untuk "dibatalkan/unavailable" —
`AuthProvider.googleSignIn()` sudah memetakannya ke pesan yang jelas.

## 5. Wiring (satu baris)

`lib/main.dart` hari ini memakai default `UnconfiguredGoogleAuthClient`, jadi
cukup:

```dart
ChangeNotifierProvider(create: (_) => AuthProvider(googleAuthClient: GoogleSignInAuthClient())),
```

## 6. Push / FCM (opsional, terpisah dari Google)

```yaml
  firebase_core: ^<terbaru>
  firebase_messaging: ^<terbaru>
```

```dart
await Firebase.initializeApp();                       // setelah dotenv.load()
final push = PushTokenService(
  tokenProvider: () async => FirebaseMessaging().getToken(),
);
await push.registerDeviceToken();                     // POST notifications/device-token
FirebaseMessaging().onTokenRefresh.listen((_) => push.registerDeviceToken());
```

Panggil `registerDeviceToken()` setiap sesi baru (login/register/Google) supaya
device terikat ke user yang benar.

## 7. Verifikasi

```
flutter analyze
flutter test          # test/google_auth_flow_test.dart menutup alur Google
```
