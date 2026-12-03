import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/api_service.dart';
import '../services/auth_provider.dart';
import 'app_strings_en.dart';
import 'app_strings_id.dart';

abstract class AppStrings {
  const AppStrings();

  static AppStrings forCode(String? code) {
    final normalized = (code ?? 'en').trim().toLowerCase();
    if (normalized == 'id' || normalized.startsWith('id_') || normalized.startsWith('id-')) {
      return const AppStringsId();
    }
    return const AppStringsEn();
  }

  static AppStrings of(BuildContext context) {
    return context.strings;
  }

  static AppStrings get current => forCode(ApiService.languageCode);

  static String translateServerMessage(String msg, String langCode) {
    final trimmed = msg.trim();
    if (trimmed.isEmpty) return msg;
    final isId = langCode.trim().toLowerCase().startsWith('id');
    final lower = trimmed.toLowerCase();

    if (!isId) {
      final exactIdToEn = _idToEnExact[lower];
      if (exactIdToEn != null) return exactIdToEn;

      final minWithdrawMatch = RegExp(
        r'^minimal penarikan adalah (\d+) coin$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (minWithdrawMatch != null) {
        return 'Minimum withdrawal is ${minWithdrawMatch.group(1)} coins.';
      }

      final waitSecondsMatch = RegExp(
        r'^(?:tunggu|harap tunggu|coba lagi dalam)\s+(\d+)\s+detik',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (waitSecondsMatch != null) {
        return 'Please wait ${waitSecondsMatch.group(1)} seconds before trying again.';
      }

      final minCharMatch = RegExp(
        r'^([a-zA-Z0-9_ ]+)\s+minimal\s+(\d+)\s+karakter\.?$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (minCharMatch != null) {
        return '${minCharMatch.group(1)!.trim()} must be at least ${minCharMatch.group(2)} characters.';
      }

      final googleFailMatch = RegExp(
        r'^gagal masuk dengan google \((.+)\)\. silakan coba lagi\.$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (googleFailMatch != null) {
        return 'Google Sign-In failed (${googleFailMatch.group(1)}). Please try again.';
      }

      final maxPagesMatch = RegExp(
        r'^maksimal (\d+) halaman per episode\.?$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (maxPagesMatch != null) {
        return 'Maximum ${maxPagesMatch.group(1)} pages per episode.';
      }

      final renderedSlidesMatch = RegExp(
        r'^(\d+) slide 1080px berhasil dirender & disimpan!$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (renderedSlidesMatch != null) {
        return '${renderedSlidesMatch.group(1)} 1080px slides rendered & saved!';
      }

      final likeMilestoneMatch = RegExp(
        r'^serial "(.+)" kamu sudah menembus (\d+) suka\. terima kasih sudah berkarya!$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (likeMilestoneMatch != null) {
        return 'Your series "${likeMilestoneMatch.group(1)}" has reached ${likeMilestoneMatch.group(2)} likes. Thank you for creating!';
      }

      final seriesLikeMatch = RegExp(
        r'^(.+) menyukai serial "(.+)"\.$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (seriesLikeMatch != null) {
        return '${seriesLikeMatch.group(1)} liked your series "${seriesLikeMatch.group(2)}".';
      }

      final epLikeMatch = RegExp(
        r'^(.+) menyukai (.+) di "(.+)"\.$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (epLikeMatch != null) {
        return '${epLikeMatch.group(1)} liked ${epLikeMatch.group(2)} in "${epLikeMatch.group(3)}".';
      }

      final commentLikeMatch = RegExp(
        r'^(.+) menyukai komentarmu: "(.+)"$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (commentLikeMatch != null) {
        return '${commentLikeMatch.group(1)} liked your comment: "${commentLikeMatch.group(2)}"';
      }

      final commentReplyMatch = RegExp(
        r'^(.+) membalas komentarmu: "(.+)"$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (commentReplyMatch != null) {
        return '${commentReplyMatch.group(1)} replied to your comment: "${commentReplyMatch.group(2)}"';
      }

      final newCommentMatch = RegExp(
        r'^(.+) berkomentar di "(.+)": "(.+)"$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (newCommentMatch != null) {
        return '${newCommentMatch.group(1)} commented on "${newCommentMatch.group(2)}": "${newCommentMatch.group(3)}"';
      }

      final followerMatch = RegExp(
        r'^(.+) mulai mengikuti kamu!$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (followerMatch != null) {
        return '${followerMatch.group(1)} started following you!';
      }

      final streakMatch = RegExp(
        r'^streak hari ke-(\d+)! kamu mendapat \+(\d+) xp dan \+(\d+) koin\.$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (streakMatch != null) {
        return 'Day ${streakMatch.group(1)} streak! You earned +${streakMatch.group(2)} XP and +${streakMatch.group(3)} coins.';
      }

      final tipMatch = RegExp(
        r'^(.+) memberikan tip (\d+) koin(.*)$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (tipMatch != null) {
        return '${tipMatch.group(1)} sent a ${tipMatch.group(2)}-coin tip${tipMatch.group(3)}';
      }

      final badgeMatch = RegExp(
        r'^selamat! kamu mendapatkan badge "(.+)"(.*)$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (badgeMatch != null) {
        return 'Congratulations! You earned the "${badgeMatch.group(1)}" badge${badgeMatch.group(2)}';
      }

      final missionDoneTitleMatch = RegExp(
        r'^misi selesai:\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (missionDoneTitleMatch != null) {
        return 'Mission Complete: ${translateServerMessage(missionDoneTitleMatch.group(1)!, 'en')}';
      }

      final missionClaimMatch = RegExp(
        r'^kamu mengklaim hadiah misi dan mendapat \+(\d+) xp & \+(\d+) koin!$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (missionClaimMatch != null) {
        return 'You claimed your mission reward and earned +${missionClaimMatch.group(1)} XP & +${missionClaimMatch.group(2)} coins!';
      }

      final newEpTitleMatch = RegExp(
        r'^episode baru:\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (newEpTitleMatch != null) {
        return 'New Episode: ${newEpTitleMatch.group(1)}';
      }

      final newEpBodyMatch = RegExp(
        r'^episode (\d+) "(.+)" baru saja rilis! baca sekarang\.$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (newEpBodyMatch != null) {
        return 'Episode ${newEpBodyMatch.group(1)} "${newEpBodyMatch.group(2)}" is out now! Read it now.';
      }

      final newSeriesMatch = RegExp(
        r'^(.+) baru saja merilis serial baru "(.+)"\. yuk mulai baca dari episode pertama!$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (newSeriesMatch != null) {
        return '${newSeriesMatch.group(1)} just released a new series "${newSeriesMatch.group(2)}". Start reading from the first episode!';
      }

      final unlockMatch = RegExp(
        r'^(.+) membuka "(.+)" seharga (\d+) koin \(kamu menerima (\d+) koin\)\.$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (unlockMatch != null) {
        return '${unlockMatch.group(1)} unlocked "${unlockMatch.group(2)}" for ${unlockMatch.group(3)} coins (you received ${unlockMatch.group(4)} coins).';
      }

      final levelUpTitleMatch = RegExp(
        r'^naik ke level (\d+)!$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (levelUpTitleMatch != null) {
        return 'Reached Level ${levelUpTitleMatch.group(1)}!';
      }

      final levelUpBodyMatch = RegExp(
        r'^selamat! kamu sekarang level (\d+)\. terus baca dan dukung kreator favoritmu!$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (levelUpBodyMatch != null) {
        return 'Congratulations! You are now Level ${levelUpBodyMatch.group(1)}. Keep reading and supporting your favorite creators!';
      }

      final qrisApprovedMatch = RegExp(
        r'^pembayaran qris \(ref: (.+)\) telah diverifikasi\. \+(\d+) koin telah ditambahkan ke dompetmu\.$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (qrisApprovedMatch != null) {
        return 'QRIS payment (Ref: ${qrisApprovedMatch.group(1)}) has been verified. +${qrisApprovedMatch.group(2)} coins have been added to your wallet.';
      }

      final qrisRejectedMatch = RegExp(
        r'^pembayaran qris \(ref: (.+)\) tidak dapat diverifikasi\. alasan: (.+)$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (qrisRejectedMatch != null) {
        return 'QRIS payment (Ref: ${qrisRejectedMatch.group(1)}) could not be verified. Reason: ${qrisRejectedMatch.group(2)}';
      }

      final proActiveMatch = RegExp(
        r'^status author pro kamu telah aktif(.*)$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (proActiveMatch != null) {
        return 'Your Author Pro status is now active! Enjoy all premium creator features.';
      }

      return trimmed;
    } else {
      final exactEnToId = _enToIdExact[lower];
      if (exactEnToId != null) return exactEnToId;

      final freeSceneLimit = RegExp(
        r'^free (?:author )?accounts are limited to (\d+) scenes per episode\.\s*upgrade to author pro (?:to unlock|for) unlimited scenes\.?$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (freeSceneLimit != null) {
        return 'Akun gratis dibatasi maksimal ${freeSceneLimit.group(1)} adegan per episode. Upgrade ke Author Pro untuk membuka adegan tanpa batas.';
      }

      final freeEpisodeLimit = RegExp(
        r'^free (?:author )?accounts are limited to (\d+) episodes per series\.\s*upgrade to author pro (?:to unlock|for) unlimited episodes\.?$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (freeEpisodeLimit != null) {
        return 'Akun gratis dibatasi maksimal ${freeEpisodeLimit.group(1)} episode per seri. Upgrade ke Author Pro untuk membuka episode tanpa batas.';
      }

      final freeCheckpointLimit = RegExp(
        r'^free (?:author )?accounts are limited to (\d+) checkpoints per episode\.\s*upgrade to author pro (?:to unlock|for) unlimited checkpoints\.?$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (freeCheckpointLimit != null) {
        return 'Akun gratis dibatasi maksimal ${freeCheckpointLimit.group(1)} checkpoint per episode. Upgrade ke Author Pro untuk membuka checkpoint tanpa batas.';
      }

      if (RegExp(
        r'^custom phone call audio requires an active author pro subscription\.?$',
        caseSensitive: false,
      ).hasMatch(trimmed)) {
        return 'Audio panggilan kustom membutuhkan langganan Author Pro yang aktif.';
      }

      if (RegExp(
        r'^30(?:-day)? and 90(?:-day)? analytics(?: ranges)? are (?:exclusive to|available for) author pro (?:accounts|subscribers)\.?$',
        caseSensitive: false,
      ).hasMatch(trimmed)) {
        return 'Rentang analitik 30 dan 90 hari khusus untuk akun Author Pro.';
      }

      if (RegExp(
        r'^analytics csv export is (?:exclusive to|available for) author pro (?:accounts|subscribers)\.?$',
        caseSensitive: false,
      ).hasMatch(trimmed)) {
        return 'Ekspor laporan CSV analitik khusus untuk akun Author Pro.';
      }

      final minWithdrawMatch = RegExp(
        r'^minimum withdrawal is (\d+) coins?\.?$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (minWithdrawMatch != null) {
        return 'Minimal penarikan adalah ${minWithdrawMatch.group(1)} coin';
      }

      final waitSecondsMatch = RegExp(
        r'^please wait (\d+) seconds? before trying again\.?$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (waitSecondsMatch != null) {
        return 'Harap tunggu ${waitSecondsMatch.group(1)} detik sebelum mencoba lagi.';
      }

      final minCharMatch = RegExp(
        r'^([a-zA-Z0-9_ ]+)\s+must be at least\s+(\d+)\s+characters\.?$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (minCharMatch != null) {
        return '${minCharMatch.group(1)!.trim()} minimal ${minCharMatch.group(2)} karakter.';
      }
      return trimmed;
    }
  }

  static const Map<String, String> _idToEnExact = {
    'terjadi kesalahan. coba lagi ya.': 'Something went wrong. Please try again.',
    'terjadi kesalahan pada server': 'Something went wrong on the server.',
    'sesi telah berakhir. silakan login kembali.': 'Your session has expired. Please sign in again.',
    'sesi anda telah berakhir. silakan masuk kembali.': 'Your session has expired. Please sign in again.',
    'koneksi ke server terlalu lama. periksa jaringan anda lalu coba lagi.':
        'Connection timed out. Check your internet connection and try again.',
    'tidak dapat terhubung ke server. periksa koneksi internet anda.':
        'Unable to connect to the server. Check your internet connection.',
    'email atau password salah': 'Incorrect email or password.',
    'email atau kata sandi salah': 'Incorrect email or password.',
    'email sudah terdaftar': 'Email is already registered.',
    'username sudah digunakan': 'Username is already taken.',
    'akun tidak ditemukan': 'Account not found.',
    'user tidak ditemukan': 'User not found.',
    'pengguna tidak ditemukan': 'User not found.',
    'token tidak valid atau sudah kadaluarsa': 'Invalid or expired token.',
    'kode otp tidak valid atau sudah kadaluarsa': 'Invalid or expired verification code.',
    'password lama tidak sesuai': 'Current password is incorrect.',
    'passwordlama tidak sesuai': 'Current password is incorrect.',
    'kata sandi saat ini salah': 'Current password is incorrect.',
    'password berhasil diubah': 'Password updated successfully.',
    'profil berhasil diperbarui': 'Profile updated successfully.',
    'saldo koin tidak mencukupi': 'Insufficient coin balance.',
    'koin tidak mencukupi': 'Insufficient coins.',
    'episode berhasil dibuka': 'Episode unlocked successfully.',
    'episode sudah dibuka': 'Episode is already unlocked.',
    'laporan berhasil dikirim': 'Report submitted successfully.',
    'Anda sudah melaporkan konten ini': 'You have already reported this content.',
    'anda sudah melaporkan konten ini': 'You have already reported this content.',
    'komentar berhasil dihapus': 'Comment deleted successfully.',
    'komentar tidak ditemukan': 'Comment not found.',
    'series tidak ditemukan': 'Series not found.',
    'episode tidak ditemukan': 'Episode not found.',
    'akses ditolak': 'Access denied.',
    'anda tidak memiliki akses': 'You do not have permission to perform this action.',
    'permintaan tidak valid': 'Invalid request.',
    'data tidak valid': 'Invalid data provided.',
    'terlalu banyak permintaan. coba lagi nanti.': 'Too many requests. Please try again later.',
    'penarikan dana berhasil diajukan': 'Withdrawal request submitted successfully.',
    'pembayaran sedang diverifikasi': 'Payment is being verified.',
    'akun berhasil dihapus': 'Account deleted successfully.',
    'konfirmasi penghapusan akun tidak valid': 'Invalid account deletion confirmation.',
    'proses google sebelumnya belum selesai. tutup pilihan akun jika masih terbuka, atau gunakan email dan kata sandi.':
        'A previous Google sign-in attempt is still running. Close any open account chooser or sign in with email and password.',
    'login google tidak didukung pada perangkat ini.':
        'Google Sign-In is not supported on this device.',
    'login google belum didukung pada perangkat ini.':
        'Google Sign-In is not supported on this device.',
    'token google tidak diterima. silakan coba lagi.':
        'Google did not return an ID token. Please try again.',
    'proses login google terputus. silakan pilih akun lagi atau gunakan email dan kata sandi.':
        'Google Sign-In was interrupted. Please pick an account again or sign in with email and password.',
    'konfigurasi google sign-in android belum lengkap (periksa oauth client / sha-1).':
        'Android Google Sign-In configuration is incomplete (check OAuth Client / SHA-1).',
    'akun google tidak tersedia atau sertifikat sha-1 / oauth android belum cocok. pastikan akun google aktif di perangkat, atau gunakan email dan kata sandi.':
        'No Google credential available or the Android OAuth SHA-1 does not match. Check that a Google account is signed in on this device, or use email and password.',
    'login google belum selesai. periksa koneksi, tutup pilihan akun jika masih terbuka, lalu coba lagi.':
        'Google Sign-In timed out. Check your connection, close any open chooser, and try again.',
    'terjadi kendala saat membuka login google. silakan coba lagi.':
        'Unable to open Google Sign-In right now. Please try again.',
    'akun google ini belum terdaftar. buat akun melalui halaman daftar.':
        'This Google account is not registered yet. Please create an account on the sign-up page.',
    'email google ini sudah dipakai akun dengan kata sandi. silakan masuk dengan kata sandi lebih dulu, lalu tautkan google dari menu profil.':
        'This Google email is already used by a password account. Please sign in with your password first, then link Google from your Profile menu.',
    'gagal memuat misi. coba lagi ya.': 'Failed to load missions. Please try again.',
    'gagal memuat halaman. coba lagi ya.': 'Failed to load pages. Please try again.',
    'halaman gagal diunggah.': 'Failed to upload page.',
    'server belum mengembalikan path file. coba lagi ya.':
        'Server did not return a file path. Please try again.',
    'halaman tersimpan tapi datanya tidak terbaca. muat ulang editor ya.':
        'Page was saved, but its data could not be read. Please reload the editor.',
    'gagal menyimpan perubahan. coba lagi ya.':
        'Failed to save changes. Please try again.',
    'gagal mengirim komentar slide.': 'Failed to post slide comment.',
    'episode au classic berhasil dipublish!': 'Classic AU episode published!',
    'semua slide sudah tersimpan & sinkron!': 'All slides are saved & synced!',
    'draf tersimpan. render slide baru setelah meninjau hasil ai.':
        'Draft saved. Render new slides after reviewing the AI output.',
    'belum berhasil menyimpan semua slide. tulisanmu tetap tersimpan. coba lagi.':
        'Could not save all slides yet. Your work is still saved locally. Please try again.',
    'slide sudah dikirim tetapi verifikasi belum berhasil. coba sinkronkan lagi.':
        'Slides were uploaded, but verification has not completed yet. Please sync again.',
    'urutan slide belum sesuai di server. coba sinkronkan lagi.':
        'Slide order does not match on the server yet. Please sync again.',
    'sebagian slide belum selesai dirender. coba lagi.':
        'Some slides have not finished rendering yet. Please try again.',
    'draf playground dibuka. tekan simpan & render untuk menyimpannya ke akun.':
        'Playground draft opened. Tap Save & Render to save it to your account.',
    'author pro 1 bulan': 'Author Pro 1 Month',
    'author pro 3 bulan': 'Author Pro 3 Months',
    'author pro 1 tahun': 'Author Pro 1 Year',
    'author pro lifetime (selamanya)': 'Author Pro Lifetime',
    'hemat 15%': 'SAVE 15%',
    'hemat 36%': 'SAVE 36%',
    'lifetime • sekali bayar selamanya': 'LIFETIME • ONE-TIME PAYMENT',
    'scan kode qris di atas menggunakan aplikasi bank atau e-wallet (gopay, ovo, dana, shopeepay, m-banking). nominal otomatis terisi sesuai paket yang kamu pilih.':
        'Scan the QRIS code above using your banking or e-wallet app (GoPay, OVO, DANA, ShopeePay, Mobile Banking). The transfer amount is pre-filled automatically for your selected plan.',
    'notifikasi baru': 'New Notification',
    'pencapaian suka serial!': 'Series Like Milestone!',
    'suka baru di serialmu': 'New Like on Your Series',
    'suka baru di episodemu': 'New Like on Your Episode',
    'komentarmu disukai': 'Your Comment Was Liked',
    'balasan komentar baru': 'New Comment Reply',
    'komentar baru di episodemu': 'New Comment on Your Episode',
    'pengikut baru!': 'New Follower!',
    'hadiah login harian': 'Daily Login Reward',
    'tip koin diterima!': 'Coin Tip Received!',
    'badge baru diperoleh!': 'New Badge Earned!',
    'serial baru dari kreator yang kamu ikuti':
        'New Series from a Creator You Follow',
    'episode kamu di-unlock!': 'Your Episode Was Unlocked!',
    'top-up koin berhasil!': 'Coin Top-Up Approved!',
    'top-up koin ditolak': 'Coin Top-Up Rejected',
    'author pro aktif!': 'Author Pro Activated!',
    'status author pro berakhir': 'Author Pro Status Ended',
    'penyesuaian saldo koin': 'Coin Balance Adjustment',
    'penarikan dana disetujui': 'Withdrawal Approved',
    'penarikan dana ditolak': 'Withdrawal Rejected',
    'pemberitahuan moderasi serial': 'Series Moderation Notice',
    'serial dipulihkan': 'Series Restored',
    'pemberitahuan moderasi komentar': 'Comment Moderation Notice',
    'update laporan konten': 'Content Report Update',
    'login harian': 'Daily Login',
    'masuk ke aplikasi setiap hari': 'Sign in to the app every day',
    'pembaca rajin': 'Diligent Reader',
    'baca 3 episode hari ini': 'Read 3 episodes today',
    'komentator aktif': 'Active Commenter',
    'tulis 2 komentar hari ini': 'Write 2 comments today',
    'suka mendukung': 'Supportive Liker',
    'berikan 5 like hari ini': 'Give 5 likes today',
    'pembaca mingguan': 'Weekly Reader',
    'baca 15 episode minggu ini': 'Read 15 episodes this week',
    'diskusi mingguan': 'Weekly Discussion',
    'tulis 10 komentar minggu ini': 'Write 10 comments this week',
    'jaringan sosial': 'Social Network',
    'follow 3 author baru minggu ini': 'Follow 3 new authors this week',
    'kolektor': 'Collector',
    'bookmark 5 series': 'Bookmark 5 series',
    'penggemar pertama': 'First Fan',
    'mendapatkan 100 pembaca pertama': 'Reach your first 100 readers',
    'penulis populer': 'Popular Author',
    'mendapatkan 1.000 pembaca': 'Reach 1,000 readers',
    'bintang platform': 'Platform Star',
    'mendapatkan 10.000 pembaca': 'Reach 10,000 readers',
    'pembaca pertama': 'First Reader',
    'membaca episode pertama': 'Read your first episode',
    'pembaca setia': 'Loyal Reader',
    'membaca 50 episode': 'Read 50 episodes',
    'kutu buku': 'Bookworm',
    'membaca 200 episode': 'Read 200 episodes',
    'pendukung': 'Supporter',
    'memberikan tip pertama kali': 'Send your first tip',
    'sultan dukungan': 'Top Patron',
    'memberikan total 1.000 coin tip': 'Send a total of 1,000 coins in tips',
    'sosialita': 'Socialite',
    'menulis 50 komentar': 'Write 50 comments',
  };

  static const Map<String, String> _enToIdExact = {
    'something went wrong. please try again.': 'Terjadi kesalahan. Coba lagi ya.',
    'something went wrong on the server.': 'Terjadi kesalahan pada server.',
    'your session has expired. please sign in again.': 'Sesi telah berakhir. Silakan login kembali.',
    'connection timed out. check your internet connection and try again.':
        'Koneksi ke server terlalu lama. Periksa jaringan Anda lalu coba lagi.',
    'unable to connect to the server. check your internet connection.':
        'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.',
    'incorrect email or password.': 'Email atau password salah.',
    'invalid email or password': 'Email atau password salah.',
    'invalid credentials': 'Email atau password salah.',
    'email is already registered.': 'Email sudah terdaftar.',
    'email already exists': 'Email sudah terdaftar.',
    'username is already taken.': 'Username sudah digunakan.',
    'username already exists': 'Username sudah digunakan.',
    'account not found.': 'Akun tidak ditemukan.',
    'user not found': 'Pengguna tidak ditemukan.',
    'user not found.': 'Pengguna tidak ditemukan.',
    'invalid or expired token.': 'Token tidak valid atau sudah kadaluarsa.',
    'invalid or expired verification code.': 'Kode verifikasi tidak valid atau sudah kadaluarsa.',
    'current password is incorrect.': 'Password lama tidak sesuai.',
    'password updated successfully.': 'Password berhasil diubah.',
    'profile updated successfully.': 'Profil berhasil diperbarui.',
    'insufficient coin balance.': 'Saldo koin tidak mencukupi.',
    'insufficient coins.': 'Koin tidak mencukupi.',
    'episode unlocked successfully.': 'Episode berhasil dibuka.',
    'episode is already unlocked.': 'Episode sudah dibuka.',
    'report submitted successfully.': 'Laporan berhasil dikirim.',
    'you have already reported this content.': 'Anda sudah melaporkan konten ini.',
    'comment deleted successfully.': 'Komentar berhasil dihapus.',
    'comment not found.': 'Komentar tidak ditemukan.',
    'series not found.': 'Series tidak ditemukan.',
    'episode not found.': 'Episode tidak ditemukan.',
    'access denied.': 'Akses ditolak.',
    'unauthorized': 'Sesi telah berakhir. Silakan login kembali.',
    'forbidden': 'Anda tidak memiliki akses.',
    'you do not have permission to perform this action.': 'Anda tidak memiliki akses.',
    'invalid request.': 'Permintaan tidak valid.',
    'invalid data provided.': 'Data tidak valid.',
    'too many requests. please try again later.': 'Terlalu banyak permintaan. Coba lagi nanti.',
    'withdrawal request submitted successfully.': 'Penarikan dana berhasil diajukan.',
    'payment is being verified.': 'Pembayaran sedang diverifikasi.',
    'account deleted successfully.': 'Akun berhasil dihapus.',
    'invalid account deletion confirmation.': 'Konfirmasi penghapusan akun tidak valid.',
  };

  // Locale metadata & helpers
  String get code;
  String get languageName;
  String get englishLanguageName;
  String get indonesianLanguageName;
  String tr(String en, String id);
  String formatDate(DateTime date);
  String formatShortDate(DateTime date);
  String formatNumber(num value);
  String formatTimeAgo(DateTime date);

  // Core / Network / Generic Errors
  String get genericErrorMessage;
  String get networkTimeoutMessage;
  String get networkOfflineMessage;
  String get sessionExpiredMessage;
  String get serverUnavailableMessage;
  String get loadFailedTitle;
  String get loadFailedSubtitle;

  // Common Actions
  String get retry;
  String get cancel;
  String get close;
  String get save;
  String get saveChanges;
  String get saving;
  String get delete;
  String get edit;
  String get confirm;
  String get back;
  String get next;
  String get done;
  String get search;
  String get loading;
  String get refresh;
  String get seeAll;
  String get viewDetails;
  String get submit;
  String get copy;
  String get copiedToClipboard;
  String get share;
  String get optionalLabel;
  String get requiredField;

  // MasterScreen Navigation & Author FAB Sheet
  String get navHome;
  String get navExplore;
  String get navLeaderboard;
  String get navLibrary;
  String get navProfile;
  String get navDashboard;
  String get navMySeries;
  String get navAnalytics;
  String get createNewContent;
  String get createNewSeries;
  String get createNewSeriesSubtitle;
  String get writeNewEpisode;
  String get writeNewEpisodeSubtitle;
  String get openAuBuilder;
  String get openAuBuilderSubtitle;
  String get selectSeriesForEpisodeTitle;
  String get noSeriesFoundCreateFirst;

  // Language Selector
  String get systemLanguage;
  String get chooseLanguageTitle;
  String get chooseLanguageSubtitle;
  String get languageUpdatedMessage;

  // Format Filters & Home Screen
  String get allFormats;
  String get auModernFormat;
  String get auClassicFormat;
  String get homeSearchTooltip;
  String get homeNotificationsTooltip;
  String get homeContinueReading;
  String get homeDailyPicks;
  String get homeTrendingNow;
  String get homeNewReleases;
  String get homeRecommendedForYou;
  String get homePopularAuthors;
  String get homeEmptyTitle;
  String get homeEmptySubtitle;
  String get homeLoadErrorMessage;
  String episodeCountLabel(int count);
  String chapterProgressLabel(int number);

  // Settings Screen & Account Deletion
  String get settingsTitle;
  String get settingsAccountSection;
  String get settingsPreferencesSection;
  String get settingsSecuritySection;
  String get settingsSupportSection;
  String get settingsAboutSection;
  String get settingsDangerZoneSection;
  String get settingsEditProfile;
  String get settingsChangePassword;
  String get settingsCurrentPassword;
  String get settingsNewPassword;
  String get settingsConfirmNewPassword;
  String get settingsPasswordChangedSuccess;
  String get settingsPasswordMismatch;
  String get settingsGoogleAccount;
  String get settingsGoogleLinked;
  String get settingsGoogleNotLinked;
  String get settingsLinkGoogle;
  String get settingsNotifications;
  String get settingsPushNotifications;
  String get settingsEmailNotifications;
  String get settingsReadingPreferences;
  String get settingsAppearance;
  String get settingsThemeColor;
  String get settingsDesignTheme;
  String get settingsHelpCenter;
  String get settingsMyReports;
  String get settingsTermsOfService;
  String get settingsPrivacyPolicy;
  String get settingsAppVersion;
  String get settingsSignOut;
  String get settingsSignOutConfirmTitle;
  String get settingsSignOutConfirmBody;
  String get deleteAccountTitle;
  String get deleteAccountSubtitle;
  String get deleteAccountWarning;
  String get deleteAccountPasswordLabel;
  String get deleteAccountPasswordHint;
  String get deleteAccountTypePrompt;
  String get deleteAccountConfirmWord;
  String get deleteAccountReasonLabel;
  String get deleteAccountReasonHint;
  String get deleteAccountAction;
  String get deleteAccountSuccess;

  // Auth (Login, Register, Consent, Onboarding, Forgot Password, Role Choice)
  String get loginWelcomeTitle;
  String get loginWelcomeSubtitle;
  String get emailLabel;
  String get emailHint;
  String get passwordLabel;
  String get passwordHint;
  String get confirmPasswordLabel;
  String get usernameLabel;
  String get usernameHint;
  String get displayNameLabel;
  String get displayNameHint;
  String get forgotPasswordQuestion;
  String get signInButton;
  String get signUpButton;
  String get continueWithGoogle;
  String get orContinueWith;
  String get noAccountPrompt;
  String get haveAccountPrompt;
  String get registerTitle;
  String get registerSubtitle;
  String get consentTermsPrefix;
  String get consentTermsLink;
  String get consentAnd;
  String get consentPrivacyLink;
  String get consentAgeConfirmation;
  String get consentRequiredError;
  String get forgotPasswordTitle;
  String get forgotPasswordSubtitle;
  String get sendResetCodeButton;
  String get resetCodeLabel;
  String get resetPasswordButton;
  String get passwordResetSuccess;
  String get onboardingSkip;
  String get onboardingGetStarted;
  String get roleChoiceTitle;
  String get roleChoiceSubtitle;
  String get roleReaderTitle;
  String get roleReaderSubtitle;
  String get roleAuthorTitle;
  String get roleAuthorSubtitle;
  String get switchToAuthorMode;
  String get switchToReaderMode;

  // Reader & Profile Screens
  String get searchHint;
  String get searchEmptyTitle;
  String get searchEmptySubtitle;
  String get searchRecentTitle;
  String get searchClearHistory;
  String get libraryTitle;
  String get libraryTabBookmarks;
  String get libraryTabHistory;
  String get libraryTabLiked;
  String get libraryTabCollections;
  String get libraryEmptyBookmarks;
  String get libraryEmptyHistory;
  String get seriesSynopsisTitle;
  String get seriesEpisodesTitle;
  String get seriesCommentsTitle;
  String get seriesStartReading;
  String get seriesContinueReading;
  String get seriesBookmarkAction;
  String get seriesBookmarked;
  String get seriesShareAction;
  String get seriesReportAction;
  String get readingNextEpisode;
  String get readingPreviousEpisode;
  String get readingUnlockEpisodeTitle;
  String get readingUnlockWithCoins;
  String get readingWriteCommentHint;
  String get readingNoCommentsYet;
  String get activityTitle;
  String get followingTitle;
  String get followersTitle;
  String get followAction;
  String get followingStatus;
  String get unfollowAction;
  String get collectionsTitle;
  String get createCollectionTitle;
  String get myCommentsTitle;
  String get readerProfileTitle;
  String get authorProfileTitle;

  // Shared Screens (Notifications, Reports, Help Center)
  String get notificationsTitle;
  String get notificationsMarkAllRead;
  String get notificationsEmptyTitle;
  String get notificationsEmptySubtitle;
  String get reportsTitle;
  String get reportsEmptyTitle;
  String get reportsEmptySubtitle;
  String get reportDialogTitle;
  String get reportReasonSpam;
  String get reportReasonHarassment;
  String get reportReasonInappropriate;
  String get reportReasonCopyright;
  String get reportReasonOther;
  String get reportDetailsHint;
  String get reportSubmitButton;
  String get reportSuccessMessage;
  String get helpCenterTitle;
  String get helpCenterSearchHint;
  String get helpCenterContactSupport;

  // Gamification & Wallet
  String get leaderboardTitle;
  String get leaderboardTopReaders;
  String get leaderboardTopAuthors;
  String get leaderboardDaily;
  String get leaderboardWeekly;
  String get leaderboardMonthly;
  String get leaderboardAllTime;
  String get missionsTitle;
  String get missionsDailyTab;
  String get missionsAchievementsTab;
  String get missionsClaimAction;
  String get missionsClaimedStatus;
  String get badgesTitle;
  String get badgeCollectionTitle;
  String get dailyRewardTitle;
  String get dailyRewardClaimButton;
  String get dailyRewardClaimedToday;
  String get gamificationDashboardTitle;
  String get rankingInfoTitle;
  String get readerGuideTitle;
  String get tierBenefitTitle;
  String get walletTitle;
  String get walletCoinBalance;
  String get walletTopUpTab;
  String get walletHistoryTab;
  String get walletSelectPackage;
  String get walletPayWithQris;
  String get walletConfirmWhatsApp;
  String get walletPendingPaymentTitle;

  // Author Studio & Monetization
  String get authorDashboardTitle;
  String get authorTotalViews;
  String get authorTotalLikes;
  String get authorTotalSubscribers;
  String get authorTotalEarnings;
  String get seriesManagementTitle;
  String get seriesFilterAll;
  String get seriesFilterPublished;
  String get seriesFilterDraft;
  String get createSeriesTitle;
  String get editSeriesTitle;
  String get seriesTitleLabel;
  String get seriesSynopsisLabel;
  String get seriesGenreLabel;
  String get seriesFormatLabel;
  String get seriesPublishAction;
  String get seriesSaveDraftAction;
  String get episodeManagementTitle;
  String get analyticsTitle;
  String get auBuilderTitle;
  String get authorGuideTitle;
  String get authorNotificationsTitle;
  String get authorProTitle;
  String get authorProActiveUntil;
  String get authorProUpgradeAction;
  String get withdrawalTitle;
  String get withdrawalAvailableBalance;
  String get withdrawalAmountLabel;
  String get withdrawalBankNameLabel;
  String get withdrawalAccountNumberLabel;
  String get withdrawalAccountHolderLabel;
  String get withdrawalSubmitAction;
  String get withdrawalHistoryTitle;
}

extension AppStringsBuildContext on BuildContext {
  String get localeCode {
    try {
      final auth = Provider.of<AuthProvider>(this, listen: true);
      return auth.languageCode;
    } catch (_) {
      return Localizations.maybeLocaleOf(this)?.languageCode ??
          ApiService.languageCode;
    }
  }

  AppStrings get strings => AppStrings.forCode(localeCode);
}
