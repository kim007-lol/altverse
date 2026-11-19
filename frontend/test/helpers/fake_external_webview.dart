import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class FakeExternalWebViewPlatform extends WebViewPlatform {
  final controllers = <FakeExternalController>[];
  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) {
    final controller = FakeExternalController(params);
    controllers.add(controller);
    return controller;
  }
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) => FakeExternalDelegate(params);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => FakeExternalView(params);
}

class FakeExternalController extends PlatformWebViewController {
  FakeExternalController(super.params) : super.implementation();
  final requests = <LoadRequestParams>[];
  final scripts = <String>[];
  int blankLoads = 0;
  FakeExternalDelegate? delegate;
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setOnPlatformPermissionRequest(void Function(PlatformWebViewPermissionRequest) callback) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async { delegate = handler as FakeExternalDelegate; }
  @override
  Future<void> loadRequest(LoadRequestParams params) async { requests.add(params); }
  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async { blankLoads++; }
  @override
  Future<void> runJavaScript(String javaScript) async { scripts.add(javaScript); }
  @override
  Future<void> setOnJavaScriptAlertDialog(Future<void> Function(JavaScriptAlertDialogRequest) callback) async {}
  @override
  Future<void> setOnJavaScriptConfirmDialog(Future<bool> Function(JavaScriptConfirmDialogRequest) callback) async {}
  @override
  Future<void> setOnJavaScriptTextInputDialog(Future<String> Function(JavaScriptTextInputDialogRequest) callback) async {}
}

class FakeExternalDelegate extends PlatformNavigationDelegate {
  FakeExternalDelegate(super.params) : super.implementation();
  NavigationRequestCallback? navigate;
  PageEventCallback? started, finished;
  WebResourceErrorCallback? resourceError;
  HttpResponseErrorCallback? httpError;
  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback callback) async { navigate = callback; }
  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async { started = callback; }
  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async { finished = callback; }
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async { resourceError = callback; }
  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback callback) async { httpError = callback; }
  @override
  Future<void> setOnHttpAuthRequest(HttpAuthRequestCallback callback) async {}
  @override
  Future<void> setOnSSlAuthError(SslAuthErrorCallback callback) async {}
}

class FakeExternalView extends PlatformWebViewWidget {
  FakeExternalView(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand(key: ValueKey('external-platform-view'));
}
