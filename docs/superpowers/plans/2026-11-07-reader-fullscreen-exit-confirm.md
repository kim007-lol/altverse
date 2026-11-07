# Reader Fullscreen and Exit Confirmation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make AU Modern/Classic reading fullscreen with a persistent back button, confirm every exit with the agreed wording, and restart from the beginning on reopen without deleting history or XP.

**Architecture:** Add route-level exit guarding in `ReadingScreen` using `PopScope` and a shared confirmation dialog. Enter immersive sticky mode while the reader is mounted and restore system UI on dispose. Keep progress saving intact; do not restore saved page position into the UI, so reopening starts at the beginning.

**Tech Stack:** Flutter, Dart, Provider, flutter_test, local HTTP stubs.

---

## File Structure

- Modify: `frontend/lib/features/reader/screens/reading_screen.dart`
  - Owns fullscreen lifecycle, exit confirmation, persistent back affordance, and routing all back actions through the same guard.
- Create: `frontend/test/reading_exit_confirm_test.dart`
  - Widget regression tests for on-screen back, device back, cancel, confirm, and restart-on-reopen behavior.

## Constraints

- No emojis in code comments or UI.
- No em-dash in UI strings.
- No database deletion, no history/XP deletion.
- No commit unless the user explicitly approves.
- Do not restart the user's backend or deploy.

### Task 1: Failing widget test for exit confirmation

**Files:**
- Create: `frontend/test/reading_exit_confirm_test.dart`

- [ ] **Step 1: Write the failing test**

```dart
import 'dart:convert';
import 'dart:io';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/reader/screens/reading_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late HttpServer server;

  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=http://127.0.0.1:${server.port}/api/v1',
    );
    await ApiService().clearToken();
    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      req.response.persistentConnection = false;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode({
        'success': true,
        'data': {
          'locked': false,
          'is_own_episode': false,
          'episode': {'id': 2, 'title': 'Episode Uji'},
          'au_type': 'classic',
          'pages': <dynamic>[],
          'au_script': {
            'blocks': [
              {'type': 'narasi', 'text': 'Narasi pembuka'},
            ],
          },
        },
      }));
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await ApiService().clearToken();
    dotenv.clean();
  });

  Future<void> openReader(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ReadingScreen(seriesId: 1, episodeId: 2),
                    ),
                  ),
                  child: const Text('Buka Reader'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka Reader'));
    await tester.pumpAndSettle();
    expect(find.text('Narasi pembuka'), findsOneWidget);
  }

  testWidgets('on-screen back asks for confirmation and cancel stays', (tester) async {
    await openReader(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Keluar dari bacaan?'), findsOneWidget);
    expect(
      find.text('Jika keluar, saat dibuka lagi bacaan akan dimulai dari awal.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Lanjut Baca'));
    await tester.pumpAndSettle();
    expect(find.text('Keluar dari bacaan?'), findsNothing);
    expect(find.text('Narasi pembuka'), findsOneWidget);
  });

  testWidgets('confirm exit pops reader and reopening starts from beginning', (tester) async {
    await openReader(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Narasi pembuka'), findsNothing);
    expect(find.text('Buka Reader'), findsOneWidget);

    await tester.tap(find.text('Buka Reader'));
    await tester.pumpAndSettle();
    expect(find.text('Narasi pembuka'), findsOneWidget);
  });

  testWidgets('device back route is guarded by the same confirmation', (tester) async {
    await openReader(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Keluar dari bacaan?'), findsOneWidget);
    await tester.tap(find.text('Lanjut Baca'));
    await tester.pumpAndSettle();
    expect(find.text('Narasi pembuka'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test --no-pub test/reading_exit_confirm_test.dart`
Expected: FAIL because no exit dialog is shown.

### Task 2: Implement exit guard and fullscreen lifecycle

**Files:**
- Modify: `frontend/lib/features/reader/screens/reading_screen.dart`

- [ ] **Step 1: Add immersive lifecycle**

In `_ReadingScreenState.initState`:

```dart
@override
void initState() {
  super.initState();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  _fetchEpisodePages();
}
```

In `_ReadingScreenState.dispose`, before `super.dispose()`:

```dart
@override
void dispose() {
  _progressDebouncer.cancel();
  final pending = _pendingPageIndex;
  if (pending != null) {
    unawaited(_saveProgress(pending));
  }
  _pageController.dispose();
  _pageIndex.dispose();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  super.dispose();
}
```

- [ ] **Step 2: Add shared exit helpers**

Inside `_ReadingScreenState`:

```dart
Future<bool> _confirmExit() async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Keluar dari bacaan?'),
      content: const Text(
        'Jika keluar, saat dibuka lagi bacaan akan dimulai dari awal.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Lanjut Baca'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Keluar'),
        ),
      ],
    ),
  );
  return result ?? false;
}

Future<void> _requestExit() async {
  final leave = await _confirmExit();
  if (!mounted || !leave) return;
  Navigator.of(context).pop();
}
```

- [ ] **Step 3: Wrap the reader Scaffold with PopScope**

Replace the returned `AnnotatedRegion<SystemUiOverlayStyle>(... child: Scaffold(...))` with:

```dart
return PopScope(
  canPop: false,
  onPopInvokedWithResult: (didPop, result) async {
    if (didPop) return;
    await _requestExit();
  },
  child: AnnotatedRegion<SystemUiOverlayStyle>(
    // existing value and child remain unchanged
    value: isDarkReader
        ? SystemUiOverlayStyle.light.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: t.chromeBackground,
            systemNavigationBarIconBrightness: Brightness.light,
          )
        : SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: t.chromeBackground,
            systemNavigationBarIconBrightness: Brightness.dark,
          ),
    child: Scaffold(
      // existing scaffold body remains unchanged
    ),
  ),
);
```

- [ ] **Step 4: Route all back actions through the guard**

Change top chrome callback:

```dart
onBack: _requestExit,
```

Change paywall own-episode back:

```dart
onPressed: _isOwnEpisode ? _requestExit : (_isUnlocking ? null : _unlockEpisode),
```

Change end-page back:

```dart
onPressed: _requestExit,
```

- [ ] **Step 5: Keep a persistent back affordance when toolbar is hidden**

Inside the main `Stack`, after bottom chrome, add:

```dart
if (!_showToolbar)
  Positioned(
    top: 8,
    left: 8,
    child: SafeArea(
      child: Material(
        color: t.chromeBackground.withValues(alpha: 0.72),
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: 'Kembali',
          icon: Icon(Icons.arrow_back_rounded, color: t.chromeForeground),
          onPressed: _requestExit,
        ),
      ),
    ),
  ),
```

- [ ] **Step 6: Run tests**

Run: `cd frontend && flutter test --no-pub test/reading_exit_confirm_test.dart`
Expected: PASS.

### Task 3: Full verification

**Files:**
- All changed files above.

- [ ] **Step 1: Format and analyze**

Run: `cd frontend && dart format lib/features/reader/screens/reading_screen.dart test/reading_exit_confirm_test.dart && flutter analyze --no-pub`
Expected: No issues found.

- [ ] **Step 2: Run full Flutter suite**

Run: `cd frontend && flutter test --no-pub --reporter expanded`
Expected: All tests passed.

- [ ] **Step 3: Commit only with explicit user approval**

Do not run automatically. If approved:

```bash
git add frontend/lib/features/reader/screens/reading_screen.dart frontend/test/reading_exit_confirm_test.dart
git commit -m "feat(reader): guard exit and use fullscreen reading"
```