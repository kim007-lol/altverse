import 'package:flutter/material.dart';
import '../models/au_modern_schema.dart';
import 'au_reorder.dart';

/// Editor susunan ikon layar utama, bottom bar, dan daftar tersembunyi.
class AuHomeScreenEditor extends StatefulWidget {
  final AuHomeScreen homeScreen;
  final Map<String, String> appCatalog;
  final ValueChanged<AuHomeScreen> onChanged;

  const AuHomeScreenEditor({
    super.key,
    required this.homeScreen,
    required this.appCatalog,
    required this.onChanged,
  });

  @override
  State<AuHomeScreenEditor> createState() => _AuHomeScreenEditorState();
}

class _AuHomeScreenEditorState extends State<AuHomeScreenEditor> {
  late AuHomeScreen _hs;

  @override
  void initState() {
    super.initState();
    _hs = widget.homeScreen.copy();
  }

  @override
  void didUpdateWidget(covariant AuHomeScreenEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.homeScreen != widget.homeScreen) {
      _hs = widget.homeScreen.copy();
    }
  }

  String _labelFor(String appId) => widget.appCatalog[appId] ?? appId;

  void _emit() {
    widget.onChanged(_hs.copy());
  }

  void _hideApp(String appId) {
    setState(() {
      _hs.apps.remove(appId);
      _hs.dock.remove(appId);
      if (!_hs.hidden.contains(appId)) {
        _hs.hidden.add(appId);
      }
    });
    _emit();
  }

  void _showApp(String appId) {
    if (_hs.apps.length >= auHomeScreenMaxApps) return;
    setState(() {
      _hs.hidden.remove(appId);
      if (!_hs.apps.contains(appId)) {
        _hs.apps.add(appId);
      }
    });
    _emit();
  }

  void _moveInApps(int from, int to) {
    setState(() {
      _hs.apps = moveItem(_hs.apps, from, to);
    });
    _emit();
  }

  void _moveInDock(int from, int to) {
    setState(() {
      _hs.dock = moveItem(_hs.dock, from, to);
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final isHomeFull = _hs.apps.length >= auHomeScreenMaxApps;
    final isDockFull = _hs.dock.length >= auDockMaxApps;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Layar utama',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          if (isHomeFull)
            const Padding(
              padding: EdgeInsets.only(top: 4, bottom: 4),
              child: Text(
                'Layar utama sudah penuh. Sembunyikan satu aplikasi dulu.',
              ),
            ),
          for (int i = 0; i < _hs.apps.length; i++)
            Row(
              key: ValueKey('home_${_hs.apps[i]}'),
              children: [
                Expanded(child: Text(_labelFor(_hs.apps[i]))),
                IconButton(
                  key: Key('au_up_${_hs.apps[i]}'),
                  icon: const Icon(Icons.arrow_upward, size: 18),
                  onPressed: i > 0 ? () => _moveInApps(i, i - 1) : null,
                ),
                IconButton(
                  key: Key('au_down_${_hs.apps[i]}'),
                  icon: const Icon(Icons.arrow_downward, size: 18),
                  onPressed: i < _hs.apps.length - 1
                      ? () => _moveInApps(i, i + 1)
                      : null,
                ),
                IconButton(
                  key: Key('au_hide_${_hs.apps[i]}'),
                  icon: const Icon(Icons.visibility_off, size: 18),
                  onPressed: () => _hideApp(_hs.apps[i]),
                ),
              ],
            ),
          const SizedBox(height: 16),
          const Text(
            'Bottom bar',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          if (isDockFull)
            const Padding(
              padding: EdgeInsets.only(top: 4, bottom: 4),
              child: Text(
                'Bottom bar sudah penuh. Sembunyikan satu aplikasi dulu.',
              ),
            ),
          for (int i = 0; i < _hs.dock.length; i++)
            Row(
              key: ValueKey('dock_${_hs.dock[i]}'),
              children: [
                Expanded(child: Text(_labelFor(_hs.dock[i]))),
                IconButton(
                  key: Key('au_dock_up_${_hs.dock[i]}'),
                  icon: const Icon(Icons.arrow_upward, size: 18),
                  onPressed: i > 0 ? () => _moveInDock(i, i - 1) : null,
                ),
                IconButton(
                  key: Key('au_dock_down_${_hs.dock[i]}'),
                  icon: const Icon(Icons.arrow_downward, size: 18),
                  onPressed: i < _hs.dock.length - 1
                      ? () => _moveInDock(i, i + 1)
                      : null,
                ),
                IconButton(
                  key: Key('au_hide_${_hs.dock[i]}'),
                  icon: const Icon(Icons.visibility_off, size: 18),
                  onPressed: () => _hideApp(_hs.dock[i]),
                ),
              ],
            ),
          const SizedBox(height: 16),
          const Text(
            'Disembunyikan',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          for (int i = 0; i < _hs.hidden.length; i++)
            Row(
              key: ValueKey('hidden_${_hs.hidden[i]}'),
              children: [
                Expanded(child: Text(_labelFor(_hs.hidden[i]))),
                IconButton(
                  key: Key('au_show_${_hs.hidden[i]}'),
                  icon: const Icon(Icons.visibility, size: 18),
                  onPressed: isHomeFull ? null : () => _showApp(_hs.hidden[i]),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

