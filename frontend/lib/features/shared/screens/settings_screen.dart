import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../reader/screens/design_theme_screen.dart';
import '../../reader/screens/theme_color_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const String _appVersion = '2.0.0';
  static const String _prefKeyPushNotif = 'pref_push_notifications';
  static const String _prefKeyMissionAlert = 'pref_mission_alerts';

  bool _pushEnabled = true;
  bool _missionAlerts = true;
  bool _togglingTheme = false;

  /// Preferensi per tipe dari backend; dipakai agar toggle push global tidak
  /// menimpa status enabled tiap tipe notifikasi.
  Map<String, bool> _remotePrefs = {};

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _pushEnabled = prefs.getBool(_prefKeyPushNotif) ?? true;
      _missionAlerts = prefs.getBool(_prefKeyMissionAlert) ?? true;
    });

    await _refreshRemotePrefs();
    if (!mounted || !_remotePrefs.containsKey('mission_complete')) return;
    final remoteMission = _remotePrefs['mission_complete']!;
    setState(() => _missionAlerts = remoteMission);
    await _setPref(_prefKeyMissionAlert, remoteMission);
  }

  Future<void> _refreshRemotePrefs() async {
    try {
      final response = await ApiService.get(ApiEndpoints.notificationPreferences);
      final data = response.payload;
      if (!response.success || data is! Map) return;
      _remotePrefs = {
        for (final entry in data.entries)
          if (entry.value is bool) entry.key.toString(): entry.value as bool,
      };
    } catch (e) {
      debugPrint('Notification prefs fetch failed: $e');
    }
  }

  Future<void> _setPref(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  /// Push global: kirim ulang semua tipe yang dikenal backend dengan
  /// `enabled` tetap dan `push_enabled` sesuai toggle.
  Future<void> _syncPushEnabled(bool enabled) async {
    try {
      if (_remotePrefs.isEmpty) await _refreshRemotePrefs();
      if (_remotePrefs.isEmpty) return;
      await ApiService.put(
        ApiEndpoints.notificationPreferences,
        body: {
          'preferences': [
            for (final entry in _remotePrefs.entries)
              {
                'type': entry.key,
                'enabled': entry.value,
                'push_enabled': enabled,
              },
          ],
        },
      );
    } catch (e) {
      debugPrint('Push preference sync failed: $e');
    }
  }

  Future<void> _syncMissionAlert(bool enabled) async {
    try {
      await ApiService.put(
        ApiEndpoints.notificationPreferences,
        body: {
          'preferences': [
            {
              'type': 'mission_complete',
              'enabled': enabled,
              'push_enabled': _pushEnabled,
            },
          ],
        },
      );
      _remotePrefs['mission_complete'] = enabled;
    } catch (e) {
      debugPrint('Mission preference sync failed: $e');
    }
  }

  Future<void> _toggleDarkMode(AuthProvider auth) async {
    if (_togglingTheme) return;
    setState(() => _togglingTheme = true);
    await auth.toggleThemeMode();
    if (mounted) setState(() => _togglingTheme = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        elevation: 0,
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          // ─── Appearance ───────────────────────────────
          _sectionHeader(theme, 'Appearance'),
          _buildNavTile(
            theme: theme,
            icon: auth.designPreset.icon,
            iconColor: theme.colorScheme.primary,
            title: 'Tema Tampilan',
            subtitle: '${auth.designPreset.label} • ${auth.designPreset.tagline}',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DesignThemeScreen()),
            ),
          ),
          _buildSwitchTile(
            theme: theme,
            icon: Icons.dark_mode_rounded,
            iconColor: Colors.indigo[400]!,
            title: 'Dark Mode',
            subtitle: auth.isDarkMode ? 'Currently dark' : 'Currently light',
            value: auth.isDarkMode,
            onChanged: _togglingTheme ? null : (_) => _toggleDarkMode(auth),
          ),
          _buildNavTile(
            theme: theme,
            icon: Icons.palette_rounded,
            iconColor: auth.primaryColor,
            title: 'Accent Color',
            subtitle: 'Customize app accent color',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ThemeColorScreen()),
            ),
          ),

          const SizedBox(height: 8),

          // ─── Notifications ─────────────────────────────
          _sectionHeader(theme, 'Notifications'),
          _buildSwitchTile(
            theme: theme,
            icon: Icons.notifications_rounded,
            iconColor: Colors.amber[700]!,
            title: 'Push Notifications',
            subtitle: 'New chapters, follows, and updates',
            value: _pushEnabled,
            onChanged: (val) {
              setState(() => _pushEnabled = val);
              unawaited(_setPref(_prefKeyPushNotif, val));
              unawaited(_syncPushEnabled(val));
            },
          ),
          _buildSwitchTile(
            theme: theme,
            icon: Icons.track_changes_rounded,
            iconColor: Colors.green[600]!,
            title: 'Mission Alerts',
            subtitle: 'Notify when a mission is ready to claim',
            value: _missionAlerts,
            onChanged: (val) {
              setState(() => _missionAlerts = val);
              unawaited(_setPref(_prefKeyMissionAlert, val));
              unawaited(_syncMissionAlert(val));
            },
          ),

          const SizedBox(height: 8),

          // ─── About ────────────────────────────────────
          _sectionHeader(theme, 'About'),
          _buildInfoTile(
            theme: theme,
            icon: Icons.info_outline_rounded,
            iconColor: Colors.grey[600]!,
            title: 'App Version',
            trailing: Text(
              _appVersion,
              style: TextStyle(fontSize: 13, color: Colors.grey[500], fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _sectionHeader(ThemeData theme, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: theme.primaryColor),
      ),
    );
  }

  Widget _buildSwitchTile({
    required ThemeData theme,
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return ListTile(
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: iconColor.withAlpha(20), borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: subtitle != null
          ? Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey[500]))
          : null,
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeThumbColor: theme.primaryColor,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
    );
  }

  Widget _buildNavTile({
    required ThemeData theme,
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: iconColor.withAlpha(20), borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: subtitle != null
          ? Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey[500]))
          : null,
      trailing: Icon(Icons.chevron_right, color: Colors.grey[400]),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
    );
  }

  Widget _buildInfoTile({
    required ThemeData theme,
    required IconData icon,
    required Color iconColor,
    required String title,
    required Widget trailing,
  }) {
    return ListTile(
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: iconColor.withAlpha(20), borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      trailing: trailing,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
    );
  }
}
