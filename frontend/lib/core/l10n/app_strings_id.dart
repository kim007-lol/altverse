import 'package:intl/intl.dart';
import 'package:timeago/timeago.dart' as timeago;

import 'app_strings.dart';

class AppStringsId extends AppStrings {
  const AppStringsId();

  static AppStrings get current => AppStrings.current;

  static String translateServerMessage(String msg, String langCode) =>
      AppStrings.translateServerMessage(msg, langCode);

  static const List<String> _monthsShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  @override
  String get code => 'id';

  @override
  String get languageName => 'Bahasa Indonesia';

  @override
  String get englishLanguageName => 'English';

  @override
  String get indonesianLanguageName => 'Bahasa Indonesia';

  @override
  String tr(String en, String id) => id;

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
      return NumberFormat.decimalPattern('id_ID').format(value);
    } catch (_) {
      return value.toString();
    }
  }

  @override
  String formatTimeAgo(DateTime date) {
    return timeago.format(date, locale: 'id');
  }

  // Core / Network / Generic Errors
  @override
  String get genericErrorMessage => 'Terjadi kesalahan. Coba lagi ya.';

  @override
  String get networkTimeoutMessage =>
      'Koneksi ke server terlalu lama. Periksa jaringan Anda lalu coba lagi.';

  @override
  String get networkOfflineMessage =>
      'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.';

  @override
  String get sessionExpiredMessage =>
      'Sesi telah berakhir. Silakan login kembali.';

  @override
  String get serverUnavailableMessage =>
      'Server sedang tidak tersedia untuk sementara. Silakan coba lagi sebentar lagi.';

  @override
  String get loadFailedTitle => 'Gagal memuat konten';

  @override
  String get loadFailedSubtitle =>
      'Periksa koneksi internet Anda lalu coba lagi.';

  // Common Actions
  @override
  String get retry => 'Coba Lagi';

  @override
  String get cancel => 'Batal';

  @override
  String get close => 'Tutup';

  @override
  String get save => 'Simpan';

  @override
  String get saveChanges => 'Simpan Perubahan';

  @override
  String get saving => 'Menyimpan...';

  @override
  String get delete => 'Hapus';

  @override
  String get edit => 'Ubah';

  @override
  String get confirm => 'Konfirmasi';

  @override
  String get back => 'Kembali';

  @override
  String get next => 'Lanjut';

  @override
  String get done => 'Selesai';

  @override
  String get search => 'Cari';

  @override
  String get loading => 'Memuat...';

  @override
  String get refresh => 'Muat Ulang';

  @override
  String get seeAll => 'Lihat Semua';

  @override
  String get viewDetails => 'Lihat Detail';

  @override
  String get submit => 'Kirim';

  @override
  String get copy => 'Salin';

  @override
  String get copiedToClipboard => 'Disalin ke papan klip';

  @override
  String get share => 'Bagikan';

  @override
  String get optionalLabel => 'Opsional';

  @override
  String get requiredField => 'Wajib diisi';

  // MasterScreen Navigation & Author FAB Sheet
  @override
  String get navHome => 'Beranda';

  @override
  String get navExplore => 'Eksplor';

  @override
  String get navLeaderboard => 'Peringkat';

  @override
  String get navLibrary => 'Pustaka';

  @override
  String get navProfile => 'Profil';

  @override
  String get navDashboard => 'Dasbor';

  @override
  String get navMySeries => 'Karya Saya';

  @override
  String get navAnalytics => 'Analitik';

  @override
  String get createNewContent => 'Buat Konten Baru';

  @override
  String get createNewSeries => 'Buat Series Baru';

  @override
  String get createNewSeriesSubtitle => 'Mulai cerita AU atau webtoon dari awal';

  @override
  String get writeNewEpisode => 'Tulis Episode Baru';

  @override
  String get writeNewEpisodeSubtitle => 'Tambahkan bab baru ke series yang ada';

  @override
  String get openAuBuilder => 'Buka AU Builder';

  @override
  String get openAuBuilderSubtitle => 'Susun episode chat dan sosial interaktif';

  @override
  String get selectSeriesForEpisodeTitle => 'Pilih Series';

  @override
  String get noSeriesFoundCreateFirst =>
      'Anda belum memiliki series. Buat series pertama Anda terlebih dahulu.';

  // Language Selector
  @override
  String get systemLanguage => 'Bahasa Sistem';

  @override
  String get chooseLanguageTitle => 'Pilih Bahasa';

  @override
  String get chooseLanguageSubtitle =>
      'Pilih bahasa tampilan utama untuk AltVerse';

  @override
  String get languageUpdatedMessage =>
      'Bahasa tampilan diubah ke Bahasa Indonesia';

  // Format Filters & Home Screen
  @override
  String get allFormats => 'Semua Format';

  @override
  String get auModernFormat => 'AU Modern (Simulasi HP)';

  @override
  String get auClassicFormat => 'AU Classic (Chat & Thread)';

  @override
  String get homeSearchTooltip => 'Cari cerita';

  @override
  String get homeNotificationsTooltip => 'Notifikasi';

  @override
  String get homeContinueReading => 'Lanjutkan Membaca';

  @override
  String get homeDailyPicks => 'Pilihan Hari Ini';

  @override
  String get homeTrendingNow => 'Sedang Tren';

  @override
  String get homeNewReleases => 'Rilis Terbaru';

  @override
  String get homeRecommendedForYou => 'Rekomendasi Untukmu';

  @override
  String get homePopularAuthors => 'Kreator Populer';

  @override
  String get homeEmptyTitle => 'Belum ada cerita tersedia';

  @override
  String get homeEmptySubtitle =>
      'Coba ganti filter format atau tarik ke bawah untuk memuat ulang.';

  @override
  String get homeLoadErrorMessage =>
      'Tidak dapat memuat cerita saat ini. Silakan coba lagi.';

  @override
  String episodeCountLabel(int count) => '$count Episode';

  @override
  String chapterProgressLabel(int number) => 'Ep. $number';

  // Settings Screen & Account Deletion
  @override
  String get settingsTitle => 'Pengaturan';

  @override
  String get settingsAccountSection => 'Akun';

  @override
  String get settingsPreferencesSection => 'Preferensi';

  @override
  String get settingsSecuritySection => 'Keamanan';

  @override
  String get settingsSupportSection => 'Bantuan & Kebijakan';

  @override
  String get settingsAboutSection => 'Tentang';

  @override
  String get settingsDangerZoneSection => 'Zona Bahaya';

  @override
  String get settingsEditProfile => 'Ubah Profil';

  @override
  String get settingsChangePassword => 'Ubah Kata Sandi';

  @override
  String get settingsCurrentPassword => 'Kata Sandi Saat Ini';

  @override
  String get settingsNewPassword => 'Kata Sandi Baru';

  @override
  String get settingsConfirmNewPassword => 'Konfirmasi Kata Sandi Baru';

  @override
  String get settingsPasswordChangedSuccess => 'Kata sandi berhasil diperbarui.';

  @override
  String get settingsPasswordMismatch => 'Konfirmasi kata sandi baru tidak cocok.';

  @override
  String get settingsGoogleAccount => 'Akun Google';

  @override
  String get settingsGoogleLinked => 'Terhubung';

  @override
  String get settingsGoogleNotLinked => 'Belum terhubung';

  @override
  String get settingsLinkGoogle => 'Hubungkan Akun Google';

  @override
  String get settingsNotifications => 'Pengaturan Notifikasi';

  @override
  String get settingsPushNotifications => 'Notifikasi Push';

  @override
  String get settingsEmailNotifications => 'Pembaruan Email';

  @override
  String get settingsReadingPreferences => 'Preferensi Membaca';

  @override
  String get settingsAppearance => 'Tampilan';

  @override
  String get settingsThemeColor => 'Warna Aksen';

  @override
  String get settingsDesignTheme => 'Tema Desain';

  @override
  String get settingsHelpCenter => 'Pusat Bantuan';

  @override
  String get settingsMyReports => 'Laporan Saya';

  @override
  String get settingsTermsOfService => 'Ketentuan Layanan';

  @override
  String get settingsPrivacyPolicy => 'Kebijakan Privasi';

  @override
  String get settingsAppVersion => 'Versi Aplikasi';

  @override
  String get settingsSignOut => 'Keluar Akun';

  @override
  String get settingsSignOutConfirmTitle => 'Keluar Akun?';

  @override
  String get settingsSignOutConfirmBody =>
      'Apakah Anda yakin ingin keluar dari akun Anda?';

  @override
  String get deleteAccountTitle => 'Hapus Akun';

  @override
  String get deleteAccountSubtitle =>
      'Hapus akun dan data pribadi Anda secara permanen';

  @override
  String get deleteAccountWarning =>
      'Tindakan ini bersifat permanen dan tidak dapat dibatalkan. Riwayat baca, pustaka, dan profil Anda akan dihapus selamanya.';

  @override
  String get deleteAccountPasswordLabel => 'Konfirmasi Kata Sandi Anda';

  @override
  String get deleteAccountPasswordHint => 'Masukkan kata sandi akun Anda';

  @override
  String get deleteAccountTypePrompt => 'Ketik HAPUS untuk konfirmasi';

  @override
  String get deleteAccountConfirmWord => 'HAPUS';

  @override
  String get deleteAccountReasonLabel => 'Alasan menghapus akun (opsional)';

  @override
  String get deleteAccountReasonHint => 'Beri tahu kami apa yang perlu ditingkatkan';

  @override
  String get deleteAccountAction => 'Hapus Akun Saya';

  @override
  String get deleteAccountSuccess => 'Akun Anda telah dihapus secara permanen.';

  // Auth (Login, Register, Consent, Onboarding, Forgot Password, Role Choice)
  @override
  String get loginWelcomeTitle => 'Selamat Datang Kembali';

  @override
  String get loginWelcomeSubtitle =>
      'Masuk untuk melanjutkan menjelajahi cerita AU interaktif';

  @override
  String get emailLabel => 'Email';

  @override
  String get emailHint => 'nama@contoh.com';

  @override
  String get passwordLabel => 'Kata Sandi';

  @override
  String get passwordHint => 'Masukkan kata sandi Anda';

  @override
  String get confirmPasswordLabel => 'Konfirmasi Kata Sandi';

  @override
  String get usernameLabel => 'Username';

  @override
  String get usernameHint => 'Pilih username unik';

  @override
  String get displayNameLabel => 'Nama Tampilan';

  @override
  String get displayNameHint => 'Nama pembaca atau nama pena Anda';

  @override
  String get forgotPasswordQuestion => 'Lupa kata sandi?';

  @override
  String get signInButton => 'Masuk';

  @override
  String get signUpButton => 'Buat Akun';

  @override
  String get continueWithGoogle => 'Lanjutkan dengan Google';

  @override
  String get orContinueWith => 'atau lanjutkan dengan';

  @override
  String get noAccountPrompt => 'Belum punya akun?';

  @override
  String get haveAccountPrompt => 'Sudah punya akun?';

  @override
  String get registerTitle => 'Buat Akun';

  @override
  String get registerSubtitle =>
      'Bergabunglah dengan AltVerse untuk membaca dan membuat cerita interaktif';

  @override
  String get consentTermsPrefix => 'Saya menyetujui ';

  @override
  String get consentTermsLink => 'Ketentuan Layanan';

  @override
  String get consentAnd => ' dan ';

  @override
  String get consentPrivacyLink => 'Kebijakan Privasi';

  @override
  String get consentAgeConfirmation =>
      'Saya menyatakan bahwa saya berusia minimal 13 tahun';

  @override
  String get consentRequiredError =>
      'Harap setujui Ketentuan Layanan, Kebijakan Privasi, dan batas usia minimum untuk melanjutkan.';

  @override
  String get forgotPasswordTitle => 'Atur Ulang Kata Sandi';

  @override
  String get forgotPasswordSubtitle =>
      'Masukkan alamat email terdaftar Anda untuk menerima kode pemulihan kata sandi.';

  @override
  String get sendResetCodeButton => 'Kirim Kode Pemulihan';

  @override
  String get resetCodeLabel => 'Kode Verifikasi';

  @override
  String get resetPasswordButton => 'Perbarui Kata Sandi';

  @override
  String get passwordResetSuccess =>
      'Kata sandi Anda telah diatur ulang. Silakan masuk.';

  @override
  String get onboardingSkip => 'Lewati';

  @override
  String get onboardingGetStarted => 'Mulai Sekarang';

  @override
  String get roleChoiceTitle => 'Pilih Mode Anda';

  @override
  String get roleChoiceSubtitle =>
      'Anda dapat berpindah antara mode Pembaca dan Kreator kapan saja melalui profil Anda.';

  @override
  String get roleReaderTitle => 'Pembaca';

  @override
  String get roleReaderSubtitle =>
      'Temukan chat AU interaktif, simulasi ponsel, dan fiksi berseri.';

  @override
  String get roleAuthorTitle => 'Kreator';

  @override
  String get roleAuthorSubtitle =>
      'Bangun dunia interaktif, terbitkan episode, dan jangkau pembaca.';

  @override
  String get switchToAuthorMode => 'Beralih ke Mode Kreator';

  @override
  String get switchToReaderMode => 'Beralih ke Mode Pembaca';

  // Reader & Profile Screens
  @override
  String get searchHint => 'Cari cerita, genre, atau kreator...';

  @override
  String get searchEmptyTitle => 'Cerita tidak ditemukan';

  @override
  String get searchEmptySubtitle =>
      'Coba kata kunci, tag, atau filter format lainnya.';

  @override
  String get searchRecentTitle => 'Pencarian Terakhir';

  @override
  String get searchClearHistory => 'Hapus Semua';

  @override
  String get libraryTitle => 'Pustaka Saya';

  @override
  String get libraryTabBookmarks => 'Tersimpan';

  @override
  String get libraryTabHistory => 'Riwayat';

  @override
  String get libraryTabLiked => 'Disukai';

  @override
  String get libraryTabCollections => 'Koleksi';

  @override
  String get libraryEmptyBookmarks => 'Belum ada cerita tersimpan';

  @override
  String get libraryEmptyHistory => 'Riwayat baca Anda masih kosong';

  @override
  String get seriesSynopsisTitle => 'Sinopsis';

  @override
  String get seriesEpisodesTitle => 'Episode';

  @override
  String get seriesCommentsTitle => 'Komentar';

  @override
  String get seriesStartReading => 'Mulai Baca';

  @override
  String get seriesContinueReading => 'Lanjut Baca';

  @override
  String get seriesBookmarkAction => 'Simpan ke Pustaka';

  @override
  String get seriesBookmarked => 'Tersimpan di Pustaka';

  @override
  String get seriesShareAction => 'Bagikan Series';

  @override
  String get seriesReportAction => 'Laporkan Series';

  @override
  String get readingNextEpisode => 'Episode Berikutnya';

  @override
  String get readingPreviousEpisode => 'Episode Sebelumnya';

  @override
  String get readingUnlockEpisodeTitle => 'Buka Episode';

  @override
  String get readingUnlockWithCoins => 'Buka dengan Koin';

  @override
  String get readingWriteCommentHint => 'Tulis komentar...';

  @override
  String get readingNoCommentsYet => 'Belum ada komentar. Mulai diskusi sekarang!';

  @override
  String get activityTitle => 'Aktivitas';

  @override
  String get followingTitle => 'Mengikuti';

  @override
  String get followersTitle => 'Pengikut';

  @override
  String get followAction => 'Ikuti';

  @override
  String get followingStatus => 'Mengikuti';

  @override
  String get unfollowAction => 'Berhenti Mengikuti';

  @override
  String get collectionsTitle => 'Koleksi';

  @override
  String get createCollectionTitle => 'Koleksi Baru';

  @override
  String get myCommentsTitle => 'Komentar Saya';

  @override
  String get readerProfileTitle => 'Profil Pembaca';

  @override
  String get authorProfileTitle => 'Profil Kreator';

  // Shared Screens (Notifications, Reports, Help Center)
  @override
  String get notificationsTitle => 'Notifikasi';

  @override
  String get notificationsMarkAllRead => 'Tandai semua dibaca';

  @override
  String get notificationsEmptyTitle => 'Belum ada notifikasi';

  @override
  String get notificationsEmptySubtitle =>
      'Pembaruan episode baru, balasan komentar, dan hadiah akan muncul di sini.';

  @override
  String get reportsTitle => 'Laporan Saya';

  @override
  String get reportsEmptyTitle => 'Belum ada laporan terkirim';

  @override
  String get reportsEmptySubtitle =>
      'Laporan konten yang Anda kirimkan ke tim moderasi akan ditampilkan di sini.';

  @override
  String get reportDialogTitle => 'Laporkan Konten';

  @override
  String get reportReasonSpam => 'Spam atau konten menyesatkan';

  @override
  String get reportReasonHarassment => 'Pelecehan atau ujaran kebencian';

  @override
  String get reportReasonInappropriate => 'Konten dewasa atau tidak pantas';

  @override
  String get reportReasonCopyright => 'Pelanggaran hak cipta atau plagiarisme';

  @override
  String get reportReasonOther => 'Pelanggaran kebijakan lainnya';

  @override
  String get reportDetailsHint =>
      'Berikan keterangan tambahan untuk membantu tim moderasi kami...';

  @override
  String get reportSubmitButton => 'Kirim Laporan';

  @override
  String get reportSuccessMessage =>
      'Terima kasih. Laporan Anda telah dikirim untuk ditinjau.';

  @override
  String get helpCenterTitle => 'Pusat Bantuan';

  @override
  String get helpCenterSearchHint => 'Cari topik bantuan dan FAQ...';

  @override
  String get helpCenterContactSupport => 'Hubungi Dukungan';

  // Gamification & Wallet
  @override
  String get leaderboardTitle => 'Papan Peringkat';

  @override
  String get leaderboardTopReaders => 'Pembaca Teratas';

  @override
  String get leaderboardTopAuthors => 'Kreator Teratas';

  @override
  String get leaderboardDaily => 'Harian';

  @override
  String get leaderboardWeekly => 'Mingguan';

  @override
  String get leaderboardMonthly => 'Bulanan';

  @override
  String get leaderboardAllTime => 'Sepanjang Waktu';

  @override
  String get missionsTitle => 'Misi & Hadiah';

  @override
  String get missionsDailyTab => 'Misi Harian';

  @override
  String get missionsAchievementsTab => 'Pencapaian';

  @override
  String get missionsClaimAction => 'Klaim';

  @override
  String get missionsClaimedStatus => 'Diklaim';

  @override
  String get badgesTitle => 'Lencana';

  @override
  String get badgeCollectionTitle => 'Koleksi Lencana';

  @override
  String get dailyRewardTitle => 'Absen Harian';

  @override
  String get dailyRewardClaimButton => 'Klaim Hadiah Hari Ini';

  @override
  String get dailyRewardClaimedToday => 'Sudah Klaim Hari Ini';

  @override
  String get gamificationDashboardTitle => 'Hadiah & Peringkat';

  @override
  String get rankingInfoTitle => 'Panduan Peringkat';

  @override
  String get readerGuideTitle => 'Panduan Pembaca';

  @override
  String get tierBenefitTitle => 'Keuntungan Tier';

  @override
  String get walletTitle => 'Dompet Koin';

  @override
  String get walletCoinBalance => 'Saldo Koin';

  @override
  String get walletTopUpTab => 'Isi Ulang';

  @override
  String get walletHistoryTab => 'Transaksi';

  @override
  String get walletSelectPackage => 'Pilih Paket Koin';

  @override
  String get walletPayWithQris => 'Bayar via QRIS';

  @override
  String get walletConfirmWhatsApp => 'Konfirmasi via WhatsApp Admin';

  @override
  String get walletPendingPaymentTitle => 'Menunggu Verifikasi';

  // Author Studio & Monetization
  @override
  String get authorDashboardTitle => 'Dasbor Kreator';

  @override
  String get authorTotalViews => 'Total Dibaca';

  @override
  String get authorTotalLikes => 'Total Suka';

  @override
  String get authorTotalSubscribers => 'Disimpan';

  @override
  String get authorTotalEarnings => 'Pendapatan Koin';

  @override
  String get seriesManagementTitle => 'Karya Saya';

  @override
  String get seriesFilterAll => 'Semua';

  @override
  String get seriesFilterPublished => 'Terbit';

  @override
  String get seriesFilterDraft => 'Draf';

  @override
  String get createSeriesTitle => 'Buat Series Baru';

  @override
  String get editSeriesTitle => 'Ubah Series';

  @override
  String get seriesTitleLabel => 'Judul Series';

  @override
  String get seriesSynopsisLabel => 'Sinopsis';

  @override
  String get seriesGenreLabel => 'Genre';

  @override
  String get seriesFormatLabel => 'Format Cerita';

  @override
  String get seriesPublishAction => 'Terbitkan Series';

  @override
  String get seriesSaveDraftAction => 'Simpan sebagai Draf';

  @override
  String get episodeManagementTitle => 'Kelola Episode';

  @override
  String get analyticsTitle => 'Analitik Performa';

  @override
  String get auBuilderTitle => 'AU Builder';

  @override
  String get authorGuideTitle => 'Panduan Kreator';

  @override
  String get authorNotificationsTitle => 'Notifikasi Kreator';

  @override
  String get authorProTitle => 'Author Pro';

  @override
  String get authorProActiveUntil => 'Aktif hingga';

  @override
  String get authorProUpgradeAction => 'Tingkatkan ke Author Pro';

  @override
  String get withdrawalTitle => 'Tarik Dana';

  @override
  String get withdrawalAvailableBalance => 'Saldo Dapat Ditarik';

  @override
  String get withdrawalAmountLabel => 'Jumlah Penarikan (Koin)';

  @override
  String get withdrawalBankNameLabel => 'Bank / E-Wallet';

  @override
  String get withdrawalAccountNumberLabel => 'Nomor Rekening';

  @override
  String get withdrawalAccountHolderLabel => 'Nama Pemilik Rekening';

  @override
  String get withdrawalSubmitAction => 'Ajukan Penarikan';

  @override
  String get withdrawalHistoryTitle => 'Riwayat Penarikan';
}
