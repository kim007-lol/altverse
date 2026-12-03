import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/screens/splash_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/auth/screens/onboarding_screen.dart';
import '../../features/auth/screens/role_choice_screen.dart';
import '../../features/auth/screens/author_onboarding_screen.dart';
import '../../features/author/studio/classic_playground_screen.dart';
import '../../features/reader/screens/reading_screen.dart';
import '../../features/reader/screens/design_theme_screen.dart';
import '../../features/shared/screens/notification_screen.dart';
import '../../shared/widgets/master_screen.dart';
import '../services/auth_provider.dart';
import 'classic_playground_route.dart';
import 'series_app_link.dart';

class AppRouter {
  AppRouter._();

  static GoRouter? _router;

  @visibleForTesting
  static void resetForTest() {
    _router?.dispose();
    _router = null;
  }

  /// Router dibuat sekali agar navigasi tidak ter-reset setiap rebuild tema.
  /// Guard memakai AuthProvider: rute privat menolak tamu, tamu yang memilih
  /// mode baca (isGuestMode) boleh mengakses beranda & bacaan publik, dan rute
  /// login mengembalikan sesi aktif ke beranda sesuai peran.
  static GoRouter routerFor(AuthProvider auth) {
    return _router ??= GoRouter(
      initialLocation: '/',
      refreshListenable: auth,
      redirect: (context, state) {
        final location = state.matchedLocation;
        final loggedIn = auth.isLoggedIn;
        final isGuest = auth.isGuestMode;
        final isPublic = location == '/' ||
            location == '/login' ||
            location == '/register' ||
            location == '/onboarding' ||
            location == classicPlaygroundPath ||
            location.startsWith('/series/');
        final isGuestAllowed = isGuest &&
            (location == '/home' ||
                location.startsWith('/reading/') ||
                location == '/design-theme');

        if (!loggedIn) {
          return (isPublic || isGuestAllowed) ? null : '/login';
        }

        final isAuthor = auth.role == 'author' || auth.role == 'admin';
        if (location == '/' || location == '/login' || location == '/register' || location == '/onboarding') {
          if (auth.lastGoogleNewAccount) {
            return keepClassicPlaygroundReturn('/role-choice', state.uri);
          }
          if (returnsToClassicPlayground(state.uri)) {
            return classicPlaygroundPath;
          }
          return isAuthor ? '/author-home' : '/home';
        }
        // Beranda harus cocok dengan peran; halaman lain memakai Navigator.push
        // sehingga tidak perlu aturan tambahan.
        if (location == '/home' && isAuthor) return '/author-home';
        if (location == '/author-home' && !isAuthor) return '/home';
        return null;
      },
      routes: [
        GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
        GoRoute(
          path: classicPlaygroundPath,
          builder: (context, state) => const ClassicPlaygroundScreen(),
        ),
        GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
        GoRoute(
          path: '/register',
          builder: (context, state) => const RegisterScreen(),
        ),
        GoRoute(
          path: '/onboarding',
          builder: (context, state) => const OnboardingScreen(),
        ),
        GoRoute(
          path: '/role-choice',
          builder: (context, state) => const RoleChoiceScreen(),
        ),
        GoRoute(
          path: '/author-onboarding',
          builder: (context, state) => const AuthorOnboardingScreen(),
        ),
        GoRoute(
          path: '/home',
          builder: (context, state) => const MasterScreen(role: 'reader'),
        ),
        GoRoute(
          path: '/author-home',
          builder: (context, state) => const MasterScreen(role: 'author'),
        ),
        GoRoute(
          path: '/series/:series',
          builder: (context, state) => SeriesAppLink(
            key: ValueKey(state.uri.path),
            series: state.pathParameters['series']!,
          ),
          routes: [
            GoRoute(
              path: ':episode',
              builder: (context, state) => SeriesAppLink(
                key: ValueKey(state.uri.toString()),
                series: state.pathParameters['series']!,
                episode: state.pathParameters['episode'],
                panelUid: state.uri.queryParameters['panel'],
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/reading/:seriesId/:episodeId',
          builder: (context, state) {
            final sId =
                int.tryParse(state.pathParameters['seriesId'] ?? '0') ?? 0;
            final eId =
                int.tryParse(state.pathParameters['episodeId'] ?? '0') ?? 0;
            return ReadingScreen(seriesId: sId, episodeId: eId);
          },
        ),
        GoRoute(
          path: '/notifications',
          builder: (context, state) => const NotificationScreen(),
        ),
        GoRoute(
          path: '/design-theme',
          builder: (context, state) => const DesignThemeScreen(),
        ),
      ],
    );
  }
}
