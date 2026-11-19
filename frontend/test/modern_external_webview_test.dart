import 'package:au_reader/features/reader/widgets/modern_external_webview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'helpers/fake_external_webview.dart';

void main() {
  late FakeExternalWebViewPlatform platform;
  final previous = WebViewPlatform.instance;
  setUp(() {
    platform = FakeExternalWebViewPlatform();
    WebViewPlatform.instance = platform;
  });
  tearDown(() {
    if (previous != null) WebViewPlatform.instance = previous;
  });

  Widget wrapper({
    String url = 'https://story.pages.dev/chapter/#end',
    Future<bool> Function()? onRead,
    VoidCallback? onLike,
    VoidCallback? onReport,
  }) => MaterialApp(
    home: Scaffold(
      body: ModernExternalWebView(
        url: url,
        title: 'Cerita luar',
        onBack: () {},
        onReport: onReport ?? () {},
        onLike: onLike ?? () {},
        onComments: () {},
        onBookmark: () {},
        onShare: () {},
        onQualifiedRead: onRead,
      ),
    ),
  );

  testWidgets(
    'loads only source URL, blocks foreign navigation and keeps native tools',
    (tester) async {
      var likes = 0, reports = 0;
      await tester.pumpWidget(
        wrapper(onLike: () => likes++, onReport: () => reports++),
      );
      await tester.pump();
      final controller = platform.controllers.single;
      expect(
        controller.requests.single.uri.toString(),
        'https://story.pages.dev/chapter/#end',
      );
      expect(controller.requests.single.headers, isEmpty);
      expect(
        await controller.delegate!.navigate!(
          const NavigationRequest(
            url: 'https://evil.example/login',
            isMainFrame: true,
          ),
        ),
        NavigationDecision.prevent,
      );
      expect(
        await controller.delegate!.navigate!(
          const NavigationRequest(
            url: 'https://story.pages.dev/next',
            isMainFrame: true,
          ),
        ),
        NavigationDecision.navigate,
      );
      await tester.tap(find.byTooltip('Suka (0)'));
      expect(likes, 1);
      await tester.tap(find.byTooltip('Info sumber'));
      await tester.pumpAndSettle();
      expect(find.text('https://story.pages.dev/chapter/#end'), findsOneWidget);
      await tester.tap(find.text('Laporkan tautan / hak cipta'));
      await tester.pumpAndSettle();
      expect(reports, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(controller.blankLoads, 1);
      expect(controller.scripts.single, contains('m.pause()'));
    },
  );

  testWidgets('qualified read waits for a loaded foreground story', (
    tester,
  ) async {
    var reads = 0;
    await tester.pumpWidget(
      wrapper(
        onRead: () async {
          reads++;
          return true;
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 11));
    expect(reads, 0);
    platform.controllers.single.delegate!.finished!(
      'https://story.pages.dev/chapter/#end',
    );
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 20));
    expect(reads, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 14));
    expect(reads, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(reads, 1);
    await tester.pump(const Duration(seconds: 20));
    expect(reads, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a reader created while the app is inactive accrues no dwell time',
    (tester) async {
      var reads = 0;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      await tester.pumpWidget(
        wrapper(
          onRead: () async {
            reads++;
            return true;
          },
        ),
      );
      await tester.pump();
      platform.controllers.single.delegate!.finished!(
        'https://story.pages.dev/chapter/#end',
      );
      await tester.pump(const Duration(seconds: 20));
      expect(reads, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 15));
      expect(reads, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'main frame failure remains an error after page-finished callback',
    (tester) async {
      await tester.pumpWidget(wrapper());
      await tester.pump();
      final delegate = platform.controllers.single.delegate!;
      delegate.resourceError!(
        const WebResourceError(
          errorCode: -2,
          description: 'offline',
          isForMainFrame: true,
        ),
      );
      delegate.finished!('https://story.pages.dev/chapter/#end');
      await tester.pump();
      expect(find.text('Muat ulang'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('external-platform-view')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'source changes clear previous web content before next source loads',
    (tester) async {
      await tester.pumpWidget(wrapper());
      await tester.pump();
      final old = platform.controllers.single;
      await tester.pumpWidget(wrapper(url: 'https://other.pages.dev/'));
      await tester.pump();
      expect(old.blankLoads, 1);
      expect(
        platform.controllers.last.requests.single.uri.host,
        'other.pages.dev',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '320px reader times out with actionable fallback and no overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(wrapper());
      await tester.pump();
      await tester.pump(const Duration(seconds: 12));
      expect(find.text('Muat ulang'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Muat ulang'));
      await tester.pump();
      expect(platform.controllers.length, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
