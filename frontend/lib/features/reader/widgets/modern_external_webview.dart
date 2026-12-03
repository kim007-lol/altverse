import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'external_link_reader.dart';

/// Third-party content has its own origin. No Altverse cookies, authorization
/// headers or JavaScript bridges are injected into the page.
class ModernExternalWebView extends StatefulWidget {
  const ModernExternalWebView({
    super.key,
    required this.url,
    required this.title,
    required this.onBack,
    required this.onReport,
    required this.onLike,
    required this.onComments,
    required this.onBookmark,
    required this.onShare,
    this.liked = false,
    this.bookmarked = false,
    this.likeCount = 0,
    this.onPrevious,
    this.onNext,
    this.onQualifiedRead,
    this.musicControl,
    this.controllerFactory,
  });
  final String url, title;
  final VoidCallback onBack, onReport, onLike, onComments, onBookmark, onShare;
  final VoidCallback? onPrevious, onNext;
  final Future<bool> Function()? onQualifiedRead;
  final bool liked, bookmarked;
  final int likeCount;
  final Widget? musicControl;
  final WebViewController Function()? controllerFactory;
  @override
  State<ModernExternalWebView> createState() => _ModernExternalWebViewState();
}

class _ModernExternalWebViewState extends State<ModernExternalWebView>
    with WidgetsBindingObserver {
  WebViewController? _controller;
  Timer? _timeout, _dwellTimer;
  ExternalReadClock _clock = ExternalReadClock();
  bool _loading = true,
      _loaded = false,
      _foreground = true,
      _qualified = false,
      _sendingRead = false;
  bool _mainFrameFailed = false;
  String _activeUrl = '';
  String _error = '';
  int _generation = 0;
  Duration _retryReadAt = Duration.zero;
  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _initialize();
    _dwellTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _qualified || _sendingRead) return;
      _clock.add(
        const Duration(seconds: 1),
        foreground: _foreground && (ModalRoute.of(context)?.isCurrent ?? true),
        loaded: _loaded && _error.isEmpty,
      );
      if (_clock.qualified &&
          _clock.elapsed >= _retryReadAt &&
          widget.onQualifiedRead != null) {
        _qualify();
      }
    });
  }

  Future<void> _qualify() async {
    _sendingRead = true;
    final generation = _generation;
    try {
      final accepted = await widget.onQualifiedRead!();
      if (mounted && generation == _generation) _qualified = accepted;
    } catch (_) {
      // Reading remains available if telemetry is temporarily offline.
    } finally {
      if (mounted && generation == _generation) {
        _sendingRead = false;
        _retryReadAt = _clock.elapsed + const Duration(seconds: 5);
      }
    }
  }

  @override
  void didUpdateWidget(covariant ModernExternalWebView old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
  }

  void _armTimeout(int generation) {
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 12), () {
      if (mounted && generation == _generation && !_loaded) {
        setState(() {
          _loading = false;
          _error =
              'Tautan belum merespons. Muat ulang atau periksa sumber ceritanya.';
        });
      }
    });
  }

  Future<void> _initialize() async {
    final generation = ++_generation;
    final oldController = _controller;
    _controller = null;
    if (oldController != null) unawaited(_clearController(oldController));
    final uri = safeExternalStoryUri(widget.url);
    _timeout?.cancel();
    _loaded = _qualified = false;
    _mainFrameFailed = _sendingRead = false;
    _activeUrl = widget.url;
    _clock = ExternalReadClock();
    _retryReadAt = Duration.zero;
    _loading = true;
    _error = '';
    if (uri == null) {
      _loading = false;
      _error = 'Sumber cerita belum tersedia atau tautannya belum disetujui.';
      return;
    }
    try {
      final controller =
          widget.controllerFactory?.call() ??
          WebViewController(onPermissionRequest: (request) => request.deny());
      _controller = controller;
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (!mounted || generation != _generation) {
              return NavigationDecision.prevent;
            }
            if (!shouldAllowExternalNavigation(widget.url, request.url)) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Perpindahan ke situs lain diblokir. Periksa Info Sumber untuk membuka tautan secara sengaja.',
                    ),
                  ),
                );
              }
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (url) {
            if (!mounted || generation != _generation) return;
            _activeUrl = url;
            setState(() {
              _loaded = false;
              _loading = true;
              _mainFrameFailed = false;
              _error = '';
            });
            _armTimeout(generation);
          },
          onPageFinished: (url) {
            if (!mounted ||
                generation != _generation ||
                _mainFrameFailed ||
                !shouldAllowExternalNavigation(widget.url, url)) {
              return;
            }
            _timeout?.cancel();
            setState(() {
              _loaded = true;
              _loading = false;
              _error = '';
            });
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == false ||
                !mounted ||
                generation != _generation) {
              return;
            }
            _timeout?.cancel();
            setState(() {
              _loaded = false;
              _loading = false;
              _mainFrameFailed = true;
              _error =
                  'Cerita belum dapat dimuat. Periksa koneksi atau coba muat ulang.';
            });
          },
          onHttpError: (error) {
            if (!mounted ||
                generation != _generation ||
                (error.response?.statusCode ?? 0) < 400) {
              return;
            }
            final failed = error.request?.uri.replace(fragment: '');
            if (failed == null ||
                failed != Uri.tryParse(_activeUrl)?.replace(fragment: '')) {
              return;
            }
            _timeout?.cancel();
            setState(() {
              _loaded = false;
              _loading = false;
              _mainFrameFailed = true;
              _error =
                  'Sumber cerita belum tersedia. Muat ulang atau laporkan tautannya.';
            });
          },
          onHttpAuthRequest: (request) {
            request.onCancel();
          },
          onSslAuthError: (error) {
            error.cancel();
          },
        ),
      );
      await controller.setOnJavaScriptAlertDialog((dialog) async {});
      await controller.setOnJavaScriptConfirmDialog((dialog) async => false);
      await controller.setOnJavaScriptTextInputDialog((dialog) async => '');
      if (!mounted || generation != _generation) return;
      _armTimeout(generation);
      await controller.loadRequest(uri);
      if (mounted && generation == _generation) setState(() {});
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _error = 'Tampilan cerita belum tersedia di perangkat ini.';
        });
      }
    }
  }

  Future<void> _clearController(WebViewController controller) async {
    try {
      await controller.runJavaScript(
        'document.querySelectorAll("audio,video").forEach(function(m){m.pause();});',
      );
    } catch (_) {}
    try {
      await controller.loadHtmlString('<!doctype html><title></title>');
    } catch (_) {}
  }

  Future<void> _showSource() async {
    final uri = safeExternalStoryUri(widget.url);
    if (uri == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Info sumber',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                uri.host,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SelectableText(uri.toString()),
              const SizedBox(height: 12),
              const Text(
                'Cerita dimuat dari situs pihak ketiga. Jangan masukkan kata sandi atau data pembayaran Altverse pada halaman sumber.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: uri.toString()),
                      );
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Salin tautan'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final opened = await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                      if (!opened && sheet.mounted) {
                        ScaffoldMessenger.of(sheet).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Tautan belum dapat dibuka. Salin dan coba lewat browser.',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Buka di browser'),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(sheet);
                  widget.onReport();
                },
                icon: const Icon(Icons.flag_outlined),
                label: const Text('Laporkan tautan / hak cipta'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    _timeout?.cancel();
    _dwellTimer?.cancel();
    final controller = _controller;
    if (controller != null) {
      unawaited(_clearController(controller));
    }
    super.dispose();
  }

  Widget _tool(IconData icon, String label, VoidCallback? action) =>
      IconButton(tooltip: label, icon: Icon(icon), onPressed: action);
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            _tool(Icons.arrow_back, 'Kembali', widget.onBack),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    safeExternalStoryUri(widget.url)?.host ??
                        'Sumber eksternal',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            _tool(Icons.info_outline, 'Info sumber', _showSource),
          ],
        ),
      ),
      if (widget.musicControl != null) widget.musicControl!,
      if (_loading) const LinearProgressIndicator(),
      Expanded(
        child: _error.isNotEmpty
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.language, size: 36),
                      const SizedBox(height: 12),
                      Text(_error, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () {
                          setState(() {});
                          _initialize();
                        },
                        icon: const Icon(Icons.refresh),
                        label: const Text('Muat ulang'),
                      ),
                      TextButton(
                        onPressed: _showSource,
                        child: const Text('Info sumber dan bantuan'),
                      ),
                    ],
                  ),
                ),
              )
            : _controller != null
            ? WebViewWidget(controller: _controller!)
            : const Center(child: CircularProgressIndicator()),
      ),
      const Divider(height: 1),
      SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _tool(
              widget.liked ? Icons.favorite : Icons.favorite_border,
              'Suka (${widget.likeCount})',
              widget.onLike,
            ),
            _tool(Icons.comment_outlined, 'Komentar', widget.onComments),
            _tool(
              widget.bookmarked ? Icons.bookmark : Icons.bookmark_outline,
              'Simpan seri',
              widget.onBookmark,
            ),
            _tool(Icons.ios_share, 'Bagikan episode', widget.onShare),
            _tool(Icons.chevron_left, 'Episode sebelumnya', widget.onPrevious),
            _tool(Icons.chevron_right, 'Episode selanjutnya', widget.onNext),
          ],
        ),
      ),
    ],
  );
}
