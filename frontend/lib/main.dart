import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/l10n/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'core/routing/app_router.dart';
import 'core/services/auth_provider.dart';
import 'core/services/google_auth_client.dart';
import 'core/services/firebase_push_service.dart';
import 'core/services/push_notification_ownership.dart';
import 'features/gamification/providers/mission_provider.dart';
import 'features/shared/providers/notification_provider.dart';
import 'features/shared/utils/notification_navigator.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSize = 150;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 100 << 20; // 100 MiB ceiling
  await dotenv.load(fileName: '.env');
  final push = FirebasePushService();
  await push.initialize();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: push),
        ChangeNotifierProvider(create: (_) => AuthProvider(googleAuthClient: GoogleSignInAuthClient(), pushLifecycle: push)),
        ChangeNotifierProvider(create: (_) => MissionProvider()),
        ChangeNotifierProvider(create: (_) {
          final notifications = NotificationProvider();
          push.onForegroundMessage = () => notifications.syncRealtimeAndCatchup();
          return notifications;
        }),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<AuthProvider, FirebasePushService>(
      builder: (context, auth, push, _) {
        final router = AppRouter.routerFor(auth);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) {
            final uid = (auth.user?['id'] as num?)?.toInt();
            context.read<NotificationProvider>().bindSession(isAuthenticated: auth.isLoggedIn, userId: uid);
            if (auth.isLoggedIn && push.pendingNotification != null) {
              final notification = push.takePendingNotification()!;
              final capturedUserId = uid ?? 0;
              final capturedToken = auth.token;
              bool isCurrentSession() => context.mounted && auth.isLoggedIn &&
                  auth.user?['id'] == capturedUserId && auth.token == capturedToken;
              unawaited(dispatchOwnedPushNotification(
                notification: notification,
                userId: capturedUserId,
                isCurrentSession: isCurrentSession,
                onOwned: (ownedNotification) {
                  final target = resolveNotificationTarget(ownedNotification, currentRole: auth.role);
                  final nav = router.routerDelegate.navigatorKey.currentState;
                  if (target != null && nav != null && nav.mounted) {
                    nav.push(MaterialPageRoute(builder: target.buildScreen));
                  } else {
                    router.push('/notifications');
                  }
                },
                onRejected: () => router.push('/notifications'),
              ));
            }
          }
        });

        return MaterialApp.router(
          title: 'AltVerse (Alternative Universe)',
          debugShowCheckedModeBanner: false,
          locale: auth.locale,
          supportedLocales: const [
            Locale('en'),
            Locale('id'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.buildTheme(
            preset: auth.designPreset,
            brightness: Brightness.light,
            accent: auth.primaryColor,
          ),
          darkTheme: AppTheme.buildTheme(
            preset: auth.designPreset,
            brightness: Brightness.dark,
            accent: auth.primaryColor,
          ),
          themeMode: auth.themeMode,
          builder: (context, child) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarDividerColor: Colors.transparent,
              ),
              child: Stack(
                children: [
                  child ?? const SizedBox.shrink(),
                  _GlobalNotificationPopupOverlay(
                    onOpenPopup: (popup) {
                      if (popup.serverId != null && popup.serverId! > 0) {
                        context.read<NotificationProvider>().markNotificationRead(popup.serverId!);
                      }
                      final nav = router.routerDelegate.navigatorKey.currentState;
                      final target = resolveNotificationTarget({
                        'id': popup.serverId ?? popup.id,
                        'type': popup.type,
                        'data': popup.data,
                      }, currentRole: auth.role);
                      if (nav != null && nav.mounted && target != null) {
                        nav.push(MaterialPageRoute(builder: target.buildScreen));
                        return;
                      }
                      router.push('/notifications');
                    },
                  ),
                ],
              ),
            );
          },
          routerConfig: router,
        );
      },
    );
  }
}

class _GlobalNotificationPopupOverlay extends StatelessWidget {
  final void Function(NotificationPopupData popup) onOpenPopup;

  const _GlobalNotificationPopupOverlay({required this.onOpenPopup});

  @override
  Widget build(BuildContext context) {
    final notifProv = context.watch<NotificationProvider>();
    final popup = notifProv.activePopup;
    if (popup == null) {
      return const SizedBox.shrink();
    }

    final target = resolveNotificationTarget({
      'id': popup.serverId ?? popup.id,
      'type': popup.type,
      'data': popup.data,
    });
    final tokens = AppTheme.tokensOf(context);
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(tokens.cardRadius),
              onTap: () {
                notifProv.dismissPopup();
                onOpenPopup(popup);
              },
              child: Container(
                constraints: const BoxConstraints(maxWidth: 500),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(tokens.cardRadius),
                  border: Border.all(color: tokens.border, width: tokens.borderWidth),
                  boxShadow: [
                    BoxShadow(color: tokens.border.withValues(alpha: 0.28), offset: const Offset(3, 3), blurRadius: 0),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: tokens.accent.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                        border: Border.all(color: tokens.border, width: 1.5),
                      ),
                      child: Icon(Icons.notifications_active_rounded, color: tokens.accent, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            popup.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: tokens.displayFamily,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: tokens.textPrimary,
                            ),
                          ),
                          if (popup.body.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              popup.body,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, height: 1.35, color: tokens.textSecondary),
                            ),
                          ],
                          if (target != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              target.actionLabel,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tokens.accent),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: context.strings.close,
                      onPressed: notifProv.dismissPopup,
                      icon: Icon(Icons.close_rounded, size: 18, color: tokens.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
