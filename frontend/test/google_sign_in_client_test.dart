import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'package:au_reader/core/l10n/app_strings.dart';
import 'package:au_reader/core/services/google_auth_client.dart';

class _RecordingGooglePlatform extends GoogleSignInPlatform {
  final initialized = <InitParameters>[];
  Future<AuthenticationResults> Function()? authentication;
  int authenticationCalls = 0;

  @override
  Future<void> init(InitParameters params) async => initialized.add(params);

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(
    AuthenticateParameters params,
  ) async {
    authenticationCalls++;
    if (authentication != null) return authentication!();
    throw const GoogleSignInException(code: GoogleSignInExceptionCode.canceled);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

  test(
    'backend client id dipakai SDK meski bundle menyimpan client id lama',
    () async {
      dotenv.testLoad(
        fileInput: 'GOOGLE_CLIENT_ID=old-bundled.apps.googleusercontent.com',
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final originalPlatform = GoogleSignInPlatform.instance;
      final platform = _RecordingGooglePlatform();
      GoogleSignInPlatform.instance = platform;
      addTearDown(() => GoogleSignInPlatform.instance = originalPlatform);
      final client = GoogleSignInAuthClient()
        ..updateServerClientId('current-server.apps.googleusercontent.com');

      expect(await client.requestIdToken(), isNull);
      expect(
        platform.initialized.single.serverClientId,
        'current-server.apps.googleusercontent.com',
      );

      client.updateServerClientId('next-server.apps.googleusercontent.com');
      expect(await client.requestIdToken(), isNull);
      expect(
        platform.initialized.last.serverClientId,
        'next-server.apps.googleusercontent.com',
      );
      expect(platform.initialized, hasLength(2));
    },
  );

  test('interrupted native selection gives an actionable failure', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final original = GoogleSignInPlatform.instance;
    final platform = _RecordingGooglePlatform()
      ..authentication = () async => throw const GoogleSignInException(
        code: GoogleSignInExceptionCode.interrupted,
      );
    GoogleSignInPlatform.instance = platform;
    addTearDown(() => GoogleSignInPlatform.instance = original);
    final client = GoogleSignInAuthClient()
      ..updateServerClientId('fixture.apps.googleusercontent.com');
    await expectLater(
      client.requestIdToken(),
      throwsA(
        isA<GoogleAuthFailure>().having(
          (e) => e.message,
          'message',
          contains('interrupted'),
        ),
      ),
    );
  });

  test('native timeout never launches a second concurrent picker', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final original = GoogleSignInPlatform.instance;
    final pending = Completer<AuthenticationResults>();
    final platform = _RecordingGooglePlatform()
      ..authentication = () => pending.future;
    GoogleSignInPlatform.instance = platform;
    addTearDown(() => GoogleSignInPlatform.instance = original);
    final client = GoogleSignInAuthClient(
      authenticationTimeout: const Duration(milliseconds: 10),
    )..updateServerClientId('fixture.apps.googleusercontent.com');
    await expectLater(
      client.requestIdToken(),
      throwsA(isA<GoogleAuthFailure>()),
    );
    await expectLater(
      client.requestIdToken(),
      throwsA(
        isA<GoogleAuthFailure>().having(
          (e) => e.message,
          'message',
          contains('previous'),
        ),
      ),
    );
    expect(platform.authenticationCalls, 1);
    pending.completeError(
      const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
    );
    await Future<void>.delayed(Duration.zero);
    expect(await client.requestIdToken(), isNull);
    expect(platform.authenticationCalls, 2);
  });

  test('NoCredentialException mapped to actionable failure and translated for English', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final original = GoogleSignInPlatform.instance;
    final platform = _RecordingGooglePlatform()
      ..authentication = () async => throw const GoogleSignInException(
        code: GoogleSignInExceptionCode.unknownError,
        description: 'No credential available: [28444] Developer console is not set up correctly.',
      );
    GoogleSignInPlatform.instance = platform;
    addTearDown(() => GoogleSignInPlatform.instance = original);

    final client = GoogleSignInAuthClient()
      ..updateServerClientId('fixture.apps.googleusercontent.com');
    try {
      await client.requestIdToken();
      fail('Expected GoogleAuthFailure');
    } on GoogleAuthFailure catch (e) {
      expect(e.message, contains('SHA-1'));
      final enMsg = AppStrings.translateServerMessage(e.message, 'en');
      expect(enMsg, contains('SHA-1'));
      expect(enMsg, contains('Google'));
    }
  });
}
