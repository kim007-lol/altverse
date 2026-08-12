import 'package:au_reader/core/l10n/app_strings.dart';
import 'package:au_reader/core/l10n/app_strings_en.dart';
import 'package:au_reader/core/l10n/app_strings_id.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/shared/providers/notification_provider.dart';
import 'package:au_reader/features/shared/screens/settings_screen.dart';
import 'package:au_reader/shared/widgets/master_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubAuthApi implements AuthApi {
  final List<Map<String, dynamic>> putBodies = [];

  @override
  void connectRealtime() {}

  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) async => ApiResponse(success: true, message: 'OK', data: {'data': {}});

  @override
  Future<ApiResponse> put(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    if (body != null) putBodies.add(Map<String, dynamic>.from(body));
    return ApiResponse(success: true, message: 'OK', data: {'data': {}});
  }

  @override
  Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async => ApiResponse(
    success: true,
    message: 'OK',
    data: {
      'data': {
        'access_token': 'fixture-access',
        'refresh_token': 'fixture-refresh',
        'user': {
          'id': 42,
          'role': 'reader',
          'name': 'Bilingual Tester',
          'email': 'tester@example.test',
          'language_preference': 'en',
        },
      },
    },
  );
}

bool _containsEmoji(String input) {
  for (final rune in input.runes) {
    if (rune >= 0x1F000 ||
        (rune >= 0x2600 && rune <= 0x27BF) ||
        (rune >= 0x2B00 && rune <= 0x2BFF) ||
        rune == 0xFE0F ||
        rune == 0x200D) {
      return true;
    }
  }
  return false;
}

List<String> _collectAllStrings(AppStrings s) {
  final sampleDate = DateTime(2026, 8, 17);
  return [
    s.code,
    s.languageName,
    s.englishLanguageName,
    s.indonesianLanguageName,
    s.formatDate(sampleDate),
    s.formatShortDate(sampleDate),
    s.formatNumber(12500),
    s.formatTimeAgo(sampleDate),
    s.genericErrorMessage,
    s.networkTimeoutMessage,
    s.networkOfflineMessage,
    s.sessionExpiredMessage,
    s.serverUnavailableMessage,
    s.loadFailedTitle,
    s.loadFailedSubtitle,
    s.retry,
    s.cancel,
    s.close,
    s.save,
    s.saveChanges,
    s.saving,
    s.delete,
    s.edit,
    s.confirm,
    s.back,
    s.next,
    s.done,
    s.search,
    s.loading,
    s.refresh,
    s.seeAll,
    s.viewDetails,
    s.submit,
    s.copy,
    s.copiedToClipboard,
    s.share,
    s.optionalLabel,
    s.requiredField,
    s.navHome,
    s.navExplore,
    s.navLeaderboard,
    s.navLibrary,
    s.navProfile,
    s.navDashboard,
    s.navMySeries,
    s.navAnalytics,
    s.createNewContent,
    s.createNewSeries,
    s.createNewSeriesSubtitle,
    s.writeNewEpisode,
    s.writeNewEpisodeSubtitle,
    s.openAuBuilder,
    s.openAuBuilderSubtitle,
    s.selectSeriesForEpisodeTitle,
    s.noSeriesFoundCreateFirst,
    s.systemLanguage,
    s.chooseLanguageTitle,
    s.chooseLanguageSubtitle,
    s.languageUpdatedMessage,
    s.allFormats,
    s.auModernFormat,
    s.auClassicFormat,
    s.homeSearchTooltip,
    s.homeNotificationsTooltip,
    s.homeContinueReading,
    s.homeDailyPicks,
    s.homeTrendingNow,
    s.homeNewReleases,
    s.homeRecommendedForYou,
    s.homePopularAuthors,
    s.homeEmptyTitle,
    s.homeEmptySubtitle,
    s.homeLoadErrorMessage,
    s.episodeCountLabel(5),
    s.chapterProgressLabel(3),
    s.settingsTitle,
    s.settingsAccountSection,
    s.settingsPreferencesSection,
    s.settingsSecuritySection,
    s.settingsSupportSection,
    s.settingsAboutSection,
    s.settingsDangerZoneSection,
    s.settingsEditProfile,
    s.settingsChangePassword,
    s.settingsCurrentPassword,
    s.settingsNewPassword,
    s.settingsConfirmNewPassword,
    s.settingsPasswordChangedSuccess,
    s.settingsPasswordMismatch,
    s.settingsGoogleAccount,
    s.settingsGoogleLinked,
    s.settingsGoogleNotLinked,
    s.settingsLinkGoogle,
    s.settingsNotifications,
    s.settingsPushNotifications,
    s.settingsEmailNotifications,
    s.settingsReadingPreferences,
    s.settingsAppearance,
    s.settingsThemeColor,
    s.settingsDesignTheme,
    s.settingsHelpCenter,
    s.settingsMyReports,
    s.settingsTermsOfService,
    s.settingsPrivacyPolicy,
    s.settingsAppVersion,
    s.settingsSignOut,
    s.settingsSignOutConfirmTitle,
    s.settingsSignOutConfirmBody,
    s.deleteAccountTitle,
    s.deleteAccountSubtitle,
    s.deleteAccountWarning,
    s.deleteAccountPasswordLabel,
    s.deleteAccountPasswordHint,
    s.deleteAccountTypePrompt,
    s.deleteAccountConfirmWord,
    s.deleteAccountReasonLabel,
    s.deleteAccountReasonHint,
    s.deleteAccountAction,
    s.deleteAccountSuccess,
    s.loginWelcomeTitle,
    s.loginWelcomeSubtitle,
    s.emailLabel,
    s.emailHint,
    s.passwordLabel,
    s.passwordHint,
    s.confirmPasswordLabel,
    s.usernameLabel,
    s.usernameHint,
    s.displayNameLabel,
    s.displayNameHint,
    s.forgotPasswordQuestion,
    s.signInButton,
    s.signUpButton,
    s.continueWithGoogle,
    s.orContinueWith,
    s.noAccountPrompt,
    s.haveAccountPrompt,
    s.registerTitle,
    s.registerSubtitle,
    s.consentTermsPrefix,
    s.consentTermsLink,
    s.consentAnd,
    s.consentPrivacyLink,
    s.consentAgeConfirmation,
    s.consentRequiredError,
    s.forgotPasswordTitle,
    s.forgotPasswordSubtitle,
    s.sendResetCodeButton,
    s.resetCodeLabel,
    s.resetPasswordButton,
    s.passwordResetSuccess,
    s.onboardingSkip,
    s.onboardingGetStarted,
    s.roleChoiceTitle,
    s.roleChoiceSubtitle,
    s.roleReaderTitle,
    s.roleReaderSubtitle,
    s.roleAuthorTitle,
    s.roleAuthorSubtitle,
    s.switchToAuthorMode,
    s.switchToReaderMode,
    s.searchHint,
    s.searchEmptyTitle,
    s.searchEmptySubtitle,
    s.searchRecentTitle,
    s.searchClearHistory,
    s.libraryTitle,
    s.libraryTabBookmarks,
    s.libraryTabHistory,
    s.libraryTabLiked,
    s.libraryTabCollections,
    s.libraryEmptyBookmarks,
    s.libraryEmptyHistory,
    s.seriesSynopsisTitle,
    s.seriesEpisodesTitle,
    s.seriesCommentsTitle,
    s.seriesStartReading,
    s.seriesContinueReading,
    s.seriesBookmarkAction,
    s.seriesBookmarked,
    s.seriesShareAction,
    s.seriesReportAction,
    s.readingNextEpisode,
    s.readingPreviousEpisode,
    s.readingUnlockEpisodeTitle,
    s.readingUnlockWithCoins,
    s.readingWriteCommentHint,
    s.readingNoCommentsYet,
    s.activityTitle,
    s.followingTitle,
    s.followersTitle,
    s.followAction,
    s.followingStatus,
    s.unfollowAction,
    s.collectionsTitle,
    s.createCollectionTitle,
    s.myCommentsTitle,
    s.readerProfileTitle,
    s.authorProfileTitle,
    s.notificationsTitle,
    s.notificationsMarkAllRead,
    s.notificationsEmptyTitle,
    s.notificationsEmptySubtitle,
    s.reportsTitle,
    s.reportsEmptyTitle,
    s.reportsEmptySubtitle,
    s.reportDialogTitle,
    s.reportReasonSpam,
    s.reportReasonHarassment,
    s.reportReasonInappropriate,
    s.reportReasonCopyright,
    s.reportReasonOther,
    s.reportDetailsHint,
    s.reportSubmitButton,
    s.reportSuccessMessage,
    s.helpCenterTitle,
    s.helpCenterSearchHint,
    s.helpCenterContactSupport,
    s.leaderboardTitle,
    s.leaderboardTopReaders,
    s.leaderboardTopAuthors,
    s.leaderboardDaily,
    s.leaderboardWeekly,
    s.leaderboardMonthly,
    s.leaderboardAllTime,
    s.missionsTitle,
    s.missionsDailyTab,
    s.missionsAchievementsTab,
    s.missionsClaimAction,
    s.missionsClaimedStatus,
    s.badgesTitle,
    s.badgeCollectionTitle,
    s.dailyRewardTitle,
    s.dailyRewardClaimButton,
    s.dailyRewardClaimedToday,
    s.gamificationDashboardTitle,
    s.rankingInfoTitle,
    s.readerGuideTitle,
    s.tierBenefitTitle,
    s.walletTitle,
    s.walletCoinBalance,
    s.walletTopUpTab,
    s.walletHistoryTab,
    s.walletSelectPackage,
    s.walletPayWithQris,
    s.walletConfirmWhatsApp,
    s.walletPendingPaymentTitle,
    s.authorDashboardTitle,
    s.authorTotalViews,
    s.authorTotalLikes,
    s.authorTotalSubscribers,
    s.authorTotalEarnings,
    s.seriesManagementTitle,
    s.seriesFilterAll,
    s.seriesFilterPublished,
    s.seriesFilterDraft,
    s.createSeriesTitle,
    s.editSeriesTitle,
    s.seriesTitleLabel,
    s.seriesSynopsisLabel,
    s.seriesGenreLabel,
    s.seriesFormatLabel,
    s.seriesPublishAction,
    s.seriesSaveDraftAction,
    s.episodeManagementTitle,
    s.analyticsTitle,
    s.auBuilderTitle,
    s.authorGuideTitle,
    s.authorNotificationsTitle,
    s.authorProTitle,
    s.authorProActiveUntil,
    s.authorProUpgradeAction,
    s.withdrawalTitle,
    s.withdrawalAvailableBalance,
    s.withdrawalAmountLabel,
    s.withdrawalBankNameLabel,
    s.withdrawalAccountNumberLabel,
    s.withdrawalAccountHolderLabel,
    s.withdrawalSubmitAction,
    s.withdrawalHistoryTitle,
  ];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.setLanguageCode('en');
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://l10n.fixture.test/api/v1');
  });

  tearDown(() async {
    ApiService.setClientForTesting(null);
    ApiService.setLanguageCode('en');
    dotenv.clean();
  });

  group('AppStrings parity & compliance', () {
    test('AppStringsEn and AppStringsId have non-empty strings, zero emojis, zero em-dashes', () {
      const en = AppStringsEn();
      const id = AppStringsId();

      expect(AppStrings.forCode('en'), isA<AppStringsEn>());
      expect(AppStrings.forCode('id'), isA<AppStringsId>());
      expect(AppStrings.forCode('id-ID'), isA<AppStringsId>());
      expect(AppStrings.forCode(null), isA<AppStringsEn>());
      expect(AppStrings.forCode('fr'), isA<AppStringsEn>());

      final enValues = _collectAllStrings(en);
      final idValues = _collectAllStrings(id);
      expect(enValues.length, idValues.length);

      for (var i = 0; i < enValues.length; i++) {
        expect(enValues[i].trim(), isNotEmpty, reason: 'EN entry #$i is empty');
        expect(idValues[i].trim(), isNotEmpty, reason: 'ID entry #$i is empty');
        expect(_containsEmoji(enValues[i]), isFalse, reason: 'Emoji in EN: ${enValues[i]}');
        expect(_containsEmoji(idValues[i]), isFalse, reason: 'Emoji in ID: ${idValues[i]}');
        expect(enValues[i].contains('\u2014'), isFalse, reason: 'Em-dash in EN: ${enValues[i]}');
        expect(idValues[i].contains('\u2014'), isFalse, reason: 'Em-dash in ID: ${idValues[i]}');
      }

      // Locale-aware dates
      final augustDate = DateTime(2026, 8, 17);
      expect(en.formatDate(augustDate), '17 Aug 2026');
      expect(id.formatDate(augustDate), '17 Agu 2026');
      expect(en.formatShortDate(augustDate), '17 Aug');
      expect(id.formatShortDate(augustDate), '17 Agu');
    });

    test('AppStrings.translateServerMessage translates bidirectionally between EN and ID', () {
      expect(
        AppStrings.translateServerMessage('Saldo koin tidak mencukupi', 'en'),
        'Insufficient coin balance.',
      );
      expect(
        AppStrings.translateServerMessage('Insufficient coin balance.', 'id'),
        'Saldo koin tidak mencukupi.',
      );
      expect(
        AppStrings.translateServerMessage('Minimal penarikan adalah 500 coin', 'en'),
        'Minimum withdrawal is 500 coins.',
      );
      expect(
        AppStrings.translateServerMessage('Minimum withdrawal is 500 coins.', 'id'),
        'Minimal penarikan adalah 500 coin',
      );
    });
  });

  group('AuthProvider locale state & persistence', () {
    test('defaults to en, switches to id and persists, then switches back to en', () async {
      final api = _StubAuthApi();
      final auth = AuthProvider(http: api);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(auth.locale, const Locale('en'));
      expect(auth.languageCode, 'en');
      expect(auth.strings, isA<AppStringsEn>());
      expect(ApiService.languageCode, 'en');

      await auth.setLanguage('id', syncServer: false);
      expect(auth.locale, const Locale('id'));
      expect(auth.languageCode, 'id');
      expect(auth.strings, isA<AppStringsId>());
      expect(ApiService.languageCode, 'id');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('pref_language_code'), 'id');

      await auth.setLanguage('en', syncServer: false);
      expect(auth.locale, const Locale('en'));
      expect(auth.languageCode, 'en');
      expect(auth.strings, isA<AppStringsEn>());
      expect(ApiService.languageCode, 'en');
      expect(prefs.getString('pref_language_code'), 'en');
    });
  });

  group('Live UI language switching (EN -> ID -> EN)', () {
    testWidgets('SettingsScreen updates labels live without restart', (tester) async {
      ApiService.setClientForTesting(
        MockClient((request) async => http.Response('{"data":{}}', 200)),
      );
      final auth = AuthProvider(http: _StubAuthApi());
      await auth.login(email: 'tester@example.test', password: 'secret');

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: Consumer<AuthProvider>(
            builder: (context, provider, _) => MaterialApp(
              locale: provider.locale,
              supportedLocales: const [Locale('en'), Locale('id')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const SettingsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('System Language'), findsOneWidget);

      await auth.setLanguage('id', syncServer: false);
      await tester.pumpAndSettle();

      expect(find.text('Pengaturan'), findsOneWidget);
      expect(find.text('Bahasa Sistem'), findsOneWidget);

      await auth.setLanguage('en', syncServer: false);
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('System Language'), findsOneWidget);
    });

    testWidgets('MasterScreen updates bottom navigation live EN -> ID -> EN', (tester) async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.url.path.contains('/notifications/unread-count')) {
            return http.Response('{"data":{"unread_count":0}}', 200);
          }
          if (request.url.path.contains('/reader/fyp')) {
            return http.Response(
              '{"data":{"featured":[],"trending":[],"new_releases":[],"popular_authors":[]}}',
              200,
            );
          }
          return http.Response('{"data":[]}', 200);
        }),
      );
      final auth = AuthProvider(http: _StubAuthApi());
      await auth.login(email: 'tester@example.test', password: 'secret');

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<NotificationProvider>(
              create: (_) => NotificationProvider(),
            ),
          ],
          child: Consumer<AuthProvider>(
            builder: (context, provider, _) => MaterialApp(
              locale: provider.locale,
              supportedLocales: const [Locale('en'), Locale('id')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const MasterScreen(role: 'reader'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsWidgets);
      expect(find.text('ALL FORMATS'), findsOneWidget);

      await auth.setLanguage('id', syncServer: false);
      await tester.pumpAndSettle();

      expect(find.text('Beranda'), findsWidgets);
      expect(find.text('SEMUA FORMAT'), findsOneWidget);

      await auth.setLanguage('en', syncServer: false);
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsWidgets);
      expect(find.text('ALL FORMATS'), findsOneWidget);
    });
  });
}
