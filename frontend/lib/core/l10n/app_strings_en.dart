import 'package:intl/intl.dart';
import 'package:timeago/timeago.dart' as timeago;

import 'app_strings.dart';

class AppStringsEn extends AppStrings {
  const AppStringsEn();

  static AppStrings get current => AppStrings.current;

  static String translateServerMessage(String msg, String langCode) =>
      AppStrings.translateServerMessage(msg, langCode);

  static const List<String> _monthsShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  String get code => 'en';

  @override
  String get languageName => 'English';

  @override
  String get englishLanguageName => 'English';

  @override
  String get indonesianLanguageName => 'Bahasa Indonesia';

  @override
  String tr(String en, String id) => en;

  @override
  String formatDate(DateTime date) {
    final local = date.toLocal();
    final month = _monthsShort[local.month - 1];
    return '${local.day} $month ${local.year}';
  }

  @override
  String formatShortDate(DateTime date) {
    final local = date.toLocal();
    final month = _monthsShort[local.month - 1];
    return '${local.day} $month';
  }

  @override
  String formatNumber(num value) {
    try {
      return NumberFormat.decimalPattern('en_US').format(value);
    } catch (_) {
      return value.toString();
    }
  }

  @override
  String formatTimeAgo(DateTime date) {
    return timeago.format(date, locale: 'en');
  }

  // Core / Network / Generic Errors
  @override
  String get genericErrorMessage => 'Something went wrong. Please try again.';

  @override
  String get networkTimeoutMessage =>
      'Connection timed out. Check your internet connection and try again.';

  @override
  String get networkOfflineMessage =>
      'Unable to connect to the server. Check your internet connection.';

  @override
  String get sessionExpiredMessage =>
      'Your session has expired. Please sign in again.';

  @override
  String get serverUnavailableMessage =>
      'The server is temporarily unavailable. Please try again shortly.';

  @override
  String get loadFailedTitle => 'Failed to load content';

  @override
  String get loadFailedSubtitle =>
      'Please check your internet connection and try again.';

  // Common Actions
  @override
  String get retry => 'Try Again';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get save => 'Save';

  @override
  String get saveChanges => 'Save Changes';

  @override
  String get saving => 'Saving...';

  @override
  String get delete => 'Delete';

  @override
  String get edit => 'Edit';

  @override
  String get confirm => 'Confirm';

  @override
  String get back => 'Back';

  @override
  String get next => 'Next';

  @override
  String get done => 'Done';

  @override
  String get search => 'Search';

  @override
  String get loading => 'Loading...';

  @override
  String get refresh => 'Refresh';

  @override
  String get seeAll => 'See All';

  @override
  String get viewDetails => 'View Details';

  @override
  String get submit => 'Submit';

  @override
  String get copy => 'Copy';

  @override
  String get copiedToClipboard => 'Copied to clipboard';

  @override
  String get share => 'Share';

  @override
  String get optionalLabel => 'Optional';

  @override
  String get requiredField => 'Required';

  // MasterScreen Navigation & Author FAB Sheet
  @override
  String get navHome => 'Home';

  @override
  String get navExplore => 'Explore';

  @override
  String get navLeaderboard => 'Leaderboard';

  @override
  String get navLibrary => 'Library';

  @override
  String get navProfile => 'Profile';

  @override
  String get navDashboard => 'Dashboard';

  @override
  String get navMySeries => 'My Series';

  @override
  String get navAnalytics => 'Analytics';

  @override
  String get createNewContent => 'Create New Content';

  @override
  String get createNewSeries => 'Create New Series';

  @override
  String get createNewSeriesSubtitle => 'Start an AU story or webtoon from scratch';

  @override
  String get writeNewEpisode => 'Write New Episode';

  @override
  String get writeNewEpisodeSubtitle => 'Add a new chapter to an existing series';

  @override
  String get openAuBuilder => 'Open AU Builder';

  @override
  String get openAuBuilderSubtitle => 'Compose interactive chat & social episodes';

  @override
  String get selectSeriesForEpisodeTitle => 'Select a Series';

  @override
  String get noSeriesFoundCreateFirst =>
      'You have no series yet. Create your first series to begin.';

  // Language Selector
  @override
  String get systemLanguage => 'System Language';

  @override
  String get chooseLanguageTitle => 'Select Language';

  @override
  String get chooseLanguageSubtitle =>
      'Choose your preferred display language for AltVerse';

  @override
  String get languageUpdatedMessage => 'Display language switched to English';

  // Format Filters & Home Screen
  @override
  String get allFormats => 'All Formats';

  @override
  String get auModernFormat => 'AU Modern (Phone Sim)';

  @override
  String get auClassicFormat => 'AU Classic (Chat & Thread)';

  @override
  String get homeSearchTooltip => 'Search stories';

  @override
  String get homeNotificationsTooltip => 'Notifications';

  @override
  String get homeContinueReading => 'Continue Reading';

  @override
  String get homeDailyPicks => 'Daily Picks';

  @override
  String get homeTrendingNow => 'Trending Now';

  @override
  String get homeNewReleases => 'New Releases';

  @override
  String get homeRecommendedForYou => 'Recommended for You';

  @override
  String get homePopularAuthors => 'Popular Creators';

  @override
  String get homeEmptyTitle => 'No stories available yet';

  @override
  String get homeEmptySubtitle =>
      'Try switching format filters or pull down to refresh.';

  @override
  String get homeLoadErrorMessage =>
      'Unable to load stories right now. Please try again.';

  @override
  String episodeCountLabel(int count) =>
      count == 1 ? '1 Episode' : '$count Episodes';

  @override
  String chapterProgressLabel(int number) => 'Ep. $number';

  // Settings Screen & Account Deletion
  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAccountSection => 'Account';

  @override
  String get settingsPreferencesSection => 'Preferences';

  @override
  String get settingsSecuritySection => 'Security';

  @override
  String get settingsSupportSection => 'Support & Legal';

  @override
  String get settingsAboutSection => 'About';

  @override
  String get settingsDangerZoneSection => 'Danger Zone';

  @override
  String get settingsEditProfile => 'Edit Profile';

  @override
  String get settingsChangePassword => 'Change Password';

  @override
  String get settingsCurrentPassword => 'Current Password';

  @override
  String get settingsNewPassword => 'New Password';

  @override
  String get settingsConfirmNewPassword => 'Confirm New Password';

  @override
  String get settingsPasswordChangedSuccess => 'Password updated successfully.';

  @override
  String get settingsPasswordMismatch => 'New passwords do not match.';

  @override
  String get settingsGoogleAccount => 'Google Account';

  @override
  String get settingsGoogleLinked => 'Connected';

  @override
  String get settingsGoogleNotLinked => 'Not connected';

  @override
  String get settingsLinkGoogle => 'Connect Google Account';

  @override
  String get settingsNotifications => 'Notification Settings';

  @override
  String get settingsPushNotifications => 'Push Notifications';

  @override
  String get settingsEmailNotifications => 'Email Updates';

  @override
  String get settingsReadingPreferences => 'Reading Preferences';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsThemeColor => 'Accent Color';

  @override
  String get settingsDesignTheme => 'Design Theme';

  @override
  String get settingsHelpCenter => 'Help Center';

  @override
  String get settingsMyReports => 'My Reports';

  @override
  String get settingsTermsOfService => 'Terms of Service';

  @override
  String get settingsPrivacyPolicy => 'Privacy Policy';

  @override
  String get settingsAppVersion => 'App Version';

  @override
  String get settingsSignOut => 'Sign Out';

  @override
  String get settingsSignOutConfirmTitle => 'Sign Out?';

  @override
  String get settingsSignOutConfirmBody =>
      'Are you sure you want to sign out of your account?';

  @override
  String get deleteAccountTitle => 'Delete Account';

  @override
  String get deleteAccountSubtitle =>
      'Permanently delete your account and personal data';

  @override
  String get deleteAccountWarning =>
      'This action is permanent and cannot be undone. Your reading history, library, and profile will be permanently removed.';

  @override
  String get deleteAccountPasswordLabel => 'Confirm Your Password';

  @override
  String get deleteAccountPasswordHint => 'Enter your account password';

  @override
  String get deleteAccountTypePrompt => 'Type DELETE to confirm';

  @override
  String get deleteAccountConfirmWord => 'DELETE';

  @override
  String get deleteAccountReasonLabel => 'Reason for leaving (optional)';

  @override
  String get deleteAccountReasonHint => 'Tell us how we can improve';

  @override
  String get deleteAccountAction => 'Delete My Account';

  @override
  String get deleteAccountSuccess => 'Your account has been permanently deleted.';

  // Auth (Login, Register, Consent, Onboarding, Forgot Password, Role Choice)
  @override
  String get loginWelcomeTitle => 'Welcome Back';

  @override
  String get loginWelcomeSubtitle =>
      'Sign in to continue exploring interactive AU stories';

  @override
  String get emailLabel => 'Email';

  @override
  String get emailHint => 'name@example.com';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordHint => 'Enter your password';

  @override
  String get confirmPasswordLabel => 'Confirm Password';

  @override
  String get usernameLabel => 'Username';

  @override
  String get usernameHint => 'Choose a unique username';

  @override
  String get displayNameLabel => 'Display Name';

  @override
  String get displayNameHint => 'Your public reader or pen name';

  @override
  String get forgotPasswordQuestion => 'Forgot password?';

  @override
  String get signInButton => 'Sign In';

  @override
  String get signUpButton => 'Create Account';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get orContinueWith => 'or continue with';

  @override
  String get noAccountPrompt => 'Don\'t have an account?';

  @override
  String get haveAccountPrompt => 'Already have an account?';

  @override
  String get registerTitle => 'Create Account';

  @override
  String get registerSubtitle =>
      'Join AltVerse to read and create interactive stories';

  @override
  String get consentTermsPrefix => 'I agree to the ';

  @override
  String get consentTermsLink => 'Terms of Service';

  @override
  String get consentAnd => ' and ';

  @override
  String get consentPrivacyLink => 'Privacy Policy';

  @override
  String get consentAgeConfirmation =>
      'I confirm that I am at least 13 years old';

  @override
  String get consentRequiredError =>
      'Please accept the Terms of Service, Privacy Policy, and age requirement to continue.';

  @override
  String get forgotPasswordTitle => 'Reset Password';

  @override
  String get forgotPasswordSubtitle =>
      'Enter your registered email address to receive a password reset code.';

  @override
  String get sendResetCodeButton => 'Send Reset Code';

  @override
  String get resetCodeLabel => 'Verification Code';

  @override
  String get resetPasswordButton => 'Update Password';

  @override
  String get passwordResetSuccess =>
      'Your password has been reset. Please sign in.';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get onboardingGetStarted => 'Get Started';

  @override
  String get roleChoiceTitle => 'Choose Your Mode';

  @override
  String get roleChoiceSubtitle =>
      'You can switch between Reader and Creator modes anytime from your profile.';

  @override
  String get roleReaderTitle => 'Reader';

  @override
  String get roleReaderSubtitle =>
      'Discover interactive AU chats, phone simulations, and serialized fiction.';

  @override
  String get roleAuthorTitle => 'Creator';

  @override
  String get roleAuthorSubtitle =>
      'Build interactive worlds, publish episodes, and grow your audience.';

  @override
  String get switchToAuthorMode => 'Switch to Creator Mode';

  @override
  String get switchToReaderMode => 'Switch to Reader Mode';

  // Reader & Profile Screens
  @override
  String get searchHint => 'Search stories, genres, or creators...';

  @override
  String get searchEmptyTitle => 'No matching stories found';

  @override
  String get searchEmptySubtitle =>
      'Try another keyword, tag, or format filter.';

  @override
  String get searchRecentTitle => 'Recent Searches';

  @override
  String get searchClearHistory => 'Clear All';

  @override
  String get libraryTitle => 'My Library';

  @override
  String get libraryTabBookmarks => 'Saved';

  @override
  String get libraryTabHistory => 'History';

  @override
  String get libraryTabLiked => 'Liked';

  @override
  String get libraryTabCollections => 'Collections';

  @override
  String get libraryEmptyBookmarks => 'No saved stories yet';

  @override
  String get libraryEmptyHistory => 'Your reading history is empty';

  @override
  String get seriesSynopsisTitle => 'Synopsis';

  @override
  String get seriesEpisodesTitle => 'Episodes';

  @override
  String get seriesCommentsTitle => 'Comments';

  @override
  String get seriesStartReading => 'Start Reading';

  @override
  String get seriesContinueReading => 'Continue Reading';

  @override
  String get seriesBookmarkAction => 'Save to Library';

  @override
  String get seriesBookmarked => 'Saved in Library';

  @override
  String get seriesShareAction => 'Share Series';

  @override
  String get seriesReportAction => 'Report Series';

  @override
  String get readingNextEpisode => 'Next Episode';

  @override
  String get readingPreviousEpisode => 'Previous Episode';

  @override
  String get readingUnlockEpisodeTitle => 'Unlock Episode';

  @override
  String get readingUnlockWithCoins => 'Unlock with Coins';

  @override
  String get readingWriteCommentHint => 'Write a comment...';

  @override
  String get readingNoCommentsYet => 'No comments yet. Start the conversation!';

  @override
  String get activityTitle => 'Activity';

  @override
  String get followingTitle => 'Following';

  @override
  String get followersTitle => 'Followers';

  @override
  String get followAction => 'Follow';

  @override
  String get followingStatus => 'Following';

  @override
  String get unfollowAction => 'Unfollow';

  @override
  String get collectionsTitle => 'Collections';

  @override
  String get createCollectionTitle => 'New Collection';

  @override
  String get myCommentsTitle => 'My Comments';

  @override
  String get readerProfileTitle => 'Reader Profile';

  @override
  String get authorProfileTitle => 'Creator Profile';

  // Shared Screens (Notifications, Reports, Help Center)
  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsMarkAllRead => 'Mark all as read';

  @override
  String get notificationsEmptyTitle => 'No notifications yet';

  @override
  String get notificationsEmptySubtitle =>
      'Updates on new episodes, replies, and rewards will appear here.';

  @override
  String get reportsTitle => 'My Reports';

  @override
  String get reportsEmptyTitle => 'No submitted reports';

  @override
  String get reportsEmptySubtitle =>
      'Content reports you submit for moderation will be listed here.';

  @override
  String get reportDialogTitle => 'Report Content';

  @override
  String get reportReasonSpam => 'Spam or misleading content';

  @override
  String get reportReasonHarassment => 'Harassment or hate speech';

  @override
  String get reportReasonInappropriate => 'Mature or inappropriate content';

  @override
  String get reportReasonCopyright => 'Copyright or plagiarism violation';

  @override
  String get reportReasonOther => 'Other policy violation';

  @override
  String get reportDetailsHint =>
      'Provide additional context to help our moderation team...';

  @override
  String get reportSubmitButton => 'Submit Report';

  @override
  String get reportSuccessMessage =>
      'Thank you. Your report has been submitted for review.';

  @override
  String get helpCenterTitle => 'Help Center';

  @override
  String get helpCenterSearchHint => 'Search help topics and FAQs...';

  @override
  String get helpCenterContactSupport => 'Contact Support';

  // Gamification & Wallet
  @override
  String get leaderboardTitle => 'Leaderboard';

  @override
  String get leaderboardTopReaders => 'Top Readers';

  @override
  String get leaderboardTopAuthors => 'Top Creators';

  @override
  String get leaderboardDaily => 'Daily';

  @override
  String get leaderboardWeekly => 'Weekly';

  @override
  String get leaderboardMonthly => 'Monthly';

  @override
  String get leaderboardAllTime => 'All Time';

  @override
  String get missionsTitle => 'Missions & Rewards';

  @override
  String get missionsDailyTab => 'Daily Missions';

  @override
  String get missionsAchievementsTab => 'Achievements';

  @override
  String get missionsClaimAction => 'Claim';

  @override
  String get missionsClaimedStatus => 'Claimed';

  @override
  String get badgesTitle => 'Badges';

  @override
  String get badgeCollectionTitle => 'Badge Collection';

  @override
  String get dailyRewardTitle => 'Daily Check-In';

  @override
  String get dailyRewardClaimButton => 'Claim Today\'s Reward';

  @override
  String get dailyRewardClaimedToday => 'Checked In Today';

  @override
  String get gamificationDashboardTitle => 'Rewards & Rank';

  @override
  String get rankingInfoTitle => 'Ranking Guide';

  @override
  String get readerGuideTitle => 'Reader Guide';

  @override
  String get tierBenefitTitle => 'Tier Benefits';

  @override
  String get walletTitle => 'Coin Wallet';

  @override
  String get walletCoinBalance => 'Coin Balance';

  @override
  String get walletTopUpTab => 'Top Up';

  @override
  String get walletHistoryTab => 'Transactions';

  @override
  String get walletSelectPackage => 'Select Coin Package';

  @override
  String get walletPayWithQris => 'Pay via QRIS';

  @override
  String get walletConfirmWhatsApp => 'Confirm via WhatsApp Admin';

  @override
  String get walletPendingPaymentTitle => 'Pending Verification';

  // Author Studio & Monetization
  @override
  String get authorDashboardTitle => 'Creator Dashboard';

  @override
  String get authorTotalViews => 'Total Reads';

  @override
  String get authorTotalLikes => 'Total Likes';

  @override
  String get authorTotalSubscribers => 'Bookmarks';

  @override
  String get authorTotalEarnings => 'Coin Revenue';

  @override
  String get seriesManagementTitle => 'My Series';

  @override
  String get seriesFilterAll => 'All';

  @override
  String get seriesFilterPublished => 'Published';

  @override
  String get seriesFilterDraft => 'Drafts';

  @override
  String get createSeriesTitle => 'Create New Series';

  @override
  String get editSeriesTitle => 'Edit Series';

  @override
  String get seriesTitleLabel => 'Series Title';

  @override
  String get seriesSynopsisLabel => 'Synopsis';

  @override
  String get seriesGenreLabel => 'Genre';

  @override
  String get seriesFormatLabel => 'Story Format';

  @override
  String get seriesPublishAction => 'Publish Series';

  @override
  String get seriesSaveDraftAction => 'Save as Draft';

  @override
  String get episodeManagementTitle => 'Manage Episodes';

  @override
  String get analyticsTitle => 'Performance Analytics';

  @override
  String get auBuilderTitle => 'AU Builder';

  @override
  String get authorGuideTitle => 'Creator Guide';

  @override
  String get authorNotificationsTitle => 'Creator Notifications';

  @override
  String get authorProTitle => 'Author Pro';

  @override
  String get authorProActiveUntil => 'Active until';

  @override
  String get authorProUpgradeAction => 'Upgrade to Author Pro';

  @override
  String get withdrawalTitle => 'Withdraw Funds';

  @override
  String get withdrawalAvailableBalance => 'Withdrawable Balance';

  @override
  String get withdrawalAmountLabel => 'Withdrawal Amount (Coins)';

  @override
  String get withdrawalBankNameLabel => 'Bank / E-Wallet';

  @override
  String get withdrawalAccountNumberLabel => 'Account Number';

  @override
  String get withdrawalAccountHolderLabel => 'Account Holder Name';

  @override
  String get withdrawalSubmitAction => 'Request Withdrawal';

  @override
  String get withdrawalHistoryTitle => 'Withdrawal History';
}
