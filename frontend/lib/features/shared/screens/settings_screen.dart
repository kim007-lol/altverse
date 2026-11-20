import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/notification_preferences.dart';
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
  static const String _prefKeyPushNotif = pushNotificationsPreferenceKey;
  static const String _prefKeyMissionAlert = 'pref_mission_alerts';

  bool _pushEnabled = true;
  bool _missionAlerts = true;
  bool _togglingTheme = false;
  bool _linkingGoogle = false;
  bool _savingNotifications = false;

  /// Preferensi per tipe dari backend; dipakai agar toggle push global tidak
  /// menimpa status enabled tiap tipe notifikasi.
  Map<String, bool> _remotePrefs = {};

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      if (auth.isLoggedIn) {
        unawaited(auth.refreshGoogleAuthConfig());
        unawaited(auth.fetchGoogleLinkStatus());
      }
    });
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
  Future<bool> _syncPushEnabled(bool enabled) async {
    try {
      if (_remotePrefs.isEmpty) await _refreshRemotePrefs();
      if (_remotePrefs.isEmpty) return false;
      final response = await ApiService.put(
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
      return response.success;
    } catch (e) {
      debugPrint('Push preference sync failed: $e');
      return false;
    }
  }

  Future<bool> _syncMissionAlert(bool enabled) async {
    try {
      final response = await ApiService.put(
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
      if (response.success) _remotePrefs['mission_complete'] = enabled;
      return response.success;
    } catch (e) {
      debugPrint('Mission preference sync failed: $e');
      return false;
    }
  }

  Future<void> _saveNotificationToggle(bool value, {required bool push}) async {
    if (_savingNotifications) return;
    final auth = context.read<AuthProvider>();
    final accountId = auth.user?['id']?.toString();
    final wasLoggedIn = auth.isLoggedIn;
    final previous = push ? _pushEnabled : _missionAlerts;
    setState(() {
      _savingNotifications = true;
      if (push) { _pushEnabled = value; } else { _missionAlerts = value; }
    });
    final saved = await (push ? _syncPushEnabled(value) : _syncMissionAlert(value));
    if (saved) {
      final prefs = await SharedPreferences.getInstance();
      if (auth.isLoggedIn != wasLoggedIn ||
          auth.user?['id']?.toString() != accountId) {
        return;
      }
      // The server confirmation remains valid after this page is closed.
      await prefs.setBool(push ? _prefKeyPushNotif : _prefKeyMissionAlert, value);
    }
    if (!mounted) return;
    setState(() {
      _savingNotifications = false;
      if (!saved) {
        if (push) { _pushEnabled = previous; } else { _missionAlerts = previous; }
      }
    });
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pengaturan belum tersimpan. Coba lagi.')));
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
        title: const Text('Settings',),
        centerTitle: false,
        elevation: 0,
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          if (auth.isLoggedIn) ...[
            _sectionHeader(theme, 'Account'),
            _buildNavTile(
              theme: theme,
              icon: auth.googleLinked
                  ? Icons.verified_user_rounded
                  : Icons.link_rounded,
              iconColor: auth.googleLinked
                  ? Colors.green[600]!
                  : theme.primaryColor,
              title: auth.googleLinked
                  ? 'Akun Google Tertaut'
                  : 'Tautkan Akun Google',
              subtitle: auth.googleLinked
                  ? (auth.googleLinkedEmail ?? auth.userEmail)
                  : (auth.googleSignInEnabled
                        ? 'Ketuk untuk menautkan Google ke akun ini'
                        : 'Login Google belum aktif di server'),
              onTap: (_linkingGoogle ||
                      auth.googleLinked ||
                      !auth.googleSignInEnabled)
                  ? () {}
                  : () async {
                      setState(() => _linkingGoogle = true);
                      final ok = await auth.linkGoogleAccount();
                      if (!mounted) return;
                      setState(() => _linkingGoogle = false);
                      if (ok) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              auth.googleLinkedEmail != null
                                  ? 'Akun Google (${auth.googleLinkedEmail}) berhasil ditautkan!'
                                  : 'Akun Google berhasil ditautkan!',
                            ),
                            backgroundColor: Colors.green[600],
                          ),
                        );
                      } else if (auth.errorMessage != null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(auth.errorMessage!),
                            backgroundColor: Colors.red[600],
                          ),
                        );
                      }
                    },
            ),
            const SizedBox(height: 8),
          ],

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
            onChanged: _savingNotifications ? null : (val) => _saveNotificationToggle(val, push: true),
          ),
          _buildSwitchTile(
            theme: theme,
            icon: Icons.track_changes_rounded,
            iconColor: Colors.green[600]!,
            title: 'Mission Alerts',
            subtitle: 'Notify when a mission is ready to claim',
            value: _missionAlerts,
            onChanged: _savingNotifications ? null : (val) => _saveNotificationToggle(val, push: false),
          ),

          const SizedBox(height: 8),

          // ─── About & Legal ───────────────────────────
          _sectionHeader(theme, 'About & Legal'),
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
          _buildNavTile(
            theme: theme,
            icon: Icons.privacy_tip_outlined,
            iconColor: theme.primaryColor,
            title: 'Privacy Policy',
            subtitle: 'Kebijakan privasi & perlindungan data',
            onTap: () async {
              final uri = Uri.parse('https://altverse.web.id/privacy');
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
          ),
          _buildNavTile(
            theme: theme,
            icon: Icons.delete_outline_rounded,
            iconColor: Colors.red[600]!,
            title: 'Penghapusan Akun & Data',
            subtitle: 'Prosedur hapus akun sesuai aturan Play Store',
            onTap: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Penghapusan Akun & Data'),
                  content: const Text(
                    'Sesuai ketentuan Google Play Store, Anda berhak menghapus akun dan seluruh data pribadi kapan saja.\n\n'
                    'Untuk mengajukan penghapusan akun, silakan kirim email ke support@altverse.web.id atau privacy@altverse.web.id '
                    'menggunakan alamat email yang terdaftar pada akun AltVerse Anda. Akun dan data pribadi akan dihapus permanen dalam 30 hari.',
                    style: TextStyle(fontSize: 13, height: 1.4),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Tutup'),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.red[600]),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final uri = Uri.parse('mailto:privacy@altverse.web.id?subject=Permintaan%20Penghapusan%20Akun%20AltVerse');
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri);
                        }
                      },
                      child: const Text('Kirim Email', style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              );
            },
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
