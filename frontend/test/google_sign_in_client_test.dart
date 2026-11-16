import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:au_reader/core/services/google_auth_client.dart';

/// Client asli hanya boleh menganggap dirinya siap saat:
/// ada `GOOGLE_CLIENT_ID`, bukan web, dan platformnya Android.
/// Semua jalur "tidak siap" harus mengembalikan null tanpa menyentuh plugin -
/// itulah yang membuat build desktop/test tetap aman.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    dotenv.clean();
    debugDefaultTargetPlatformOverride = null;
  });

  test('tanpa GOOGLE_CLIENT_ID => tidak terkonfigurasi', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(GoogleSignInAuthClient().isConfigured, isFalse);
  });

  test('client id spasi saja dianggap kosong', () {
    dotenv.testLoad(fileInput: 'GOOGLE_CLIENT_ID=   ');
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(GoogleSignInAuthClient().isConfigured, isFalse);
  });

  test('GOOGLE_CLIENT_ID + Android => terkonfigurasi', () {
    dotenv.testLoad(
      fileInput: 'GOOGLE_CLIENT_ID=cid.apps.googleusercontent.com',
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(GoogleSignInAuthClient().isConfigured, isTrue);
  });

  test('platform selain Android belum diaktifkan', () {
    dotenv.testLoad(
      fileInput: 'GOOGLE_CLIENT_ID=cid.apps.googleusercontent.com',
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(GoogleSignInAuthClient().isConfigured, isFalse);
  });

  test('tanpa client id: requestIdToken null tanpa menyentuh plugin', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(await GoogleSignInAuthClient().requestIdToken(), isNull);
  });

  test('platform non-Android: requestIdToken null', () async {
    dotenv.testLoad(
      fileInput: 'GOOGLE_CLIENT_ID=cid.apps.googleusercontent.com',
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(await GoogleSignInAuthClient().requestIdToken(), isNull);
  });

  test('updateServerClientId mengaktifkan Android meski .env kosong', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final client = GoogleSignInAuthClient();
    expect(client.isConfigured, isFalse);
    client.updateServerClientId('backend-cid.apps.googleusercontent.com');
    expect(client.isConfigured, isTrue);
  });
}
