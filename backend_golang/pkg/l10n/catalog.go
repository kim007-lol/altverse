package l10n

import (
	"fmt"
	"regexp"
	"strings"
)

// ContextKey is the Gin context key used to store the negotiated request locale ("en" or "id").
const ContextKey = "request_locale"

// ParseAcceptLanguage extracts the primary language preference ("en" or "id")
// from an HTTP Accept-Language header value.
// Returns "" when the header is empty or does not match supported locales so
// callers without an Accept-Language header keep backward-compatible raw strings.
func ParseAcceptLanguage(header string) string {
	raw := strings.TrimSpace(header)
	if raw == "" {
		return ""
	}
	parts := strings.Split(raw, ",")
	for _, part := range parts {
		tag := strings.TrimSpace(part)
		if tag == "" {
			continue
		}
		if semi := strings.IndexByte(tag, ';'); semi >= 0 {
			tag = strings.TrimSpace(tag[:semi])
		}
		tag = strings.ToLower(tag)
		switch {
		case tag == "en" || strings.HasPrefix(tag, "en-") || strings.HasPrefix(tag, "en_"):
			return "en"
		case tag == "id" || strings.HasPrefix(tag, "id-") || strings.HasPrefix(tag, "id_"),
			tag == "in" || strings.HasPrefix(tag, "in-") || strings.HasPrefix(tag, "in_"):
			return "id"
		default:
			return ""
		}
	}
	return ""
}

// TranslateMessage translates a user-facing response or error message into the
// target locale ("en" or "id").
// When locale == "", the original message is returned unchanged for backward
// compatibility with internal unit tests that do not send Accept-Language.
func TranslateMessage(locale, msg string) string {
	if locale == "" || msg == "" {
		return msg
	}
	switch locale {
	case "en":
		if out, ok := idToEn[msg]; ok {
			return out
		}
		trimmed := strings.TrimSpace(msg)
		if out, ok := idToEn[trimmed]; ok {
			return out
		}
		if out, ok := translateDynamicToEn(trimmed); ok {
			return out
		}
		return msg
	case "id":
		if out, ok := enToId[msg]; ok {
			return out
		}
		trimmed := strings.TrimSpace(msg)
		if out, ok := enToId[trimmed]; ok {
			return out
		}
		if out, ok := translateDynamicToId(trimmed); ok {
			return out
		}
		return msg
	default:
		return msg
	}
}

// TranslateErrors translates string slices or maps inside the `errors` response field
// when a non-empty locale ("en" or "id") is active.
func TranslateErrors(locale string, errs interface{}) interface{} {
	if locale == "" || errs == nil {
		return errs
	}
	switch v := errs.(type) {
	case map[string][]string:
		out := make(map[string][]string, len(v))
		for k, list := range v {
			translated := make([]string, len(list))
			for i, item := range list {
				translated[i] = TranslateMessage(locale, item)
			}
			out[k] = translated
		}
		return out
	case map[string]string:
		out := make(map[string]string, len(v))
		for k, item := range v {
			out[k] = TranslateMessage(locale, item)
		}
		return out
	case map[string]interface{}:
		out := make(map[string]interface{}, len(v))
		for k, item := range v {
			switch tv := item.(type) {
			case string:
				if k == "field" || k == "code" {
					out[k] = tv
				} else {
					out[k] = TranslateMessage(locale, tv)
				}
			case []string:
				translated := make([]string, len(tv))
				for i, s := range tv {
					translated[i] = TranslateMessage(locale, s)
				}
				out[k] = translated
			default:
				out[k] = item
			}
		}
		return out
	default:
		return errs
	}
}

var (
	reWaitSeconds      = regexp.MustCompile(`^Terlalu banyak permintaan\. Tunggu (\d+) detik lalu coba lagi\.$`)
	reMinWithdrawal    = regexp.MustCompile(`^Minimal penarikan (\d+) coin\.$`)
	reTipDailyLimit    = regexp.MustCompile(`^Batas (\d+) tip per hari sudah tercapai\.$`)
	reFieldRequired    = regexp.MustCompile(`^([a-z0-9_]+) wajib diisi\.?$`)
	reFieldEmail       = regexp.MustCompile(`^([a-z0-9_]+) harus berupa email yang valid\.?$`)
	reFieldMin         = regexp.MustCompile(`^([a-z0-9_]+) minimal (.+) karakter/nilai$`)
	reFieldMax         = regexp.MustCompile(`^([a-z0-9_]+) maksimal (.+) karakter/nilai$`)
	reFieldOneOf       = regexp.MustCompile(`^([a-z0-9_]+) harus salah satu dari: (.+)$`)
	reFieldEq          = regexp.MustCompile(`^([a-z0-9_]+) tidak sama dengan ([a-z0-9_]+)$`)
	reFieldInvalidTag  = regexp.MustCompile(`^([a-z0-9_]+) tidak valid \((.+)\)$`)
	reCompleteFirst    = regexp.MustCompile(`^Lengkapi dulu: (.+)\.$`)
	reIngestTooLarge   = regexp.MustCompile(`^File terlalu besar untuk diunggah: gambar maks (.+), musik maks (.+) sebelum kompresi\.$`)
	reFileTooLarge     = regexp.MustCompile(`^Ukuran file melebihi batas: gambar maksimal (.+), musik maksimal (.+) setelah kompresi\.$`)
	reAudioTooLong     = regexp.MustCompile(`^Durasi musik terlalu panjang\. Maksimal (\d+) detik per file\.$`)
	reMaxPagesPerEp    = regexp.MustCompile(`^maksimal (\d+) halaman per episode$`)
	reUniquePageOrder  = regexp.MustCompile(`^urutan halaman harus unik antara 1 sampai (\d+)$`)
	rePromptMaxChars   = regexp.MustCompile(`^Instruksi maksimal (\d+) karakter\. Ringkas instruksi lalu coba lagi\.$`)
	rePanelNotRendered = regexp.MustCompile(`^Panel #(\d+) belum selesai dirender\.$`)
	reFreeCheckpoint   = regexp.MustCompile(`^Akun gratis dibatasi maksimal (\d+) checkpoint per episode AU Modern\. Aktifkan Author Pro untuk checkpoint tanpa batas; lihat paket Author Pro untuk upgrade\.$`)
	reFreeScenes       = regexp.MustCompile(`^Akun gratis dibatasi maksimal (\d+) adegan per episode AU Modern\. Aktifkan Author Pro untuk adegan tanpa batas; lihat paket Author Pro untuk upgrade\.$`)
	reFreeEpisodes     = regexp.MustCompile(`^Akun gratis dibatasi maksimal (\d+) episode untuk serial AU Modern\. Aktifkan Author Pro untuk episode tanpa batas; lihat paket Author Pro untuk upgrade\.$`)
	reAppNotSupported  = regexp.MustCompile(`^Aplikasi "([^"]+)" belum didukung di layar utama\.$`)
	reSceneTypeUnsup   = regexp.MustCompile(`^Jenis adegan "([^"]+)" belum didukung\.$`)
	reSceneIDDup       = regexp.MustCompile(`^Id adegan "([^"]+)" dipakai dua kali\.$`)
	reStartSceneNotFnd = regexp.MustCompile(`^Adegan pembuka "([^"]+)" tidak ditemukan\.$`)
	reSceneTargetMiss  = regexp.MustCompile(`^Adegan "([^"]+)" mengarah ke "([^"]+)" yang tidak ada\.$`)
	reChoiceNeedOne    = regexp.MustCompile(`^Adegan pilihan "([^"]+)" harus punya minimal satu pilihan\.$`)
	reChoiceEmpty      = regexp.MustCompile(`^Pilihan di adegan "([^"]+)" tidak boleh kosong\.$`)
	reChoiceTargetMiss = regexp.MustCompile(`^Pilihan "([^"]+)" di adegan "([^"]+)" mengarah ke adegan yang tidak ada\.$`)
	reSceneEmptyMsg    = regexp.MustCompile(`^(.+) masih kosong\. Tambahkan minimal satu pesan\.$`)
	reSceneEmptyCall   = regexp.MustCompile(`^(.+) belum berisi dialog panggilan\. Tulis transkrip atau tambahkan media panggilan\.$`)
	reSceneNeedPhoto   = regexp.MustCompile(`^(.+) membutuhkan foto\. Unggah atau pilih gambar sebelum menerbitkan\.$`)
	reStoryLinkReason  = regexp.MustCompile(`^Tautan cerita tidak dapat digunakan: (.+)\.$`)
	reMusicDomainErr   = regexp.MustCompile(`^Domain musik tidak dapat digunakan: (.+)\.$`)

	// Classic Studio & Modern Validation dynamic patterns
	reClassicSkinUnsup       = regexp.MustCompile(`^skin panel "([^"]+)" tidak dikenal$`)
	reClassicModeUnsup       = regexp.MustCompile(`^mode panel "([^"]+)" tidak dikenal$`)
	reClassicSourceUnsup     = regexp.MustCompile(`^source_kind panel "([^"]+)" tidak valid$`)
	reClassicDocBytes        = regexp.MustCompile(`^ukuran dokumen panel melebihi batas (\d+) byte$`)
	reClassicNormDocBytes    = regexp.MustCompile(`^ukuran dokumen panel setelah normalisasi melebihi batas (\d+) byte$`)
	reClassicMediaStr        = regexp.MustCompile(`^field media (\S+) harus berupa string$`)
	reClassicMaxPhotos       = regexp.MustCompile(`^maksimal (\d+) foto per panel$`)
	reClassicInvalidMediaEl  = regexp.MustCompile(`^elemen media (\S+) tidak valid$`)
	reClassicMaxBubbles      = regexp.MustCompile(`^maksimal (\d+) bubble pesan dalam satu panel$`)
	reClassicMaxReplies      = regexp.MustCompile(`^maksimal (\d+) balasan dalam satu panel$`)
	reClassicMaxNotifs       = regexp.MustCompile(`^maksimal (\d+) notifikasi dalam satu lockscreen$`)
	reClassicInlineImgUnsup  = regexp.MustCompile(`^format gambar inline "([^"]+)" tidak didukung$`)
	reClassicInlineStoreErr  = regexp.MustCompile(`^gagal menyimpan media inline: (.+)$`)
	reClassicMediaRefDenied  = regexp.MustCompile(`^referensi media "([^"]+)" tidak diizinkan: (.+)$`)
	reClassicSlideBytes      = regexp.MustCompile(`^ukuran slide wajib > 0 dan <= (\d+) byte$`)
	reClassicSlideRejected   = regexp.MustCompile(`^file slide ditolak: (.+)$`)
	reClassicSlideDim        = regexp.MustCompile(`^dimensi slide harus (\d+)x(\d+) px \(rasio ([^)]+)\), terdeteksi (\d+)x(\d+) px$`)
	reClassicAssetBytes      = regexp.MustCompile(`^ukuran aset gambar wajib > 0 dan <= (\d+) byte$`)
	reClassicAssetRejected   = regexp.MustCompile(`^aset gambar ditolak: (.+)$`)
	reModernCheckpointID     = regexp.MustCompile(`^Checkpoint urutan ke-(\d+) \(field id\) harus punya nomor lebih dari 0\.$`)
	reModernCheckpointDup    = regexp.MustCompile(`^Nomor checkpoint (\d+) dipakai dua kali\.$`)
	reAISceneFieldUnsup      = regexp.MustCompile(`^Field adegan AI "([^"]+)" belum didukung\.$`)

	// System Notifications & Ledger dynamic patterns
	reNotifSeriesLikesMilestone  = regexp.MustCompile(`^Serial "(.+)" kamu sudah menembus (\d+) suka\. Terima kasih sudah berkarya!$`)
	reNotifSeriesLiked           = regexp.MustCompile(`^Serial "(.+)" baru saja mendapat suka\.$`)
	reNotifActorSeriesLiked      = regexp.MustCompile(`^(.+) menyukai serial "(.+)"\.$`)
	reNotifEpisodeLiked          = regexp.MustCompile(`^Episode "(.+)" baru saja mendapat suka\.$`)
	reNotifActorEpisodeLiked     = regexp.MustCompile(`^(.+) menyukai episode "(.+)"\.$`)
	reNotifEpisodeCommented      = regexp.MustCompile(`^Episode "(.+)" kamu baru saja mendapat komentar\.$`)
	reNotifActorEpisodeCommented = regexp.MustCompile(`^(.+) berkomentar di episode "(.+)"\.$`)
	reNotifActorReplyInEpisode   = regexp.MustCompile(`^(.+) membalas komentarmu di episode "(.+)"\.$`)
	reNotifReplyInEpisode        = regexp.MustCompile(`^Komentarmu di episode "(.+)" baru saja dibalas\.$`)
	reNotifActorReply            = regexp.MustCompile(`^(.+) membalas komentarmu\.$`)
	reNotifCommentLiked          = regexp.MustCompile(`^Komentar #(\d+) kamu baru saja mendapat suka\.$`)
	reNotifActorCommentLiked     = regexp.MustCompile(`^(.+) menyukai komentar #(\d+) kamu\.$`)
	reNotifActorFollowerTitle    = regexp.MustCompile(`^(.+) mulai mengikuti kamu!$`)
	reNotifActorFollowerBody     = regexp.MustCompile(`^Reader (.+) kini mengikuti profil authormu\.$`)
	reNotifActorNewEpisodeTitle  = regexp.MustCompile(`^(.+) merilis episode baru!$`)
	reNotifActorNewEpisodeBody   = regexp.MustCompile(`^Episode baru "(.+)" di serial "(.+)" oleh (.+)\.$`)
	reNotifActorNewSeriesTitle   = regexp.MustCompile(`^(.+) merilis series baru!$`)
	reNotifActorNewSeriesBody    = regexp.MustCompile(`^Series baru "(.+)" oleh (.+) sudah tayang\. Ketuk untuk mulai membaca\.$`)
	reNotifAuthorTierUpTitle     = regexp.MustCompile(`^Tier Author naik ke (.+)!$`)
	reNotifAuthorTierUpBody      = regexp.MustCompile(`^Selamat! Profil authormu naik dari (.+) ke (.+) dan membuka benefit baru\.$`)
	reNotifDailyStreak           = regexp.MustCompile(`^Streak (\d+) harimu sedang jalan\. Klaim hadiah harian sebelum tengah malam WIB\.$`)
	reNotifTipReceived           = regexp.MustCompile(`^(.+) mengirimmu (\d+) koin$`)
	reNotifNewBadgeTitle         = regexp.MustCompile(`^Badge baru: (.+)$`)
	reNotifNewBadgeBody          = regexp.MustCompile(`^Kamu membuka badge "(.+)"! Badge ini sekarang ada di koleksimu\.$`)
	reNotifMissionDoneTitle      = regexp.MustCompile(`^Misi "(.+)" selesai!$`)
	reNotifMissionDoneBody       = regexp.MustCompile(`^Kamu mendapat (\d+) XP dari menyelesaikan misi "(.+)"\.$`)
	reNotifNewEpisodeBody        = regexp.MustCompile(`^Serial "(.+)" merilis episode baru: "(.+)"$`)
	reNotifNewSeriesBody         = regexp.MustCompile(`^Serial baru "(.+)" sudah tayang\.$`)
	reNotifEpisodeUnlockedBody   = regexp.MustCompile(`^(.+) membuka episode "(.+)" milikmu$`)
	reNotifLevelUpTitle          = regexp.MustCompile(`^Kamu naik ke Level (\d+)!$`)
	reNotifLevelUpBody           = regexp.MustCompile(`^Selamat, level kamu naik dari (\d+) ke (\d+) dengan total (\d+) XP\.$`)
	reNotifProVerifiedBody       = regexp.MustCompile(`^Pembayaran QRIS #(\S+) berhasil diverifikasi\. Langganan Author Pro \((.+)\) kamu kini aktif!$`)
	reNotifTopupVerifiedBody     = regexp.MustCompile(`^Pembayaran QRIS #(\S+) telah disetujui\. \+(\d+) Koin sudah masuk ke dompetmu!$`)
	reNotifQrisRejectedBody      = regexp.MustCompile(`^Pesanan #(\S+) ditolak karena bukti transfer belum sesuai\..*$`)
	reNotifSeriesTakedownBody    = regexp.MustCompile(`^Karya "(.+)" telah di-takedown sementara oleh tim moderator\. Hubungi Admin bila membutuhkan klarifikasi\.$`)
	reNotifSeriesRestoredBody    = regexp.MustCompile(`^Karya "(.+)" telah dipulihkan oleh Admin dan kini tampil kembali untuk pembaca\.$`)
	reNotifReportResolvedBody    = regexp.MustCompile(`^Terima kasih! Laporanmu mengenai (\S+) #(\d+) telah ditinjau dan ditindaklanjuti oleh tim moderator\.$`)
	reNotifModRemovedBody        = regexp.MustCompile(`^Konten (\S+) #(\d+) kamu telah diturunkan oleh moderator karena melanggar pedoman komunitas \((.+)\)\.$`)
	reNotifProGrantedBody        = regexp.MustCompile(`^Akses Author Pro \((.+)\) telah diaktifkan untuk akunmu oleh Admin Altverse\. Nikmati kuota AU Modern tanpa batas dan potongan 0%!$`)
	reNotifCoinsAddedBody        = regexp.MustCompile(`^Admin menambahkan \+(\d+) Koin ke akunmu \((.+)\)\. Saldo saat ini: (\d+) Koin\.$`)
	reNotifCoinsAdjustedBody     = regexp.MustCompile(`^Saldo koinmu disesuaikan (-?\d+) Koin \((.+)\)\. Saldo saat ini: (\d+) Koin\.$`)
	reNotifWithdrawDoneBody      = regexp.MustCompile(`^Penarikan dana sebesar Rp (\d+) \((\d+) Koin\) ke rekening (.+) a\.n\. (.+) telah selesai ditransfer\.(?: Catatan: (.+))?$`)
	reNotifWithdrawRejectBody    = regexp.MustCompile(`^Pengajuan penarikan (\d+) Koin \(Rp (\d+)\) ke (.+) ditolak\. Koin telah dikembalikan utuh ke saldo dompetmu\.(?: Alasan: (.+))?$`)
	reNotifSeasonReaderBody      = regexp.MustCompile(`^Kamu meraih peringkat #(\d+) di (.+) dan memenangkan (\d+) Koin turnamen serta Emblem dan Plat Nama eksklusif!$`)
	reNotifSeasonAuthorBody      = regexp.MustCompile(`^Kamu meraih peringkat #(\d+) Top Kreator di (.+) dan mendapatkan (\d+) hari Author Pro gratis serta Emblem Unggulan!$`)
	reNotifSeasonAuthorTop10Body = regexp.MustCompile(`^Kamu meraih peringkat #(\d+) Top 10 Kreator di (.+) dan mendapatkan Badge Top 10 Author!$`)
	reNotifSeasonSupporterBody   = regexp.MustCompile(`^Terima kasih telah mendukung author di (.+)! Kamu dianugerahi emblem resmi (.+)\.$`)
	reSeasonEraBaru              = regexp.MustCompile(`^Season (\d+): Era Baru$`)
	reSeasonNewEra               = regexp.MustCompile(`^Season (\d+): New Era$`)
	reTxDailyReward              = regexp.MustCompile(`^Hadiah harian hari ke-(\d+)$`)
	reTxTipFromUser              = regexp.MustCompile(`^Tip dari user #(\d+)(?:: (.+))?$`)
	reTxAdminCoinAdjust          = regexp.MustCompile(`^Penyesuaian koin admin #(\d+): (.+)$`)
	reTxAuthorProApproved        = regexp.MustCompile(`^Langganan Author Pro \((\d+) hari\) disetujui admin \(#(\S+)\)$`)
	reTxQrisTopupApproved        = regexp.MustCompile(`^Top-up QRIS disetujui admin \(#(\S+)\)$`)
	reTxSeasonReward             = regexp.MustCompile(`^Hadiah Turnamen Musim \((.+)\) - Peringkat #(\d+) Reader$`)
)

func translateDynamicToEn(msg string) (string, bool) {
	if m := reWaitSeconds.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Too many requests. Please wait %s seconds and try again.", m[1]), true
	}
	if m := reMinWithdrawal.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Minimum withdrawal is %s coins.", m[1]), true
	}
	if m := reTipDailyLimit.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Daily limit of %s tips reached.", m[1]), true
	}
	if m := reFreeCheckpoint.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Free accounts are limited to %s checkpoints per AU Modern episode. Activate Author Pro for unlimited checkpoints.", m[1]), true
	}
	if m := reFreeScenes.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Free accounts are limited to %s scenes per AU Modern episode. Activate Author Pro for unlimited scenes.", m[1]), true
	}
	if m := reFreeEpisodes.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Free accounts are limited to %s episodes per AU Modern series. Activate Author Pro for unlimited episodes.", m[1]), true
	}
	if m := reFieldRequired.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s is required", m[1]), true
	}
	if m := reFieldEmail.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s must be a valid email address", m[1]), true
	}
	if m := reFieldMin.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s must be at least %s characters/value", m[1], m[2]), true
	}
	if m := reFieldMax.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s must be at most %s characters/value", m[1], m[2]), true
	}
	if m := reFieldOneOf.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s must be one of: %s", m[1], m[2]), true
	}
	if m := reFieldEq.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s does not match %s", m[1], m[2]), true
	}
	if m := reFieldInvalidTag.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s is invalid (%s)", m[1], m[2]), true
	}
	if m := reCompleteFirst.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Please complete: %s.", m[1]), true
	}
	if m := reIngestTooLarge.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("File is too large to upload: max %s for images, max %s for music before compression.", m[1], m[2]), true
	}
	if m := reFileTooLarge.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("File size exceeds limit: max %s for images, max %s for music after compression.", m[1], m[2]), true
	}
	if m := reAudioTooLong.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Music duration is too long. Maximum %s seconds per file.", m[1]), true
	}
	if m := reMaxPagesPerEp.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("maximum %s pages per episode", m[1]), true
	}
	if m := reUniquePageOrder.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("page order must be unique between 1 and %s", m[1]), true
	}
	if m := rePromptMaxChars.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Instruction cannot exceed %s characters. Please shorten it and try again.", m[1]), true
	}
	if m := rePanelNotRendered.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Panel #%s has not finished rendering.", m[1]), true
	}
	if m := reAppNotSupported.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("App %q is not supported on the home screen yet.", m[1]), true
	}
	if m := reSceneTypeUnsup.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Scene type %q is not supported yet.", m[1]), true
	}
	if m := reSceneIDDup.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Scene ID %q is used twice.", m[1]), true
	}
	if m := reStartSceneNotFnd.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Opening scene %q was not found.", m[1]), true
	}
	if m := reSceneTargetMiss.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Scene %q points to non-existent scene %q.", m[1], m[2]), true
	}
	if m := reChoiceNeedOne.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Choice scene %q must have at least one option.", m[1]), true
	}
	if m := reChoiceEmpty.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Option in scene %q cannot be empty.", m[1]), true
	}
	if m := reChoiceTargetMiss.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Option %q in scene %q points to a non-existent scene.", m[1], m[2]), true
	}
	if m := reSceneEmptyMsg.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s is still empty. Add at least one message.", m[1]), true
	}
	if m := reSceneEmptyCall.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s has no call dialogue yet. Write a transcript or add call media.", m[1]), true
	}
	if m := reSceneNeedPhoto.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s requires a photo. Upload or select an image before publishing.", m[1]), true
	}
	if m := reStoryLinkReason.FindStringSubmatch(msg); m != nil {
		reason := m[1]
		if tr, ok := idToEn[reason]; ok {
			reason = tr
		}
		return fmt.Sprintf("Story link cannot be used: %s.", reason), true
	}
	if m := reMusicDomainErr.FindStringSubmatch(msg); m != nil {
		reason := m[1]
		if tr, ok := idToEn[reason]; ok {
			reason = tr
		}
		return fmt.Sprintf("Music domain cannot be used: %s.", reason), true
	}
	if m := reClassicSkinUnsup.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Unknown panel skin %q.", m[1]), true
	}
	if m := reClassicModeUnsup.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Unknown panel mode %q.", m[1]), true
	}
	if m := reClassicSourceUnsup.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Invalid panel source_kind %q.", m[1]), true
	}
	if m := reClassicDocBytes.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Panel document size exceeds the %s-byte limit.", m[1]), true
	}
	if m := reClassicNormDocBytes.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Normalized panel document size exceeds the %s-byte limit.", m[1]), true
	}
	if m := reClassicMediaStr.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Media field %s must be a string.", m[1]), true
	}
	if m := reClassicMaxPhotos.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Maximum %s photos per panel.", m[1]), true
	}
	if m := reClassicInvalidMediaEl.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Invalid media element in %s.", m[1]), true
	}
	if m := reClassicMaxBubbles.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Maximum %s message bubbles per panel.", m[1]), true
	}
	if m := reClassicMaxReplies.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Maximum %s replies per panel.", m[1]), true
	}
	if m := reClassicMaxNotifs.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Maximum %s notifications per lockscreen.", m[1]), true
	}
	if m := reClassicInlineImgUnsup.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Unsupported inline image format %q.", m[1]), true
	}
	if m := reClassicInlineStoreErr.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Failed to store inline media: %s", m[1]), true
	}
	if m := reClassicMediaRefDenied.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Media reference %q is not allowed: %s", m[1], m[2]), true
	}
	if m := reClassicSlideBytes.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Slide size must be > 0 and <= %s bytes.", m[1]), true
	}
	if m := reClassicSlideRejected.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Slide file rejected: %s", m[1]), true
	}
	if m := reClassicSlideDim.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Slide dimensions must be %sx%s px (ratio %s), detected %sx%s px.", m[1], m[2], m[3], m[4], m[5]), true
	}
	if m := reClassicAssetBytes.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Image asset size must be > 0 and <= %s bytes.", m[1]), true
	}
	if m := reClassicAssetRejected.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Image asset rejected: %s", m[1]), true
	}
	if m := reModernCheckpointID.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Checkpoint #%s (id field) must have a number greater than 0.", m[1]), true
	}
	if m := reModernCheckpointDup.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Checkpoint number %s is used twice.", m[1]), true
	}
	if m := reAISceneFieldUnsup.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("AI scene field %q is not supported yet.", m[1]), true
	}
	if m := reNotifSeriesLikesMilestone.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Your series %q has reached %s likes. Thank you for creating!", m[1], m[2]), true
	}
	if m := reNotifSeriesLiked.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Series %q just received a like.", m[1]), true
	}
	if m := reNotifActorSeriesLiked.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s liked your series %q.", m[1], m[2]), true
	}
	if m := reNotifEpisodeLiked.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Episode %q just received a like.", m[1]), true
	}
	if m := reNotifActorEpisodeLiked.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s liked your episode %q.", m[1], m[2]), true
	}
	if m := reNotifEpisodeCommented.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Your episode %q just received a comment.", m[1]), true
	}
	if m := reNotifActorEpisodeCommented.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s commented on episode %q.", m[1], m[2]), true
	}
	if m := reNotifActorReplyInEpisode.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s replied to your comment on episode %q.", m[1], m[2]), true
	}
	if m := reNotifReplyInEpisode.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Your comment on episode %q received a reply.", m[1]), true
	}
	if m := reNotifActorReply.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s replied to your comment.", m[1]), true
	}
	if m := reNotifCommentLiked.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Your comment #%s just received a like.", m[1]), true
	}
	if m := reNotifActorCommentLiked.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s liked your comment #%s.", m[1], m[2]), true
	}
	if m := reNotifActorFollowerTitle.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s started following you!", m[1]), true
	}
	if m := reNotifActorFollowerBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Reader %s is now following your creator profile.", m[1]), true
	}
	if m := reNotifActorNewEpisodeTitle.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s released a new episode!", m[1]), true
	}
	if m := reNotifActorNewEpisodeBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("New episode %q in series %q by %s.", m[1], m[2], m[3]), true
	}
	if m := reNotifActorNewSeriesTitle.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("%s released a new series!", m[1]), true
	}
	if m := reNotifActorNewSeriesBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("New series %q by %s is now live. Tap to start reading.", m[1], m[2]), true
	}
	if m := reNotifAuthorTierUpTitle.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Author Tier upgraded to %s!", m[1]), true
	}
	if m := reNotifAuthorTierUpBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Congratulations! Your creator profile upgraded from %s to %s and unlocked new benefits.", m[1], m[2]), true
	}
	if m := reSeasonEraBaru.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Season %s: New Era", m[1]), true
	}
	if m := reNotifDailyStreak.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Your %s-day streak is active. Claim your daily reward before midnight WIB.", m[1]), true
	}
	if m := reNotifTipReceived.FindStringSubmatch(msg); m != nil {
		actor := m[1]
		if actor == "Seseorang" {
			actor = "Someone"
		}
		return fmt.Sprintf("%s sent you %s coins", actor, m[2]), true
	}
	if m := reNotifNewBadgeTitle.FindStringSubmatch(msg); m != nil {
		badge := m[1]
		if tr, ok := idToEn[badge]; ok {
			badge = tr
		}
		return fmt.Sprintf("New badge: %s", badge), true
	}
	if m := reNotifNewBadgeBody.FindStringSubmatch(msg); m != nil {
		badge := m[1]
		if tr, ok := idToEn[badge]; ok {
			badge = tr
		}
		return fmt.Sprintf("You unlocked the %q badge! It is now in your collection.", badge), true
	}
	if m := reNotifMissionDoneTitle.FindStringSubmatch(msg); m != nil {
		title := m[1]
		if tr, ok := idToEn[title]; ok {
			title = tr
		}
		return fmt.Sprintf("Mission %q completed!", title), true
	}
	if m := reNotifMissionDoneBody.FindStringSubmatch(msg); m != nil {
		title := m[2]
		if tr, ok := idToEn[title]; ok {
			title = tr
		}
		return fmt.Sprintf("You earned %s XP for completing mission %q.", m[1], title), true
	}
	if m := reNotifNewEpisodeBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Series %q released a new episode: %q", m[1], m[2]), true
	}
	if m := reNotifNewSeriesBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("New series %q is now live.", m[1]), true
	}
	if m := reNotifEpisodeUnlockedBody.FindStringSubmatch(msg); m != nil {
		actor := m[1]
		if actor == "Seseorang" {
			actor = "Someone"
		}
		return fmt.Sprintf("%s unlocked your episode %q", actor, m[2]), true
	}
	if m := reNotifLevelUpTitle.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("You reached Level %s!", m[1]), true
	}
	if m := reNotifLevelUpBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Congratulations, you leveled up from %s to %s with %s total XP.", m[1], m[2], m[3]), true
	}
	if m := reNotifProVerifiedBody.FindStringSubmatch(msg); m != nil {
		dur := strings.ReplaceAll(m[2], " hari", " days")
		if dur == "Lifetime (Selamanya)" {
			dur = "Lifetime"
		}
		return fmt.Sprintf("QRIS payment #%s has been verified. Your Author Pro (%s) subscription is now active!", m[1], dur), true
	}
	if m := reNotifTopupVerifiedBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("QRIS payment #%s has been approved. +%s Coins have been added to your wallet!", m[1], m[2]), true
	}
	if m := reNotifQrisRejectedBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Order #%s was rejected because the transfer proof did not match. If you have already paid, contact Admin via the Help Center with your order ID and proof of transfer. Do not pay again.", m[1]), true
	}
	if m := reNotifSeriesTakedownBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Series %q has been temporarily taken down by moderators. Contact Admin if you need clarification.", m[1]), true
	}
	if m := reNotifSeriesRestoredBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Series %q has been restored by Admin and is now visible to readers again.", m[1]), true
	}
	if m := reNotifReportResolvedBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Thank you! Your report regarding %s #%s has been reviewed and acted upon by our moderation team.", m[1], m[2]), true
	}
	if m := reNotifModRemovedBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Your %s #%s content was removed by moderators for violating community guidelines (%s).", m[1], m[2], m[3]), true
	}
	if m := reNotifProGrantedBody.FindStringSubmatch(msg); m != nil {
		dur := strings.ReplaceAll(m[1], " hari", " days")
		return fmt.Sprintf("Author Pro (%s) access has been activated for your account by AltVerse Admin. Enjoy unlimited AU Modern quotas and 0%% platform fee!", dur), true
	}
	if m := reNotifCoinsAddedBody.FindStringSubmatch(msg); m != nil {
		reason := m[2]
		if tr, ok := idToEn[reason]; ok {
			reason = tr
		}
		return fmt.Sprintf("Admin added +%s Coins to your account (%s). Current balance: %s Coins.", m[1], reason, m[3]), true
	}
	if m := reNotifCoinsAdjustedBody.FindStringSubmatch(msg); m != nil {
		reason := m[2]
		if tr, ok := idToEn[reason]; ok {
			reason = tr
		}
		return fmt.Sprintf("Your coin balance was adjusted by %s Coins (%s). Current balance: %s Coins.", m[1], reason, m[3]), true
	}
	if m := reNotifWithdrawDoneBody.FindStringSubmatch(msg); m != nil {
		if m[5] != "" {
			return fmt.Sprintf("Withdrawal of Rp %s (%s Coins) to %s (%s) has been transferred. Note: %s", m[1], m[2], m[3], m[4], m[5]), true
		}
		return fmt.Sprintf("Withdrawal of Rp %s (%s Coins) to %s (%s) has been transferred.", m[1], m[2], m[3], m[4]), true
	}
	if m := reNotifWithdrawRejectBody.FindStringSubmatch(msg); m != nil {
		if m[4] != "" {
			return fmt.Sprintf("Withdrawal request of %s Coins (Rp %s) to %s was rejected. Your coins have been refunded in full to your wallet. Reason: %s", m[1], m[2], m[3], m[4]), true
		}
		return fmt.Sprintf("Withdrawal request of %s Coins (Rp %s) to %s was rejected. Your coins have been refunded in full to your wallet.", m[1], m[2], m[3]), true
	}
	if m := reNotifSeasonReaderBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("You placed #%s in %s and won %s tournament Coins plus an exclusive Badge and Nameplate!", m[1], TranslateMessage("en", m[2]), m[3]), true
	}
	if m := reNotifSeasonAuthorBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("You placed #%s Top Creator in %s and earned %s days of free Author Pro plus a Featured Badge!", m[1], TranslateMessage("en", m[2]), m[3]), true
	}
	if m := reNotifSeasonAuthorTop10Body.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("You placed #%s Top 10 Creator in %s and earned the Top 10 Author Badge!", m[1], TranslateMessage("en", m[2])), true
	}
	if m := reNotifSeasonSupporterBody.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Thank you for supporting authors in %s! You have been awarded the official %s badge.", TranslateMessage("en", m[1]), TranslateMessage("en", m[2])), true
	}
	if m := reTxDailyReward.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Day %s daily reward", m[1]), true
	}
	if m := reTxTipFromUser.FindStringSubmatch(msg); m != nil {
		if m[2] != "" {
			return fmt.Sprintf("Tip from user #%s: %s", m[1], m[2]), true
		}
		return fmt.Sprintf("Tip from user #%s", m[1]), true
	}
	if m := reTxAdminCoinAdjust.FindStringSubmatch(msg); m != nil {
		reason := m[2]
		if tr, ok := idToEn[reason]; ok {
			reason = tr
		}
		return fmt.Sprintf("Admin #%s coin adjustment: %s", m[1], reason), true
	}
	if m := reTxAuthorProApproved.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Author Pro subscription (%s days) approved by admin (#%s)", m[1], m[2]), true
	}
	if m := reTxQrisTopupApproved.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("QRIS top-up approved by admin (#%s)", m[1]), true
	}
	if m := reTxSeasonReward.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Season Tournament Reward (%s) - Reader Rank #%s", TranslateMessage("en", m[1]), m[2]), true
	}
	return "", false
}

func translateDynamicToId(msg string) (string, bool) {
	if m := reSeasonNewEra.FindStringSubmatch(msg); m != nil {
		return fmt.Sprintf("Season %s: Era Baru", m[1]), true
	}
	return "", false
}

// idToEn maps Indonesian backend messages to clean English equivalents.
var idToEn = map[string]string{
	// Helper, Validation & Middleware
	"Data yang dikirimkan tidak valid.":                             "The submitted data is invalid.",
	"Field tidak dikenal atau tidak didukung":                       "Unknown or unsupported field",
	"Format data tidak valid":                                       "Invalid data format",
	"nilai tidak valid":                                             "Invalid value",
	"Setujui ketentuan layanan dan kebijakan privasi sebelum mendaftar.": "Please accept the Terms of Service and Privacy Policy before signing up.",
	"Konfirmasi bahwa usia Anda memenuhi syarat sebelum mendaftar.":      "Please confirm that you meet the age requirement before signing up.",
	"Setujui ketentuan layanan dan kebijakan privasi, serta konfirmasi usia sebelum mendaftar.": "Please accept the Terms of Service and Privacy Policy, and confirm your age before signing up.",
	"Sesi kamu sudah berakhir. Silakan masuk lagi.":                 "Your session has expired. Please sign in again.",
	"Kamu tidak punya izin untuk melakukan tindakan ini.":           "You do not have permission to perform this action.",
	"Koin kamu tidak cukup untuk tindakan ini.":                     "You do not have enough coins for this action.",
	"Sesi belum dapat diperiksa. Silakan coba lagi.":                "Unable to verify your session right now. Please try again.",
	"Token telah dicabut (logged out)":                              "Token has been revoked (signed out)",
	"Platform sedang dalam pemeliharaan. Coba lagi nanti.":          "The platform is currently under maintenance. Please try again later.",
	"Karakter tidak valid dalam permintaan":                         "Invalid characters in request",
	"Teks ini memuat unsur yang melanggar aturan komunitas. Periksa dan ubah teks sebelum mengirim.": "This text contains content that violates community guidelines. Please review and edit it before submitting.",

	// Media & Upload
	"file tidak ditemukan":                                          "File not found",
	"file melebihi batas unggah":                                    "File exceeds upload limit",
	"Resolusi gambar terlalu tinggi. Maksimal 40 megapiksel per file.": "Image resolution is too high. Maximum 40 megapixels per file.",
	"Format file tidak didukung. Pakai JPG, PNG, WebP, GIF, AVIF untuk gambar, atau MP3, M4A, AAC, OGG, WAV untuk musik.": "Unsupported file format. Use JPG, PNG, WebP, GIF, or AVIF for images, or MP3, M4A, AAC, OGG, or WAV for music.",
	"File rusak atau tidak bisa dibaca. Coba ekspor ulang lalu unggah lagi.": "File is corrupted or unreadable. Please re-export and upload again.",
	"File belum terpasang. Pilih gambar atau musik dulu ya.":        "No file attached. Please select an image or audio file first.",
	"File gagal diproses. Coba lagi sebentar ya.":                   "Failed to process file. Please try again shortly.",
	"penyimpanan objek (R2) tidak dikonfigurasi":                    "Object storage (R2) is not configured",
	"penyimpanan objek (R2) belum dikonfigurasi":                    "Object storage (R2) is not configured",
	"file banner wajib diisi":                                       "Banner file is required",
	"File diproses dan tersimpan":                                   "File processed and saved",
	"File gagal disimpan ke penyimpanan. Coba lagi ya.":             "Failed to save file to storage. Please try again.",
	"Jenis unggahan tidak dikenal. Pilihan: cover, page, music, avatar, banner, wallpaper, icon, audio, image.": "Unknown upload kind. Allowed values: cover, page, music, avatar, banner, wallpaper, icon, audio, image.",

	// Auth & Account Lifecycle
	"Email ini sudah terdaftar. Coba masuk atau pakai email lain.":  "This email is already registered. Try signing in or use another email.",
	"Username ini sudah dipakai. Silakan pilih username lain.":      "This username is already taken. Please choose another username.",
	"Email atau kata sandi salah.":                                  "Invalid email or password.",
	"Terlalu banyak percobaan masuk yang gagal. Silakan coba lagi dalam 15 menit.": "Too many failed sign-in attempts. Please try again in 15 minutes.",
	"Sesi tidak berlaku. Silakan masuk lagi.":                       "Your session is no longer valid. Please sign in again.",
	"Sesi belum dapat diperbarui. Silakan coba lagi.":               "Unable to refresh session right now. Please try again.",
	"Sesi telah dicabut. Silakan masuk lagi.":                       "Your session has been revoked. Please sign in again.",
	"Sesi telah berakhir. Silakan masuk lagi.":                      "Your session has expired. Please sign in again.",
	"Sesi telah berubah. Silakan masuk lagi.":                       "Your session has changed. Please sign in again.",
	"Sesi berubah. Silakan masuk lagi.":                             "Your session has changed. Please sign in again.",
	"Sesi belum dapat diakhiri. Silakan coba lagi.":                 "Unable to end session right now. Please try again.",
	"Pengaturan penghapusan akun belum tersedia.":                   "Account deletion settings are currently unavailable.",
	"Penghapusan akun belum tersedia.":                              "Account deletion is currently unavailable.",
	"Konfirmasi penghapusan akun":                                   "Account deletion confirmation",
	"Periksa konfirmasi penghapusan akun.":                          "Please check your account deletion confirmation.",
	"Kata sandi salah. Periksa lalu coba lagi.":                     "Incorrect password. Please check and try again.",
	"Masuk ulang dengan Google untuk mengonfirmasi penghapusan akun.": "Please sign in with Google again to confirm account deletion.",
	"Masukkan kata sandi untuk mengonfirmasi penghapusan akun.":     "Please enter your password to confirm account deletion.",
	"Ketik HAPUS untuk mengonfirmasi penghapusan akun.":             "Type DELETE to confirm account deletion.",
	"Penghapusan akun administrator harus ditangani oleh pengelola.": "Administrator account deletion must be handled by system administrators.",
	"Akun telah dihapus.":                                           "Account has been deleted.",
	"Akun ini sedang dinonaktifkan.":                                "This account is currently suspended.",
	"Akun administrator tidak diizinkan berganti peran.":            "Administrator accounts are not allowed to switch roles.",
	"Notifikasi langsung belum dapat tersambung. Silakan coba lagi.": "Live notifications cannot connect right now. Please try again.",
	"Tiket notifikasi siap.":                                        "Notification ticket ready.",

	// Google Auth & Password Reset
	"Login Google belum dikonfigurasi.":                             "Google sign-in is not configured.",
	"Login Google belum dikonfigurasi di server.":                   "Google sign-in is not configured on the server.",
	"Alur login Google di web belum dikonfigurasi (GOOGLE_CLIENT_SECRET).": "Google web sign-in flow is not configured (GOOGLE_CLIENT_SECRET).",
	"Konfigurasi login Google":                                      "Google sign-in configuration",
	"id_token Google wajib diisi.":                                  "Google id_token is required.",
	"Status tautan Google":                                          "Google link status",
	"Akun Google berhasil ditautkan.":                               "Google account linked successfully.",
	"URL login Google":                                              "Google sign-in URL",
	"Sesi Google tidak dapat diterbitkan.":                          "Unable to issue Google session.",
	"Login Google berhasil":                                         "Google sign-in successful",
	"Email Google ini sudah dipakai akun dengan kata sandi. Silakan masuk dengan kata sandi lebih dulu, lalu tautkan Google dari menu Profil.": "This Google email is already used by a password account. Please sign in with your password first, then link Google from your Profile menu.",
	"Penyimpanan tautan akun sosial belum diaktifkan di server.":    "Social account link storage is not enabled on the server.",
	"Identitas Google tidak lengkap.":                               "Incomplete Google identity.",
	"Gagal memeriksa tautan Google.":                                "Failed to check Google account link.",
	"Gagal menautkan Google ke akun ini.":                           "Failed to link Google to this account.",
	"Gagal memeriksa email.":                                        "Failed to verify email.",
	"Akun Google ini belum terdaftar. Buat akun melalui halaman daftar.": "This Google account is not registered yet. Please create an account on the sign-up page.",
	"Gagal menyiapkan akun Google.":                                 "Failed to prepare Google account.",
	"Gagal membuat akun Google.":                                    "Failed to create Google account.",
	"Gagal menautkan akun Google.":                                  "Failed to link Google account.",
	"Gagal menyiapkan profil pembaca Google.":                       "Failed to prepare Google reader profile.",
	"Akun untuk tautan Google ini tidak ditemukan. Silakan hubungi admin.": "Account for this Google link was not found. Please contact an administrator.",
	"Gagal memuat akun Google.":                                     "Failed to load Google account.",
	"Gagal memeriksa tautan akun Google.":                           "Failed to check Google account link.",
	"Sesi pengguna tidak valid.":                                    "Invalid user session.",
	"Akun pengguna tidak ditemukan.":                                "User account not found.",
	"Gagal memuat akun pengguna.":                                   "Failed to load user account.",
	"Akun administrator tidak dapat ditautkan ke Google.":           "Administrator accounts cannot be linked to Google.",
	"Akun Google ini sudah tertaut ke akun Altverse lain.":          "This Google account is already linked to another AltVerse account.",
	"Akunmu sudah tertaut ke akun Google lain.":                     "Your account is already linked to another Google account.",
	"Layanan autentikasi belum siap.":                               "Authentication service is not ready.",
	"Token Google tidak valid.":                                     "Invalid Google token.",
	"Kode autorisasi Google tidak diterima.":                        "Google authorization code was not received.",
	"Permintaan login Google tidak dikenali atau sudah dipakai. Mulai login lagi.": "Google sign-in request was not recognized or has already been used. Please start sign-in again.",
	"Layanan Google sedang tidak dapat dijangkau. Coba lagi sebentar.": "Google service is currently unreachable. Please try again shortly.",
	"Fitur reset password belum dikonfigurasi di server.":           "Password reset is not configured on the server.",
	"Jika email ini terdaftar, link reset password sudah dikirim. Cek inbox atau folder spam kamu.": "If this email is registered, a password reset link has been sent. Please check your inbox or spam folder.",
	"Password berhasil diperbarui. Silakan masuk dengan password baru kamu.": "Password updated successfully. Please sign in with your new password.",
	"Password berhasil diperbarui, tetapi sesi lama gagal dicabut. Silakan masuk dengan password baru kamu.": "Password updated successfully, but older sessions could not be revoked. Please sign in with your new password.",
	"Status token reset":                                            "Reset token status",
	"Email tidak boleh kosong.":                                     "Email cannot be empty.",
	"Password minimal 8 karakter.":                                  "Password must be at least 8 characters.",
	"Link reset tidak valid atau sudah kedaluwarsa. Minta link baru dari halaman login.": "Reset link is invalid or has expired. Please request a new link from the sign-in page.",

	// Profile & User Service
	"Pengguna tidak ditemukan.":                                     "User not found.",
	"Gagal menyimpan profil.":                                       "Failed to save profile.",
	"Gagal menyimpan banner.":                                       "Failed to save banner.",
	"Gagal menyimpan foto profil.":                                  "Failed to save profile photo.",
	"Gagal menambah koin.":                                          "Failed to add coins.",
	"Gagal mengurangi koin.":                                        "Failed to deduct coins.",
	"theme_preference harus dark atau light":                        "theme_preference must be dark or light",
	"language_preference harus en atau id":                          "language_preference must be en or id",
	"social_links bukan JSON yang valid":                            "social_links is not valid JSON",
	"author_social_links bukan JSON yang valid":                     "author_social_links is not valid JSON",

	// Reader, Series, Episodes & Discovery
	"Series tidak ditemukan.":                                       "Series not found.",
	"Seri tidak ditemukan.":                                         "Series not found.",
	"Seri tidak tersedia.":                                          "Series is unavailable.",
	"Seri belum dapat diperiksa. Silakan coba lagi.":                "Unable to verify series right now. Please try again.",
	"Episode tidak ditemukan.":                                      "Episode not found.",
	"Episode atau series tidak ditemukan.":                          "Episode or series not found.",
	"Episode AU Modern tidak ditemukan.":                            "AU Modern episode not found.",
	"Sumber bacaan tidak tersedia.":                                 "Reading source is unavailable.",
	"Layanan akses episode belum siap.":                             "Episode access service is not ready.",
	"Beli episode ini dulu untuk melanjutkan membaca.":              "Unlock this episode first to continue reading.",
	"Gunakan sesi baca tautan eksternal agar durasi membaca dapat diverifikasi.": "Use an external link reading session so reading duration can be verified.",
	"Lanjutkan membaca setidaknya 15 detik sebelum progres dicatat.": "Continue reading for at least 15 seconds before progress is recorded.",
	"Sesi baca berubah atau kedaluwarsa. Muat ulang episode untuk melanjutkan.": "Reading session changed or expired. Reload the episode to continue.",
	"Progres belum dapat dicatat. Coba lagi nanti.":                 "Unable to record progress right now. Please try again later.",
	"Tautan berubah. Muat ulang episode untuk melanjutkan.":         "Link has changed. Reload the episode to continue.",
	"Progres baca dicatat.":                                         "Reading progress recorded.",
	"Sesi baca belum tersedia. Coba lagi nanti.":                    "Reading session is not available right now. Please try again later.",
	"Dokumen terbit belum tersedia.":                                "Published document is not available yet.",
	"Dokumen cerita belum tersedia.":                                "Story document is not available yet.",
	"Dokumen cerita tidak ditemukan.":                               "Story document not found.",
	"Episode tautan eksternal tidak menggunakan PIN Studio Modern.": "External link episodes do not use a Modern Studio PIN.",
	"Verifikasi episode belum tersedia.":                            "Episode verification is currently unavailable.",
	"Passcode tidak valid.":                                         "Invalid passcode.",
	"Terlalu banyak percobaan PIN yang gagal. Silakan tunggu beberapa menit.": "Too many failed PIN attempts. Please wait a few minutes.",
	"Terlalu banyak percobaan PIN. Silakan tunggu beberapa menit.":  "Too many PIN attempts. Please wait a few minutes.",
	"Payload telemetri tidak valid.":                                "Invalid telemetry payload.",
	"Nilai telemetri baca di luar batas wajar.":                     "Reading telemetry value is out of bounds.",
	"Episode ini gratis dan bisa langsung dibaca.":                  "This episode is free and can be read directly.",
	"Kamu bisa langsung membaca episode milikmu.":                   "You can read your own episode directly.",
	"Harga episode berubah. Buka ulang episode untuk melihat harga terbaru.": "Episode price has changed. Reopen the episode to see the latest price.",
	"Episode ini sudah kamu buka.":                                  "You have already unlocked this episode.",

	// AU Progress & Classic Reader
	"Jenis progres bacaan tidak dikenali.":                          "Unrecognized reading progress type.",
	"Data progres bacaan tidak boleh kosong.":                       "Reading progress data cannot be empty.",
	"Ukuran atau revisi progres alur tidak valid.":                  "Invalid flow progress size or revision.",
	"Progres alur harus berupa objek JSON.":                         "Flow progress must be a JSON object.",
	"Posisi progres bacaan di luar batas yang wajar.":               "Reading progress position is out of bounds.",
	"Persentase atau posisi gulir tidak valid.":                     "Invalid scroll percentage or position.",
	"Ukuran state ponsel melebihi batas.":                           "Phone state size exceeds limit.",
	"Identitas catatan tersimpan terlalu panjang.":                  "Saved note identifier is too long.",
	"Penyimpanan progres belum siap.":                               "Progress storage is not ready.",
	"Belum ada progres bacaan tersimpan":                            "No saved reading progress yet",
	"Progres bacaan tidak bisa dimuat.":                             "Unable to load reading progress.",
	"Progres bacaan tersimpan tidak terbaca":                        "Saved reading progress is unreadable",
	"Versi bacaan tidak bisa diperiksa.":                            "Unable to verify reading version.",
	"Cerita telah diperbarui. Mulai dari versi bacaan terbaru.":     "The story has been updated. Starting from the latest version.",
	"Progres bacaan dimuat":                                         "Reading progress loaded",
	"Progres bacaan bukan format yang dikenali.":                    "Unrecognized reading progress format.",
	"Progres bacaan tidak bisa disimpan.":                           "Unable to save reading progress.",
	"Cerita telah diperbarui. Muat ulang bacaan sebelum menyinkronkan progres.": "The story has been updated. Reload the story before syncing progress.",
	"Progres bacaan tersimpan":                                      "Reading progress saved",
	"Alamat episode tidak lengkap.":                                 "Incomplete episode address.",
	"Alamat episode tidak dikenali.":                                "Unrecognized episode address.",
	"Fitur panel belum siap.":                                       "Panel feature is not ready.",
	"Panel disimpan":                                                "Panel bookmarked",
	"Bookmark panel dihapus":                                        "Panel bookmark removed",
	"Parameter series_id tidak valid.":                              "Invalid series_id parameter.",
	"Panel tersimpan":                                               "Saved panels fetched",
	"Komentar panel":                                                "Panel comments fetched",
	"Isi komentar wajib diisi.":                                     "Comment content is required.",
	"Komentar ditambahkan":                                          "Comment added",
	"ID komentar tidak valid.":                                      "Invalid comment ID.",
	"Komentar dihapus":                                              "Comment deleted",
	"Masterlist belum siap.":                                        "Masterlist is not ready.",
	"Masterlist seri":                                               "Series masterlist fetched",
	"Panel tidak ditemukan.":                                        "Panel not found.",
	"Gagal memuat data panel.":                                      "Failed to load panel data.",
	"Buka episode terlebih dahulu untuk berinteraksi dengan panel ini.": "Unlock the episode first to interact with this panel.",
	"Masuk untuk menyimpan panel.":                                  "Sign in to bookmark panels.",
	"Gagal menyimpan bookmark panel.":                               "Failed to save panel bookmark.",
	"Masuk terlebih dahulu.":                                        "Please sign in first.",
	"Gagal menghapus bookmark panel.":                               "Failed to remove panel bookmark.",
	"Gagal memuat panel tersimpan.":                                 "Failed to load saved panels.",
	"Gagal memuat komentar panel.":                                  "Failed to load panel comments.",
	"Masuk untuk berkomentar pada panel.":                           "Sign in to comment on panels.",
	"Komentar tidak boleh kosong.":                                  "Comment cannot be empty.",
	"Komentar maksimal 1000 karakter.":                              "Comment cannot exceed 1000 characters.",
	"Komentar induk tidak valid untuk panel ini.":                   "Parent comment is not valid for this panel.",
	"Gagal menyimpan komentar panel.":                               "Failed to save panel comment.",
	"Gagal memverifikasi komentar.":                                 "Failed to verify comment.",
	"Kamu tidak memiliki izin untuk menghapus komentar ini.":        "You do not have permission to delete this comment.",
	"Gagal memuat seri.":                                            "Failed to load series.",
	"Gagal memuat masterlist seri.":                                 "Failed to load series masterlist.",

	// Collections, Notifications & Device Tokens
	"Koleksi tidak ditemukan":                                       "Collection not found",
	"gagal membuat koleksi":                                         "Failed to create collection",
	"gagal menghapus koleksi":                                       "Failed to delete collection",
	"gagal menambah seri ke koleksi":                                "Failed to add series to collection",
	"gagal menghapus seri dari koleksi":                             "Failed to remove series from collection",
	"Format pengaturan tidak dikenali.":                             "Unrecognized settings format.",
	"Format pengaturan notifikasi tidak dikenali.":                  "Unrecognized notification settings format.",
	"Tidak ada pengaturan notifikasi yang bisa disimpan.":           "No notification settings to save.",
	"Notifikasi tidak ditemukan.":                                   "Notification not found.",
	"Token perangkat tidak valid.":                                  "Invalid device token.",
	"Platform harus salah satu dari: android, ios, web.":            "Platform must be one of: android, ios, web.",
	"Nama perangkat terlalu panjang.":                               "Device name is too long.",
	"Gagal mendaftarkan perangkat.":                                 "Failed to register device.",
	"Perangkat terdaftar":                                           "Device registered",
	"Gagal menghapus perangkat.":                                    "Failed to remove device.",
	"Perangkat tidak ditemukan.":                                    "Device not found.",
	"Perangkat dihapus dari daftar push":                            "Device removed from push notifications",
	"Gagal mengambil daftar perangkat.":                             "Failed to fetch device list.",

	// Social, Comments & Reports
	"Author tidak ditemukan.":                                       "Author not found.",
	"Hanya akun mode Reader yang dapat mengikuti kreator. Beralih ke mode Reader terlebih dahulu.": "Only accounts in Reader mode can follow creators. Switch to Reader mode first.",
	"Hanya akun Author yang dapat diikuti.":                         "Only Author accounts can be followed.",
	"Hanya akun Author yang dapat diikuti. Akun Reader tidak dapat di-follow.": "Only Author accounts can be followed. Reader accounts cannot be followed.",
	"Kamu sudah mengikuti pengguna ini.":                            "You are already following this user.",
	"Hanya akun mode Author yang dapat menghapus pengikut. Beralih ke mode Author terlebih dahulu.": "Only accounts in Author mode can remove followers. Switch to Author mode first.",
	"Pengguna tersebut tidak mengikuti akunmu.":                     "That user is not following your account.",
	"Daftar pengikut hanya tersedia untuk akun Author.":             "Followers list is only available for Author accounts.",
	"Author tidak memiliki daftar Following. Beralih ke mode Reader untuk melihat kreator yang diikuti.": "Authors do not have a Following list. Switch to Reader mode to view followed creators.",
	"Daftar yang diikuti hanya dapat dibuka oleh pemilik akun.":     "Following list can only be viewed by the account owner.",
	"Series ini sudah ada di bookmark kamu.":                        "This series is already in your bookmarks.",
	"Komentar yang kamu balas tidak ditemukan.":                     "The comment you are replying to was not found.",
	"Komentar yang dibalas bukan dari episode ini.":                 "The comment being replied to does not belong to this episode.",
	"Komentar tidak ditemukan.":                                     "Comment not found.",
	"Kamu hanya bisa menghapus komentar milikmu sendiri.":           "You can only delete your own comments.",
	"Jenis konten yang dilaporkan tidak didukung.":                  "Reported content type is not supported.",
	"target_id wajib diisi.":                                        "target_id is required.",
	"Pilih alasan laporan.":                                         "Please select a report reason.",
	"Kamu tidak bisa melaporkan akun sendiri.":                      "You cannot report your own account.",
	"Laporan kamu sedang ditinjau.":                                 "Your report is currently under review.",
	"Konten yang dilaporkan tidak ditemukan.":                       "Reported content not found.",
	"Laporan belum terkirim. Coba lagi.":                            "Failed to submit report. Please try again.",
	"Laporan terkirim.":                                             "Report submitted.",

	// Wallet, Top-Up, Withdrawals, Tips & Gamification
	"Kurs penarikan belum dikonfigurasi.":                           "Withdrawal exchange rate is not configured.",
	"Masukkan jumlah coin yang ingin ditarik.":                      "Please enter the amount of coins to withdraw.",
	"Metode pembayaran tidak dikenali. Pilih QRIS dari halaman Top-Up.": "Unrecognized payment method. Please select QRIS from the Top-Up page.",
	"Paket coin tidak dikenali. Pilih paket dari daftar.":           "Unrecognized coin package. Please select a package from the list.",
	"Gagal memuat data pengguna.":                                   "Failed to load user data.",
	"Tanda tangan webhook tidak valid.":                             "Invalid webhook signature.",
	"Pesanan top-up tidak ditemukan.":                               "Top-up order not found.",
	"Nominal pembayaran tidak cocok dengan pesanan.":                "Payment amount does not match the order.",
	"Top-up tidak ditemukan":                                        "Top-up not found",
	"Unggah bukti belum tersedia. Coba lagi nanti.":                 "Proof upload is currently unavailable. Please try again later.",
	"order_id wajib diisi":                                          "order_id is required",
	"Pesanan pembayaran tidak ditemukan.":                           "Payment order not found.",
	"Pesanan ini sudah diproses. Bukti baru tidak dapat diunggah.":  "This order has already been processed. A new proof cannot be uploaded.",
	"Bukti belum berhasil diunggah. Coba lagi.":                     "Failed to upload payment proof. Please try again.",
	"Bukti belum berhasil disimpan. Coba lagi.":                     "Failed to save payment proof. Please try again.",
	"Bukti belum dapat disimpan. Coba lagi nanti.":                  "Unable to save payment proof right now. Please try again later.",
	"Bukti belum dapat diperiksa. Coba lagi nanti.":                 "Unable to verify payment proof right now. Please try again later.",
	"Status pesanan berubah. Muat ulang riwayat pembayaran sebelum mengunggah lagi.": "Order status has changed. Reload your payment history before uploading again.",
	"Bukti pembayaran terbaru sudah tersimpan. Mengunggah bukti baru menggantikan bukti sebelumnya.": "Latest payment proof saved. Uploading a new proof replaces the previous one.",
	"sudah klaim hari ini":                                          "Already claimed today",
	"Penarikan tidak ditemukan atau sudah diproses.":                "Withdrawal not found or already processed.",
	"Jumlah tip tidak valid.":                                       "Invalid tip amount.",
	"Tidak bisa memberi tip ke diri sendiri.":                       "You cannot send a tip to yourself.",
	"Penerima tip bukan author.":                                    "Tip recipient is not an author.",
	"Penerima tip tidak ditemukan.":                                 "Tip recipient not found.",
	"Gagal mengirim tip.":                                           "Failed to send tip.",
	"ID badge tidak valid":                                          "Invalid badge ID",
	"Badge belum kamu miliki":                                       "You have not earned this badge yet",
	"Badge gagal diperbarui. Coba lagi nanti.":                      "Failed to update badge. Please try again later.",
	"Belum ada musim yang berjalan.":                                "No active season is currently running.",
	"Progres misi tidak ditemukan.":                                 "Mission progress not found.",
	"Hadiah misi ini sudah kamu klaim.":                             "You have already claimed this mission reward.",
	"Misi tidak ditemukan.":                                         "Mission not found.",

	// Author Dashboard, Series, Episodes & Studios
	"Rentang analitik 30 dan 90 hari khusus untuk akun Author Pro.": "30-day and 90-day analytics ranges are exclusive to Author Pro accounts.",
	"Ekspor laporan CSV analitik khusus untuk akun Author Pro.":     "Analytics CSV report export is exclusive to Author Pro accounts.",
	"Fitur ekspor belum bisa dipakai saat ini. Coba lagi nanti.":    "Export feature is currently unavailable. Please try again later.",
	"Laporan gagal disiapkan. Coba lagi nanti.":                     "Failed to prepare report. Please try again later.",
	"Laporan gagal diunggah. Coba lagi nanti.":                      "Failed to upload report. Please try again later.",
	"Buat pesanan terlebih dahulu, lalu unggah screenshot bukti pembayaran melalui pesanan tersebut.": "Create an order first, then upload the payment proof screenshot through that order.",
	"Paket Author Pro tidak valid. Pilih paket yang tersedia.":      "Invalid Author Pro package. Please choose an available package.",
	"Pemesanan Author Pro belum tersedia. Coba lagi nanti.":         "Author Pro ordering is currently unavailable. Please try again later.",
	"Pesanan Author Pro gagal dibuat. Jangan melakukan pembayaran; coba lagi nanti.": "Failed to create Author Pro order. Do not make a payment; please try again later.",
	"Pengajuan Author Pro berhasil dibuat. Silakan unggah foto bukti transfer di aplikasi untuk diverifikasi admin.": "Author Pro order created. Please upload your transfer proof in the app for admin verification.",
	"Seri ini bukan milik Anda.":                                    "You do not own this series.",
	"ID seri tidak valid.":                                          "Invalid series ID.",
	"Judul series wajib diisi.":                                     "Series title is required.",
	"Judul series harus diisi (maksimal 512 karakter).":             "Series title is required (max 512 characters).",
	"Data series belum lengkap.":                                    "Incomplete series data.",
	"Rating usia tidak valid. Pilih all, 13+, 17+, atau 18+.":       "Invalid age rating. Choose all, 13+, 17+, or 18+.",
	"Cover gagal diunggah. Coba lagi nanti.":                        "Failed to upload cover. Please try again later.",
	"Ukuran data permintaan melebihi batas.":                        "Request body size exceeds limit.",
	"Passcode harus 4 sampai 8 digit angka.":                        "Passcode must be 4 to 8 digits.",
	"Passcode hanya boleh berisi angka.":                            "Passcode must contain digits only.",
	"Konfigurasi ponsel bukan JSON yang valid.":                     "Phone configuration is not valid JSON.",
	"Tipe series tidak valid.":                                      "Invalid series type.",
	"Format AU tidak valid.":                                        "Invalid AU format.",
	"Status series tidak dikenali.":                                 "Unrecognized series status.",
	"Versi draf tidak terbaca. Muat ulang studio sebelum menerbitkan.": "Draft version is unreadable. Reload studio before publishing.",
	"Versi draf tidak valid. Muat ulang studio sebelum menerbitkan.":   "Invalid draft version. Reload studio before publishing.",
	"Versi draf tidak valid. Muat ulang studio sebelum menyimpan.":     "Invalid draft version. Reload studio before saving.",
	"Tempel URL HTTPS publik yang ingin diperiksa.":                 "Paste the public HTTPS URL you want to check.",
	"Pemeriksaan tautan belum tersedia.":                            "Link check is currently unavailable.",
	"Tautan diperiksa; persetujuan isi tetap menunggu admin.":       "Link checked; content approval still awaits admin review.",
	"Studio belum tersedia.":                                        "Studio is currently unavailable.",
	"Draf studio dimuat":                                            "Studio draft loaded",
	"Draf belum dapat disimpan. Muat ulang studio agar versi draf dapat diperiksa.": "Unable to save draft. Reload studio so the draft revision can be verified.",
	"Dokumen dan revisi draf wajib diisi dengan format yang benar.": "Draft document and revision must be provided in a valid format.",
	"Draf studio tersimpan":                                         "Studio draft saved",
	"Salinan studio belum tersedia.":                                "Studio duplication is currently unavailable.",
	"Permintaan salinan tidak valid.":                               "Invalid duplication request.",
	"Salinan studio dibuat":                                         "Studio copy created",
	"Template seri dimuat":                                          "Series templates loaded",
	"templates harus berupa array":                                  "templates must be an array",
	"Template seri disimpan":                                        "Series templates saved",
	"doc_json tidak valid":                                          "Invalid doc_json",
	"Halaman visual hanya tersedia untuk episode AU Classic. Gunakan Studio AU Modern untuk episode ini.": "Visual pages are only available for AU Classic episodes. Use AU Modern Studio for this episode.",
	"Halaman visual hanya tersedia untuk episode AU Classic. Gunakan adegan gambar di AU Modern Studio.": "Visual pages are only available for AU Classic episodes. Use photo scenes in AU Modern Studio.",
	"Path gambar tidak valid. Unggah file lewat halaman ini dulu ya.": "Invalid image path. Please upload the file through this page first.",
	"File halaman belum tersimpan penuh. Unggah ulang halaman ini ya.": "Page file was not completely saved. Please re-upload this page.",
	"Gambar belum dapat dipakai. Unggah ulang halaman ini ya.":      "Image cannot be used yet. Please re-upload this page.",
	"Maksimal 100 halaman per episode, termasuk panel Studio yang belum dirender.": "Maximum 100 pages per episode, including unrendered Studio panels.",
	"Maksimal 100 halaman per episode.":                             "Maximum 100 pages per episode.",
	"gagal menyimpan halaman":                                       "Failed to save page",
	"Halaman tidak ditemukan.":                                      "Page not found.",
	"gagal memuat halaman":                                          "Failed to load page",
	"Halaman sudah dihapus. Muat ulang daftar halaman.":             "Page has already been deleted. Reload the page list.",
	"gagal menghapus halaman":                                       "Failed to delete page",
	"daftar halaman tidak sesuai dengan episode ini":                "Page list does not match this episode",
	"daftar halaman tidak boleh kosong":                             "Page list cannot be empty",
	"id halaman tidak valid atau duplikat":                          "Invalid or duplicate page ID",
	"gagal memuat urutan halaman":                                   "Failed to load page order",
	"gagal menyusun ulang halaman":                                  "Failed to reorder pages",
	"Tautan eksternal harus disetujui admin sebelum diterbitkan.":   "External links must be approved by an admin before publishing.",
	"Episode AU Modern belum punya adegan tersimpan. Isi minimal 1 adegan lalu simpan studio sebelum menerbitkan.": "This AU Modern episode has no saved scenes yet. Add at least 1 scene and save in studio before publishing.",
	"Kesiapan panel belum dapat diperiksa. Silakan coba lagi.":      "Unable to verify panel readiness right now. Please try again.",
	"Semua panel AU Classic harus selesai dirender sebelum menerbitkan.": "All AU Classic panels must finish rendering before publishing.",
	"Episode AU Classic belum punya halaman. Buat slide di Studio Classic atau unggah minimal 1 foto sebelum menerbitkan.": "This AU Classic episode has no pages yet. Create slides in Classic Studio or upload at least 1 photo before publishing.",
	"Penyimpanan R2 belum tersedia. Naskah belum disimpan.":         "R2 storage is unavailable. Script was not saved.",
	"Dokumen AU Classic melebihi batas ukuran 8 MB.":                "AU Classic document exceeds the 8 MB size limit.",
	"Format JSON dokumen AU Classic tidak valid.":                   "Invalid AU Classic document JSON format.",
	"Format au_script bukan JSON yang valid.":                       "au_script is not valid JSON.",
	"Audio panggilan telepon kustom memerlukan akun Author Pro. Lihat paket Author Pro untuk upgrade.": "Custom phone call audio requires an Author Pro account. View Author Pro plans to upgrade.",
	"Aplikasi chat kedua memerlukan akun Author Pro. Lihat paket Author Pro untuk upgrade.": "A second chat app requires an Author Pro account. View Author Pro plans to upgrade.",
	"Penjadwalan rilis episode otomatis khusus untuk akun Author Pro. Lihat paket Author Pro untuk mengaktifkannya.": "Automated episode release scheduling is exclusive to Author Pro accounts. View Author Pro plans to activate it.",
	"Mode tautan eksternal tidak memakai naskah Modern Studio.":     "External link mode does not use a Modern Studio script.",
	"Judul musik maksimal 255 karakter.":                            "Music title cannot exceed 255 characters.",
	"Pemeriksaan kuota AU Modern belum tersedia. Episode belum dibuat; coba lagi nanti.": "AU Modern quota check is unavailable. Episode was not created; please try again later.",
	"Gagal memeriksa kuota episode.":                                "Failed to check episode quota.",
	"Tautan sudah berubah. Muat ulang pengaturan episode sebelum menyimpan.": "Link has changed. Reload episode settings before saving.",
	"Gunakan editor tautan eksternal untuk episode ini.":            "Use the external link editor for this episode.",
	"Gunakan Studio Modern untuk menyimpan atau menerbitkan draf ini.": "Use Modern Studio to save or publish this draft.",
	"Tautan belum disetujui admin. Simpan sebagai draf dan tunggu hasil review sebelum menerbitkan.": "Link has not been approved by an admin yet. Save as draft and wait for review before publishing.",
	"Tautan belum disetujui admin. Tunggu review sebelum menerbitkan.": "Link has not been approved by an admin yet. Wait for review before publishing.",
	"Nomor episode sudah digunakan. Gunakan nomor lain.":            "Episode number is already in use. Please choose another number.",
	"Format AU tidak dapat diubah setelah karya dibuat. Buat karya baru untuk memakai format studio yang berbeda.": "AU format cannot be changed after a series is created. Create a new series to use a different studio format.",
	"Perubahan series belum berhasil disimpan. Coba lagi.":          "Failed to save series changes. Please try again.",
	"Perubahan series belum berhasil disimpan.":                     "Failed to save series changes.",
	"Kategori belum berhasil diperbarui. Muat ulang kategori lalu coba lagi.": "Failed to update categories. Reload categories and try again.",
	"Studio ini hanya untuk AU Modern.":                             "This studio is only for AU Modern.",
	"Studio ini hanya tersedia untuk seri AU Classic. Buka AU Modern Studio untuk seri ini.": "This studio is only available for AU Classic series. Open AU Modern Studio for this series.",
	"Episode ini memakai tautan eksternal. Edit melalui pengaturan episode, atau pilih Modern Studio terlebih dahulu.": "This episode uses an external link. Edit it through episode settings, or switch to Modern Studio first.",
	"Penyimpanan dokumen belum tersedia.":                           "Document storage is currently unavailable.",
	"Dokumen studio belum bisa dimuat. Silakan coba lagi.":          "Unable to load studio document. Please try again.",
	"Konfigurasi ponsel tidak terbaca.":                             "Phone configuration is unreadable.",
	"Karakter tidak terbaca.":                                       "Character data is unreadable.",
	"Karakter tidak ditemukan.":                                     "Character not found.",
	"Penyimpanan R2 belum tersedia. Draf belum disimpan.":           "R2 storage is unavailable. Draft was not saved.",
	"Dokumen studio tidak valid.":                                   "Invalid studio document.",
	"Draf belum berhasil disimpan di R2. Silakan coba lagi.":        "Failed to save draft to R2. Please try again.",
	"Draf sudah berubah di perangkat lain. Muat ulang sebelum melanjutkan.": "Draft has changed on another device. Reload before continuing.",
	"Perubahan studio belum berhasil disimpan.":                     "Failed to save studio changes.",
	"Penyimpanan studio belum tersedia.":                            "Studio storage is currently unavailable.",
	"Isi minimal satu adegan sebelum menerbitkan.":                  "Add at least one scene before publishing.",
	"Mode salinan cerita tidak valid.":                              "Invalid story duplication mode.",
	"Judul episode maksimal 512 karakter.":                          "Episode title cannot exceed 512 characters.",

	// AI Studio Partner
	"Perubahan AI diproses.":                                        "AI changes processed.",
	"Fitur AI belum dapat diproses. Draf tetap aman; coba lagi nanti.": "Unable to process AI request right now. Your draft remains safe; please try again later.",
	"Data belum dapat dibaca. Periksa isian lalu coba lagi.":        "Unable to read input data. Please check the fields and try again.",
	"Pilih screenshot JPG, PNG, atau WebP maksimal 5 MB.":           "Please select a JPG, PNG, or WebP screenshot up to 5 MB.",
	"Draf atau ingatan sudah berubah. Muat ulang sebelum melanjutkan.": "Draft or memory has changed. Reload before continuing.",
	"Versi studio dan identitas permintaan wajib diisi. Muat ulang studio lalu coba lagi.": "Studio revision and request ID are required. Reload studio and try again.",
	"Pilih maksimal 5 screenshot per permintaan.":                   "Select at most 5 screenshots per request.",
	"Tulis pesan atau ide yang ingin dibahas.":                      "Write a message or idea you would like to discuss.",
	"Pilih panel atau adegan lalu tulis bantuan yang diinginkan.":   "Select a panel or scene and describe the assistance you want.",
	"Pilih Tambahkan ke Bawah atau Isi Kanvas Kosong.":              "Choose Append to Bottom or Fill Empty Canvas.",
	"Blueprint maksimal 12 bagian dengan judul dan ringkasan singkat.": "Blueprint can have at most 12 beats with a title and short summary.",
	"Tambahkan minimal satu bagian sebelum menyetujui blueprint.":   "Add at least one beat before approving the blueprint.",
	"Setiap bagian memerlukan ID unik, judul, dan deskripsi maksimal 1.600 karakter.": "Each beat requires a unique ID, title, and description up to 1,600 characters.",
	"Bagian ingatan tidak dikenal.":                                 "Unrecognized memory section.",
	"Setiap bagian ingatan maksimal 4.000 karakter.":                "Each memory section can be at most 4,000 characters.",
	"Ingatan series maksimal 12.000 karakter. Ringkas catatan tanpa menghapus fakta penting.": "Series memory cannot exceed 12,000 characters. Summarize notes without removing key facts.",
	"Layanan AI belum diaktifkan. Ingatan seri dan ringkasan manual tetap tersedia.": "AI service is not enabled yet. Series memory and manual recaps remain available.",
	"Layanan AI sedang sibuk atau menunggu batas pemakaian pulih. Coba lagi nanti; draf tetap aman.": "AI service is busy or waiting for rate limits to recover. Please try again later; your draft remains safe.",
	"Layanan AI sedang sibuk atau menunggu batas pemakaian pulih. Coba lagi sebentar; draf kamu tetap aman.": "AI service is busy or waiting for rate limits to recover. Please try again shortly; your draft remains safe.",
	"Penyimpanan pribadi belum tersedia. Coba lagi nanti.":          "Private storage is currently unavailable. Please try again later.",
	"Data AI belum dapat dimuat. Draf kamu tetap aman.":             "Unable to load AI data. Your draft remains safe.",
	"Perubahan belum berhasil disimpan. Coba lagi nanti.":           "Unable to save changes right now. Please try again later.",
	"Episode tidak ditemukan atau bukan milikmu.":                   "Episode not found or not owned by you.",
	"Dokumen studio belum dapat dimuat. Coba lagi nanti.":           "Unable to load studio document. Please try again later.",
	"Dokumen studio belum tersedia.":                                "Studio document is currently unavailable.",
	"Bantuan AI sedang dinonaktifkan sementara. Ingatan dan draf tetap tersedia.": "AI assistance is temporarily disabled. Memory and drafts remain available.",
	"Bantuan AI sedang dinonaktifkan sementara. Draf tetap aman.":   "AI assistance is temporarily disabled. Your draft remains safe.",
	"Bantuan AI sedang dinonaktifkan sementara. Draf dan ingatan tetap aman.": "AI assistance is temporarily disabled. Your draft and memory remain safe.",
	"Ringkasan hanya untuk episode ini atau episode sebelumnya dalam series yang sama.": "Recaps are only available for this episode or earlier episodes in the same series.",
	"Konfirmasi ringkasan maksimal 1.600 karakter dan adegan penutup maksimal 2.400 karakter.": "Confirmed recap can be at most 1,600 characters and closing scene up to 2,400 characters.",
	"Isi episode sudah berubah. Periksa ringkasan dan konfirmasi lagi.": "Episode content has changed. Please review the recap and confirm again.",
	"Episode sebelumnya berubah. Periksa konteks lalu buat proposal baru.": "A previous episode has changed. Please review the context and generate a new proposal.",
	"Proposal tidak sesuai draf atau batas paket saat ini. Muat ulang dan buat proposal baru.": "Proposal does not match the current draft or plan limits. Reload and create a new proposal.",
	"Konteks terlalu panjang. Ringkas ingatan atau blueprint sebelum melanjutkan; catatan paten tidak dipotong otomatis.": "Context is too long. Please shorten the memory or blueprint before continuing; pinned notes are not truncated automatically.",
	"Blueprint AI belum dapat dibaca.":                              "Unable to read AI blueprint.",
	"Blueprint AI belum sesuai batas studio.":                       "AI blueprint does not meet studio limits.",
	"Episode ini memakai tautan eksternal. Pelajari atau isi ringkasannya; buat episode Studio untuk menerapkan kanvas AI.": "This episode uses an external link. Digest or fill in its recap; create a Studio episode to apply an AI canvas.",
	"Konfirmasikan ringkasan episode yang belum dipelajari agar cerita tetap nyambung.": "Confirm the recap of undigested episodes first so the story stays connected.",
	"Susun dan setujui blueprint sebelum membuat proposal kanvas.":  "Create and approve a blueprint before generating a canvas proposal.",
	"Pilih episode ini atau episode sebelumnya dari series yang sama.": "Select this episode or an earlier episode from the same series.",
	"Episode sebelumnya berubah saat konteks disiapkan. Muat ulang studio lalu coba lagi.": "A previous episode changed while context was being prepared. Reload studio and try again.",
	"Kuota AI harian sudah terpakai. Coba lagi setelah reset atau lihat paket Author Pro.": "Daily AI quota exhausted. Try again after reset or check Author Pro plans.",
	"Masih ada proses AI yang berjalan. Tunggu hasilnya atau batalkan dahulu.": "An AI job is still running. Please wait for it to finish or cancel it first.",
	"Proses AI tidak ditemukan.":                                    "AI job not found.",
	"Identitas permintaan AI tidak valid. Muat ulang studio lalu coba lagi.": "Invalid AI request ID. Reload studio and try again.",
	"Penyedia AI belum dikonfigurasi.":                              "AI provider is not configured.",
	"Layanan AI belum dapat merespons. Silakan coba lagi.":          "AI service could not respond. Please try again.",
	"Waktu pemrosesan AI habis. Draf kamu tetap aman.":              "AI processing timed out. Your draft remains safe.",
	"AI belum dapat membantu permintaan ini. Coba ubah instruksinya.": "AI cannot assist with this request. Please try rephrasing your instructions.",
	"Hasil AI belum lengkap. Coba kurangi jumlah adegan.":           "AI output was incomplete. Try reducing the number of scenes.",
	"Hasil AI belum sesuai format yang aman. Draf tidak diubah.":    "AI output did not match the safe format. Your draft was not modified.",
	"Penyedia AI sedang membatasi permintaan. Coba lagi nanti.":     "AI provider is currently rate-limiting requests. Please try again later.",
	"Layanan AI sedang belum tersedia untuk permintaan ini. Coba lagi nanti.": "AI service is currently unavailable for this request. Please try again later.",
	"Catatan AI privat belum dapat dibaca. Muat ulang dan coba lagi.": "Private AI notes could not be read. Reload and try again.",

	// Additional Auth, WebSocket & Security
	"Login Google gagal.":                                           "Google sign-in failed.",
	"Tiket notifikasi tidak berlaku.":                               "Invalid notification ticket.",
	"Sesi notifikasi tidak berlaku.":                                "Invalid notification session.",
	"Akses ditolak oleh sistem keamanan":                            "Access denied by security system.",
	"Pengelolaan penyedia AI memerlukan koneksi HTTPS yang aman.":   "AI provider management requires a secure HTTPS connection.",
	"Unggah cover belum bisa dipakai saat ini. Coba lagi nanti.":    "Cover upload is currently unavailable. Please try again later.",
	"Gagal membuat episode.":                                        "Failed to create episode.",
	"Gagal memperbarui episode.":                                    "Failed to update episode.",
	"Gagal menerbitkan episode.":                                    "Failed to publish episode.",

	// Classic Studio, Templates & Validation
	"Tidak ada slide kelebihan yang bisa dipindahkan.":              "No overflow slides available to move.",
	"Episode tujuan harus berbeda dari episode asal.":               "Target episode must be different from the source episode.",
	"Episode tujuan harus berada di seri yang sama.":                "Target episode must belong to the same series.",
	"Slide yang dipilih tidak ditemukan di episode ini.":            "Selected slides were not found in this episode.",
	"gender harus female, male, atau unspecified.":                  "gender must be female, male, or unspecified.",
	"default_theme harus auto, light, atau dark.":                   "default_theme must be auto, light, or dark.",
	"contact_aliases harus berupa objek JSON pasangan char_key dan nama kontak.": "contact_aliases must be a JSON object mapping char_key to contact name.",
	"Jumlah contact_aliases melebihi batas karakter per seri.":      "Number of contact_aliases exceeds the character limit per series.",
	"char_key tidak valid (1-64 karakter).":                         "Invalid char_key (1-64 characters).",
	"display_name wajib diisi (maksimal 120 karakter).":             "display_name is required (max 120 characters).",
	"Path avatar karakter tidak valid.":                             "Invalid character avatar path.",
	"verified_tier harus none, blue, gold, atau grey.":              "verified_tier must be none, blue, gold, or grey.",
	"Rasio aspek classic tidak valid. Pilihan: 4:5, 1:1, 3:4, 9:16.": "Invalid classic aspect ratio. Options: 4:5, 1:1, 3:4, 9:16.",
	"classic_settings harus berupa objek JSON yang valid.":          "classic_settings must be a valid JSON object.",
	"classic_settings melebihi ukuran maksimal 64 KB.":              "classic_settings exceeds the 64 KB size limit.",
	"panel_templates harus berupa daftar array.":                    "panel_templates must be an array.",
	"Maksimal 12 template panel per seri.":                          "Maximum 12 panel templates per series.",
	"Format template panel tidak valid.":                            "Invalid panel template format.",
	"Template panel tidak boleh memakai skin terlarang.":            "Panel templates cannot use a prohibited skin.",
	"Identitas panel terlalu panjang.":                              "Panel identifier is too long.",
	"Identitas panel tidak valid.":                                  "Invalid panel identifier.",
	"doc_hash panel tidak cocok atau kedaluwarsa. Simpan lalu render ulang panel ini.": "Panel doc_hash does not match or is outdated. Save and re-render this panel.",
	"doc_hash panel sudah berubah; render ulang versi terbaru sebelum upload": "Panel doc_hash has changed; re-render the latest version before uploading.",
	"maksimal 100 panel per episode":                                "Maximum 100 panels per episode.",
	"maksimal 40 karakter per seri":                                 "Maximum 40 characters per series.",
	"maksimal 200 aset per seri":                                    "Maximum 200 assets per series.",
	"daftar urutan panel tidak cocok dengan seluruh panel di episode ini": "Panel order list does not match all panels in this episode.",
	"Belum ada panel untuk diekspor.":                               "No panels available to export.",
	"asset_type tidak valid (character, scene, prop, sticker, backdrop).": "Invalid asset_type (character, scene, prop, sticker, backdrop).",
	"Aset seri tidak ditemukan.":                                    "Series asset not found.",
	"Jumlah slide per permintaan wajib 1 sampai 20.":                "Number of slides per request must be between 1 and 20.",
	"r2_key slide tidak valid atau di luar prefix yang diizinkan.":  "Invalid slide r2_key or outside the allowed prefix.",
	"File gambar slide belum tersimpan penuh di R2.":                "Slide image file was not completely saved to R2.",
	"Objek R2 slide bukan gambar yang valid.":                       "Slide R2 object is not a valid image.",
	"layanan seri belum tersedia":                                   "Series service is currently unavailable.",
	"layanan episode belum tersedia":                                "Episode service is currently unavailable.",
	"Jenis panel atau skin ini dilarang karena berpotensi memalsukan bukti transaksi atau dokumen identitas resmi.": "This panel type or skin is prohibited because it could forge transaction proofs or official identity documents.",
	"doc_json panel harus berupa objek JSON yang valid":             "Panel doc_json must be a valid JSON object.",
	"watermark panel harus berupa teks":                             "Panel watermark must be text.",
	"watermarkText panel harus berupa teks":                         "Panel watermarkText must be text.",
	"terlalu banyak peserta dalam satu panel":                       "Too many participants in a single panel.",
	"maksimal 9 foto grid profil dalam satu panel":                  "Maximum 9 profile grid photos per panel.",
	"maksimal 8 sorotan profil dalam satu panel":                    "Maximum 8 profile highlights per panel.",
	"maksimal 12 penonton story dalam satu panel":                   "Maximum 12 story viewers per panel.",
	"maksimal 10 catatan notes dalam satu panel":                    "Maximum 10 notes per panel.",
	"maksimal 14 komentar live dalam satu panel":                    "Maximum 14 live comments per panel.",
	"maksimal 12 baris kotak masuk dalam satu panel":                "Maximum 12 inbox rows per panel.",
	"maksimal 8 pesan email atau kerja dalam satu panel":            "Maximum 8 email or work messages per panel.",
	"URI media SVG atau skrip tidak diizinkan":                      "SVG or script media URIs are not allowed.",
	"format data URI media tidak didukung":                          "Unsupported media data URI format.",
	"gambar base64 inline harus diunggah lebih dulu lewat penyimpanan media": "Inline base64 images must be uploaded through media storage first.",
	"encoding base64 gambar tidak valid":                            "Invalid image base64 encoding.",
	"Template panel melebihi batas 64 KB.":                          "Panel templates exceed the 64 KB size limit.",
	"Template panel harus berupa objek JSON.":                       "Panel template must be a JSON object.",
	"Identitas template wajib unik.":                                "Template ID must be unique.",
	"Nama template wajib diisi, maksimal 120 karakter.":             "Template name is required (max 120 characters).",
	"Rasio template tidak valid.":                                   "Invalid template aspect ratio.",
	"Dokumen template wajib berupa objek JSON.":                     "Template document must be a JSON object.",
	"Penyimpanan template belum tersedia.":                          "Template storage is currently unavailable.",
	"Template belum bisa dimuat.":                                   "Unable to load templates right now.",
	"Template tersimpan tidak terbaca.":                             "Saved templates could not be read.",
	"Template belum berhasil disimpan.":                             "Failed to save templates.",

	// Modern Studio & External Link Validation
	"Dokumen AU Modern melebihi batas ukuran 8 MB.":                 "AU Modern document exceeds the 8 MB size limit.",
	"Dokumen studio harus berupa objek JSON.":                       "Studio document must be a JSON object.",
	"Dokumen studio memerlukan phone dan script.":                   "Studio document requires phone and script sections.",
	"Dokumen melebihi batas 8 MB. Kurangi konten atau unggah media lebih dulu.": "Document exceeds the 8 MB limit. Reduce content or upload media files first.",
	"Data cerita harus berupa objek JSON yang valid.":               "Story data must be a valid JSON object.",
	"Pengaturan ponsel harus berupa objek.":                         "Phone settings must be an object.",
	"Kode buka draf hanya boleh berisi maksimal 8 digit angka.":     "Draft passcode can contain at most 8 digits.",
	"Kode buka hanya boleh berisi angka. Lengkapi 4 sampai 8 digit sebelum terbit.": "Passcode must contain digits only. Complete 4 to 8 digits before publishing.",
	"Alur cerita harus berupa objek.":                               "Story flow must be an object.",
	"Daftar adegan tidak valid atau melebihi 500 adegan.":           "Scene list is invalid or exceeds 500 scenes.",
	"Setiap adegan harus berupa objek.":                             "Each scene must be an object.",
	"Konfigurasi ponsel bukan format yang dikenali.":                "Phone configuration is not in a recognized format.",
	"Naskah episode bukan format yang dikenali.":                    "Episode script is not in a recognized format.",
	"Judul cerita melebihi batas maksimum 120 karakter.":            "Story title exceeds the 120-character limit.",
	"Nama kota cerita melebihi batas maksimum.":                     "Story city name exceeds the maximum length.",
	"Deskripsi cerita melebihi batas maksimum 10000 karakter.":      "Story description exceeds the 10,000-character limit.",
	"Jumlah tokoh melebihi batas maksimum.":                         "Character count exceeds the maximum limit.",
	"Nama ponsel melebihi batas maksimum 100 karakter.":             "Phone name exceeds the 100-character limit.",
	"Nama pemilik ponsel melebihi batas maksimum 100 karakter.":     "Phone owner name exceeds the 100-character limit.",
	"Jam mulai cerita harus antara 00:00 dan 23:59.":                "Story start time must be between 00:00 and 23:59.",
	"Jenis bingkai ponsel tidak dikenal.":                           "Unrecognized phone frame type.",
	"Tema ponsel tidak dikenal.":                                    "Unrecognized phone theme.",
	"Aplikasi chat belum didukung.":                                 "Chat app is not supported yet.",
	"Aplikasi chat kedua belum didukung.":                           "Second chat app is not supported yet.",
	"Suhu cuaca di luar rentang yang wajar.":                        "Weather temperature is outside the valid range.",
	"Kelembapan cuaca harus antara 0 dan 100.":                      "Weather humidity must be between 0 and 100.",
	"Kode buka harus 4 sampai 8 digit.":                             "Passcode must be 4 to 8 digits.",
	"Kode buka hanya boleh berisi angka.":                           "Passcode must contain digits only.",
	"Jumlah aplikasi di layar utama melebihi batas maksimum 12.":    "Home screen app count exceeds the maximum of 12.",
	"Jumlah aplikasi di bilah bawah melebihi batas maksimum 4.":     "Dock app count exceeds the maximum of 4.",
	"Gunakan tautan HTTPS agar media cerita dapat dibuka dengan aman.": "Use an HTTPS link so story media can be loaded securely.",
	"Tautan media tidak valid.":                                     "Invalid media link.",
	"Gunakan tautan media publik, bukan alamat jaringan internal.":  "Use a public media link, not an internal network address.",
	"Tautan halaman Altverse bukan media cerita. Unggah media atau gunakan URL media langsung.": "AltVerse page links are not story media. Upload media or use a direct media URL.",
	"Tautan atau aset media tidak diizinkan.":                       "Media link or asset is not allowed.",
	"Jumlah bagian cerita melebihi batas maksimum.":                 "Story section count exceeds the maximum limit.",
	"Judul bagian cerita melebihi batas maksimum 200 karakter.":     "Story section title exceeds the 200-character limit.",
	"Jumlah adegan melebihi batas maksimum.":                        "Scene count exceeds the maximum limit.",
	"Judul adegan melebihi batas maksimum 200 karakter.":            "Scene title exceeds the 200-character limit.",
	"Setiap adegan harus punya id.":                                 "Every scene must have an ID.",
	"Pemeriksaan duplikat tautan belum tersedia. Coba lagi.":        "Duplicate link check is currently unavailable. Please try again.",
	"Duplikat tautan belum dapat diperiksa. Coba lagi.":             "Unable to verify duplicate links right now. Please try again.",
	"Tautan juga digunakan author lain. Admin perlu memeriksa sumber dan kepemilikan; akun tidak diblokir otomatis.": "This link is also used by another author. An admin needs to review the source and ownership; your account is not automatically blocked.",
	"Pilih Modern Studio atau tautan eksternal.":                    "Choose Modern Studio or external link.",
	"Tautan eksternal hanya tersedia untuk seri AU Modern.":         "External links are only available for AU Modern series.",
	"Pilih mode tautan eksternal sebelum menempel tautan cerita.":   "Select external link mode before pasting a story link.",
	"Tempel tautan HTTPS publik cerita terlebih dahulu.":            "Paste a public HTTPS story link first.",
	"Tautan ini berada di luar Altverse. Persetujuan bukan jaminan keamanan atau kepemilikan; konten dapat berubah. Paywall Altverse tidak dapat melindungi URL publik di luar Altverse.": "This link is hosted outside AltVerse. Approval is not a guarantee of safety or ownership; content may change. The AltVerse paywall cannot protect public URLs hosted outside AltVerse.",
	"tautan tidak valid":                                            "invalid link",
	"gunakan tautan HTTPS publik tanpa akun, sandi, atau port khusus": "use a public HTTPS link without credentials or custom ports",
	"gunakan nama domain publik yang valid":                         "use a valid public domain name",
	"tautan eksternal tidak boleh mengarah ke halaman atau layanan internal Altverse": "external link cannot point to internal AltVerse pages or services",
	"domain lokal tidak diizinkan":                                  "local domains are not allowed",
	"path tautan tidak valid":                                       "invalid link path",
	"tautan harus membuka halaman cerita HTML, bukan berkas unduhan": "link must open an HTML story page, not a downloadable file",
	"query tautan tidak valid":                                      "invalid link query string",
	"tautan terlalu panjang setelah dinormalisasi":                  "link is too long after normalization",
	"domain belum dapat dijangkau":                                  "domain could not be reached",
	"alamat jaringan privat atau khusus tidak diizinkan":            "private or special network addresses are not allowed",
	"alamat koneksi tidak diizinkan":                                "connection address is not allowed",
	"domain ini diblokir atau merupakan pemendek tautan":            "this domain is blocked or is a URL shortener",
	"domain kustom belum diizinkan":                                 "custom domains are not allowed yet",
	"terlalu banyak pengalihan tautan":                              "too many link redirects",
	"Tautan belum berhasil diperiksa. Pastikan cerita dapat diakses publik, lalu coba lagi.": "Unable to verify link. Make sure the story is publicly accessible and try again.",
	"Halaman cerita tidak dapat dibuka tanpa login atau sedang tidak tersedia.": "Story page cannot be opened without sign-in or is currently unavailable.",
	"Tautan harus membuka halaman cerita HTML, bukan unduhan.":      "Link must open an HTML story page, not a download.",
	"Isi halaman belum dapat diperiksa. Coba lagi.":                 "Unable to inspect page content. Please try again.",
	"Tautan tidak mengembalikan dokumen halaman HTML.":              "Link did not return an HTML page document.",
	"Tujuan pengalihan tidak valid.":                                "Invalid redirect target.",
	"Tautan baru memerlukan pemeriksaan isi dan kepemilikan oleh admin.": "New links require content and ownership review by an admin.",
	"Pemeriksaan manual diperlukan karena halaman mengandung kata yang perlu ditinjau. Deteksi kata bukan penetapan pelanggaran.": "Manual review is required because the page contains flagged keywords. Keyword detection is not a violation ruling.",
	"Tautan musik terlalu panjang.":                                 "Music link is too long.",
	"Gunakan berkas musik yang diunggah atau URL HTTPS publik.":     "Use an uploaded music file or a public HTTPS URL.",
	"Path musik tidak valid.":                                       "Invalid music path.",
	"Gunakan URL musik HTTPS publik tanpa sandi atau port khusus.":  "Use a public HTTPS music URL without credentials or custom ports.",
	"Alamat IP langsung tidak diizinkan untuk musik.":               "Direct IP addresses are not allowed for music.",
	"Tautan musik tidak valid.":                                     "Invalid music link.",

	// AI Studio Compiler & Inline Validation
	"Pilih satu cabang atau adegan tujuan sebelum menerapkan hasil AI.": "Select a target branch or scene before applying AI output.",
	"Adegan penutup yang dipilih tidak terhubung ke alur pembaca (misalnya berada setelah layar padam). Pilih adegan sebelum penutup sebagai sambungan.": "The selected closing scene is not connected to the reader flow (for example, it is placed after a blackout). Choose a scene before the ending as the connection point.",
	"AI memakai media yang belum dipilih dari aset cerita.":         "AI used media that has not been selected from story assets.",
	"AI memakai gambar yang belum disetujui.":                       "AI used an unapproved image.",
	"Pengirim pesan AI belum ada pada pemeran cerita.":              "AI message sender is not in the story cast.",
	"Jenis panel dan skin hasil AI belum selaras. Susun ulang proposal agar dapat dirender dengan benar.": "AI panel mode and skin do not match. Regenerate the proposal so it can render properly.",
	"Tokoh hasil AI belum ada pada pemeran seri. Tambahkan atau pilih tokoh yang sudah disetujui.": "AI character is not in the series cast. Add or select an approved character.",
	"Draf sudah berisi cerita. Gunakan Tambahkan agar karya lama tetap aman.": "Draft already contains story content. Use Append so existing work stays safe.",
	"Cerita lama masih memakai checkpoint. Buka dan simpan di Studio terlebih dahulu sebelum menambahkan hasil AI.": "This legacy story still uses checkpoints. Open and save it in Studio first before adding AI output.",
	"Jenis adegan AI belum didukung Studio.":                        "AI scene type is not supported by Studio.",
	"Aplikasi pada hasil AI belum didukung reader.":                 "App in AI output is not supported by the reader.",
	"Catatan yang akan dibuka belum tersedia. Buat catatan di aplikasi Notes terlebih dahulu.": "The note to unlock does not exist yet. Create the note in the Notes app first.",
	"Tokoh pada adegan AI belum disetujui pada pemeran cerita.":     "Character in AI scene is not approved in the story cast.",
	"ID adegan AI kosong, berulang, atau tidak valid.":              "AI scene ID is empty, duplicate, or invalid.",
	"ID adegan berbenturan. Susun proposal baru.":                   "Scene ID conflict detected. Generate a new proposal.",
	"Tujuan adegan AI tidak ada pada proposal.":                     "AI scene target does not exist in the proposal.",
	"Pilihan AI harus mempunyai teks dan tujuan yang valid.":        "AI choices must have valid text and a target scene.",
	"Penutup baru akan memotong cerita lama. Sisipkan adegan tanpa ending sebelum penutup yang sudah ada.": "A new ending would cut off the existing story. Insert scenes without an ending before the existing ending.",
	"Percakapan AI belum berisi pesan.":                             "AI chat scene has no messages.",
	"Adegan pilihan AI belum berisi opsi.":                          "AI choice scene has no options.",
	"Pilih gambar dari aset cerita untuk adegan foto.":              "Select an image from story assets for the photo scene.",
	"Panggilan AI belum mempunyai percakapan atau media.":           "AI call scene has no dialogue or media.",
	"Alur hasil AI berputar tanpa adegan lanjutan atau penutup.":    "AI flow loops without a continuation or ending scene.",
	"Ada cabang hasil AI yang berputar tanpa jalan keluar. Perbaiki alurnya sebelum menerapkan.": "An AI branch loops without an exit. Fix the flow before applying.",
	"Ada adegan AI yang tidak tersambung ke alur pembaca.":          "Some AI scenes are not connected to the reader flow.",
	"Bantuan teks hanya boleh mengubah tulisan pada bagian yang dipilih. Tokoh, media, urutan, dan cabang cerita tetap dipertahankan.": "Inline text assistance may only modify text in the selected section. Characters, media, ordering, and story branches are preserved.",
	"Belum ada perubahan teks pada hasil AI.":                       "No text changes were produced by AI.",
	"Adegan yang dipilih sudah berubah atau dihapus. Buka kembali Studio.": "The selected scene has changed or been deleted. Reopen Studio.",
	"Episode perlu dipelajari ulang sebelum konteksnya dipakai.":    "This episode needs to be re-digested before its context can be used.",

	// System Notifications, Preferences, Missions, Badges & Author Pro Packages
	"Selamat, pencapaian baru!":                                     "Congratulations, new milestone!",
	"Pengikut baru!":                                                "New follower!",
	"Seseorang mulai mengikuti kamu. Episode baru akan dinotifikasi ke pengikut.": "Someone started following you. Followers will be notified of new episodes.",
	"Serial kamu disukai":                                           "Your series was liked",
	"Episode kamu disukai":                                          "Your episode was liked",
	"Komentar baru":                                                 "New comment",
	"Komentar kamu dibalas":                                         "Your comment received a reply",
	"Komentarmu baru saja dibalas.":                                 "Someone just replied to your comment.",
	"Komentar kamu disukai":                                         "Your comment was liked",
	"Hadiah harian tersedia!":                                       "Daily reward available!",
	"Klaim hadiah harian kamu hari ini sebelum tengah malam WIB.":   "Claim your daily reward today before midnight WIB.",
	"Kamu menerima tip!":                                            "You received a tip!",
	"Episode baru terbit!":                                          "New episode published!",
	"Series baru terbit!":                                           "New series published!",
	"Episode di-unlock":                                             "Episode unlocked",
	"Author Pro Aktif!":                                             "Author Pro Active!",
	"Top-Up Koin Berhasil!":                                         "Coin Top-Up Successful!",
	"Pembayaran QRIS Belum Dapat Diverifikasi":                      "QRIS Payment Could Not Be Verified",
	"Series Diturunkan oleh Moderator":                              "Series Taken Down by Moderator",
	"Series Dipulihkan!":                                            "Series Restored!",
	"Laporan Kamu Telah Ditindaklanjuti":                            "Your Report Has Been Reviewed",
	"Pemberitahuan Moderasi Konten":                                 "Content Moderation Notice",
	"Author Pro Diaktifkan!":                                        "Author Pro Activated!",
	"Status Author Pro Berakhir":                                    "Author Pro Status Ended",
	"Masa aktif Author Pro akunmu telah dinonaktifkan oleh admin.":  "Your account's Author Pro subscription has been deactivated by an admin.",
	"Penarikan Dana Berhasil Ditransfer!":                           "Withdrawal Transferred Successfully!",
	"Pengajuan Penarikan Ditolak":                                   "Withdrawal Request Rejected",
	"Saldo Koin Ditambahkan":                                        "Coin Balance Added",
	"Penyesuaian Saldo Koin":                                        "Coin Balance Adjustment",
	"Saldo Koin Dikurangi":                                          "Coin Balance Deducted",
	"Selamat! Hadiah Turnamen Musim":                                "Congratulations! Season Tournament Reward",
	"Selamat! Penghargaan Kreator Musim":                            "Congratulations! Season Creator Award",
	"Gelar Top Supporter Musim":                                     "Season Top Supporter Title",
	"Suntik Koin Manual Admin":                                      "Manual Admin Coin Credit",
	"Pengurangan Koin Manual Admin":                                 "Manual Admin Coin Deduction",
	"Badge disematkan":                                              "Badge pinned",
	"Sematan badge dilepas":                                         "Badge unpinned",

	// Daily XP Sources & Seeded Missions
	"Login Harian":                                                  "Daily Sign-In",
	"Baca Episode":                                                  "Read Episodes",
	"Komentar":                                                      "Comments",
	"Follow Author":                                                 "Follow Authors",
	"Bookmark Seri":                                                 "Bookmark Series",
	"Like Episode":                                                  "Like Episodes",
	"Masuk ke aplikasi hari ini.":                                   "Sign in to the app today.",
	"Pembaca Rajin":                                                 "Diligent Reader",
	"Baca 5 episode hari ini.":                                      "Read 5 episodes today.",
	"Komentator Aktif":                                              "Active Commenter",
	"Tinggalkan 3 komentar hari ini.":                               "Leave 3 comments today.",
	"Suka Mendukung":                                                "Supportive Reader",
	"Sukai 5 episode hari ini.":                                     "Like 5 episodes today.",
	"Pembaca Mingguan":                                              "Weekly Reader",
	"Baca 25 episode minggu ini.":                                   "Read 25 episodes this week.",
	"Diskusi Mingguan":                                              "Weekly Discussion",
	"Tinggalkan 15 komentar minggu ini.":                            "Leave 15 comments this week.",
	"Jaringan Sosial":                                               "Social Network",
	"Ikuti 5 author minggu ini.":                                    "Follow 5 authors this week.",
	"Kolektor":                                                      "Collector",
	"Tandai 5 series minggu ini.":                                   "Bookmark 5 series this week.",

	// Seeded Badges & Season Rewards
	"Penggemar Pertama":                                             "First Fan",
	"Mendapatkan follower pertamanya.":                              "Earned your first follower.",
	"Penulis Populer":                                               "Popular Author",
	"Dikuti oleh 50 pembaca.":                                       "Followed by 50 readers.",
	"Diikuti oleh 50 pembaca.":                                      "Followed by 50 readers.",
	"Bintang Platform":                                              "Rising Star",
	"Dikuti oleh 500 pembaca.":                                      "Followed by 500 readers.",
	"Diikuti oleh 500 pembaca.":                                     "Followed by 500 readers.",
	"Pembaca Pertama":                                               "First Read",
	"Menyelesaikan episode pertamanya.":                             "Finished reading your first episode.",
	"Pembaca Setia":                                                 "Avid Reader",
	"Menyelesaikan 50 episode.":                                     "Finished reading 50 episodes.",
	"Kutu Buku":                                                     "Bookworm",
	"Menyelesaikan 200 episode.":                                    "Finished reading 200 episodes.",
	"Pendukung":                                                     "Patron",
	"Menghabiskan 100 coin untuk dukungan.":                         "Spent 100 coins supporting creators.",
	"Sultan Dukungan":                                               "Top Patron",
	"Menghabiskan 1.000 coin untuk dukungan.":                       "Spent 1,000 coins supporting creators.",
	"Sosialita":                                                     "Social Butterfly",
	"Mengikuti 10 author.":                                          "Followed 10 authors.",
	"Podium Perak":                                                  "Silver Podium",
	"Podium Perunggu":                                               "Bronze Podium",
	"Juara 1 Turnamen Musim Global":                                 "#1 Champion of the Global Season Tournament",
	"Peringkat 2 Turnamen Musim Global":                             "#2 Runner-Up of the Global Season Tournament",
	"Peringkat 3 Turnamen Musim Global":                             "#3 Podium of the Global Season Tournament",
	"Peringkat 4-10 Turnamen Musim Global":                          "Top 4-10 of the Global Season Tournament",
	"Kreator AU Terbaik #1 Musim Ini":                               "#1 Top AU Creator of the Season",
	"Kreator AU Peringkat #2 Musim Ini":                             "#2 Top AU Creator of the Season",
	"Kreator AU Peringkat #3 Musim Ini":                             "#3 Top AU Creator of the Season",
	"Kreator AU Top 10 Musim Ini":                                   "Top 10 AU Creator of the Season",
	"Top Donatur Utama Musim Ini":                                   "#1 Top Supporter of the Season",
	"Top 3 Donatur Musim Ini":                                       "Top 3 Supporter of the Season",
	"Top 10 Donatur Musim Ini":                                      "Top 10 Supporter of the Season",
	"Season 1: Era Baru":                                            "Season 1: New Era",
	"Konfirmasi QRIS Author Pro":                                    "Author Pro QRIS confirmation",
	"100 Koin + Season Champion Rare Badge + Apex Gold Nameplate":   "100 Coins + Season Champion Rare Badge + Apex Gold Nameplate",
	"60 Koin + Podium Perak Rare Badge + Silver Sheen Nameplate":    "60 Coins + Silver Podium Rare Badge + Silver Sheen Nameplate",
	"40 Koin + Podium Perunggu Rare Badge + Bronze Sheen Nameplate": "40 Coins + Bronze Podium Rare Badge + Bronze Sheen Nameplate",
	"20 Koin + Top 10 Global Rare Badge + Top 10 Slate Nameplate":   "20 Coins + Top 10 Global Rare Badge + Top 10 Slate Nameplate",
	"30 Hari Author Pro + Featured Homepage Banner + Author of the Season Badge + Pro Author Nameplate": "30 Days Author Pro + Featured Homepage Banner + Author of the Season Badge + Pro Author Nameplate",
	"14 Hari Author Pro + Slot Rekomendasi Unggulan + Elite Author Badge": "14 Days Author Pro + Featured Recommendation Slot + Elite Author Badge",
	"7 Hari Author Pro + Podium Author Badge":                       "7 Days Author Pro + Podium Author Badge",
	"Top 10 Author Badge":                                           "Top 10 Author Badge",

	// Author Pro Packages & QRIS Info
	"Author Pro 1 Bulan":                                            "Author Pro 1 Month",
	"Author Pro 3 Bulan":                                            "Author Pro 3 Months",
	"Author Pro 1 Tahun":                                            "Author Pro 1 Year",
	"Author Pro Lifetime (Selamanya)":                               "Author Pro Lifetime",
	"HEMAT 15%":                                                     "SAVE 15%",
	"HEMAT 36%":                                                     "SAVE 36%",
	"LIFETIME • SEKALI BAYAR SELAMANYA":                             "LIFETIME • ONE-TIME PAYMENT FOREVER",
	"Scan QRIS Dinamis melalui m-Banking atau e-Wallet (nominal harga paket otomatis muncul saat di-scan), lalu unggah foto bukti transfer di aplikasi untuk diverifikasi admin.": "Scan the dynamic QRIS code using your mobile banking or e-wallet app (the package amount is pre-filled automatically), then upload your transfer receipt screenshot in the app for admin verification.",

	// Profile Banner Unlock & Validation Messages
	"Banner profil Reader terbuka mulai Level 5. Kumpulkan XP dengan membaca dan menyelesaikan misi.": "Reader profile banner unlocks at Level 5. Earn XP by reading and completing missions.",
	"Banner profil Author tersedia mulai tier Silver atau dengan langganan Author Pro.":               "Author profile banner unlocks at Silver tier or with an active Author Pro subscription.",
	"Profil Author belum aktif pada akun ini.":                                                        "Author profile is not active on this account.",
	"profile_role harus 'reader' atau 'author'":                                                       "profile_role must be 'reader' or 'author'",
}

// enToId maps English default messages to clean Indonesian equivalents when Accept-Language: id is requested.
var enToId = map[string]string{
	// Generic HTTP & Auth
	"Unauthorized":                                "Tidak terautentikasi. Silakan masuk terlebih dahulu.",
	"Forbidden - you don't have permission":       "Kamu tidak punya izin untuk melakukan tindakan ini.",
	"Resource not found":                          "Data tidak ditemukan.",
	"Internal server error":                       "Terjadi kesalahan pada server.",
	"Validation failed":                           "Validasi gagal.",
	"Missing or invalid Authorization header":     "Header Authorization tidak ada atau tidak valid.",
	"Invalid or expired token":                    "Token tidak valid atau sudah kedaluwarsa.",
	"This endpoint is for readers only":           "Endpoint ini khusus untuk akun Reader.",
	"This endpoint is for authors only":           "Endpoint ini khusus untuk akun Author.",
	"This endpoint is for admins only":            "Endpoint ini khusus untuk akun Admin.",
	"Access denied":                               "Akses ditolak.",

	// Common Controller Success / Error Messages
	"Registration successful":                     "Pendaftaran berhasil",
	"Login successful":                            "Berhasil masuk",
	"Token refreshed":                             "Token diperbarui",
	"Logged out successfully":                     "Berhasil keluar",
	"All sessions terminated":                     "Seluruh sesi diakhiri",
	"Role switched":                               "Peran berhasil diganti",
	"role must be 'reader' or 'author'":           "Peran harus 'reader' atau 'author'",
	"Profile fetched":                             "Profil berhasil dimuat",
	"Profile updated":                             "Profil berhasil diperbarui",
	"User fetched":                                "Data pengguna berhasil dimuat",
	"Wallet fetched":                              "Dompet berhasil dimuat",
	"Banner uploaded":                             "Banner berhasil diunggah",
	"Banner deleted":                              "Banner berhasil dihapus",
	"Series fetched":                              "Seri berhasil dimuat",
	"Series created":                              "Seri berhasil dibuat",
	"Series updated":                              "Seri berhasil diperbarui",
	"Series published":                            "Seri berhasil diterbitkan",
	"Series deleted":                              "Seri berhasil dihapus",
	"Episodes fetched":                            "Episode berhasil dimuat",
	"Episode fetched":                             "Episode berhasil dimuat",
	"Episode created":                             "Episode berhasil dibuat",
	"Episode updated":                             "Episode berhasil diperbarui",
	"Episode published":                           "Episode berhasil diterbitkan",
	"Episode deleted":                             "Episode berhasil dihapus",
	"Episode unlocked":                            "Episode berhasil dibuka",
	"Unlocked episodes fetched":                   "Daftar episode terbuka berhasil dimuat",
	"Genres fetched":                              "Genre berhasil dimuat",
	"Author profile fetched":                      "Profil author berhasil dimuat",
	"Reader profile fetched":                      "Profil reader berhasil dimuat",
	"Search results":                              "Hasil pencarian",
	"FYP fetched":                                 "Beranda berhasil dimuat",
	"Suggestions fetched":                         "Saran pencarian berhasil dimuat",
	"Search history fetched":                      "Riwayat pencarian berhasil dimuat",
	"Search history cleared":                      "Riwayat pencarian berhasil dihapus",
	"Progress saved":                              "Progres baca tersimpan",
	"Passcode checked":                            "Passcode berhasil diperiksa",
	"History fetched":                             "Riwayat baca berhasil dimuat",
	"Followed successfully":                       "Berhasil mengikuti",
	"Unfollowed successfully":                     "Berhenti mengikuti",
	"Follow toggled":                              "Status ikuti diperbarui",
	"Follow status fetched":                       "Status ikuti berhasil dimuat",
	"Followers fetched":                           "Daftar pengikut berhasil dimuat",
	"Follower removed":                            "Pengikut berhasil dihapus",
	"Following fetched":                           "Daftar yang diikuti berhasil dimuat",
	"Bookmarked successfully":                     "Berhasil disimpan ke bookmark",
	"Bookmark removed":                            "Bookmark berhasil dihapus",
	"Bookmarks fetched":                           "Daftar bookmark berhasil dimuat",
	"Bookmark toggled":                            "Status bookmark diperbarui",
	"Bookmark status fetched":                     "Status bookmark berhasil dimuat",
	"Series liked":                                "Seri disukai",
	"Like toggled":                                "Status suka diperbarui",
	"Comments fetched":                            "Komentar berhasil dimuat",
	"Comment posted":                              "Komentar berhasil dikirim",
	"Comment deleted":                             "Komentar berhasil dihapus",
	"Comment like toggled":                        "Status suka komentar diperbarui",
	"Reports fetched":                             "Laporan berhasil dimuat",
	"Report deleted":                              "Laporan berhasil dihapus",
	"Notifications fetched":                       "Notifikasi berhasil dimuat",
	"Unread count fetched":                        "Jumlah notifikasi belum dibaca berhasil dimuat",
	"Notification marked as read":                 "Notifikasi ditandai sudah dibaca",
	"All notifications marked as read":            "Semua notifikasi ditandai sudah dibaca",
	"Preferences fetched":                         "Pengaturan notifikasi berhasil dimuat",
	"Preferences updated":                         "Pengaturan notifikasi berhasil diperbarui",
	"Notifications cleaned up":                    "Notifikasi berhasil dibersihkan",
	"Collections fetched":                         "Koleksi berhasil dimuat",
	"Collection created":                          "Koleksi berhasil dibuat",
	"Collection fetched":                          "Koleksi berhasil dimuat",
	"Collection deleted":                          "Koleksi berhasil dihapus",
	"Series added to collection":                  "Seri ditambahkan ke koleksi",
	"Series removed from collection":              "Seri dihapus dari koleksi",
	"Devices fetched":                             "Daftar perangkat berhasil dimuat",
	"Transactions fetched":                        "Transaksi berhasil dimuat",
	"Top-up created":                              "Pesanan top-up berhasil dibuat",
	"Top-up status fetched":                       "Status top-up berhasil dimuat",
	"Top-up history fetched":                      "Riwayat top-up berhasil dimuat",
	"Topup packages fetched":                      "Paket top-up berhasil dimuat",
	"Withdrawal requested":                        "Permintaan penarikan berhasil dikirim",
	"Withdrawals fetched":                         "Daftar penarikan berhasil dimuat",
	"Daily status fetched":                        "Status harian berhasil dimuat",
	"Daily reward claimed":                        "Hadiah harian berhasil diklaim",
	"Tip sent successfully":                       "Tip berhasil dikirim",
	"XP fetched":                                  "XP berhasil dimuat",
	"Missions fetched":                            "Misi berhasil dimuat",
	"Reward claimed":                              "Hadiah berhasil diklaim",
	"All missions claimed":                        "Semua misi berhasil diklaim",
	"Badges fetched":                              "Badge berhasil dimuat",
	"My badges fetched":                           "Badge saya berhasil dimuat",
	"Leaderboard fetched":                         "Papan peringkat berhasil dimuat",
	"Active season fetched":                       "Musim aktif berhasil dimuat",
	"Leaderboard overview fetched":                "Ringkasan papan peringkat berhasil dimuat",
	"Top supporters fetched":                      "Pendukung teratas berhasil dimuat",
	"Top authors fetched":                         "Author teratas berhasil dimuat",
	"Season rewards catalog fetched":              "Katalog hadiah musim berhasil dimuat",
	"Tier progress fetched":                       "Progres tier berhasil dimuat",
	"Dashboard fetched":                           "Dasbor berhasil dimuat",
	"Series counts fetched":                       "Jumlah seri berhasil dimuat",
	"Analytics overview fetched":                  "Ringkasan analitik berhasil dimuat",
	"Analytics trend fetched":                     "Tren analitik berhasil dimuat",
	"Top series fetched":                          "Seri teratas berhasil dimuat",
	"Top episodes fetched":                        "Episode teratas berhasil dimuat",
	"Analytics exported":                          "Analitik berhasil diekspor",
	"Author Pro status fetched":                   "Status Author Pro berhasil dimuat",

	// Short error literals in services/controllers
	"invalid user id":                             "ID pengguna tidak valid.",
	"invalid author id":                           "ID author tidak valid.",
	"invalid follower id":                         "ID pengikut tidak valid.",
	"invalid series id":                           "ID seri tidak valid.",
	"invalid episode id":                          "ID episode tidak valid.",
	"invalid comment id":                          "ID komentar tidak valid.",
	"invalid report id":                           "ID laporan tidak valid.",
	"invalid notification id":                     "ID notifikasi tidak valid.",
	"invalid collection id":                       "ID koleksi tidak valid.",
	"invalid mission id":                          "ID misi tidak valid.",
	"invalid season id":                           "ID musim tidak valid.",
	"invalid page id":                             "ID halaman tidak valid.",
	"invalid panel id":                            "ID panel tidak valid.",
	"invalid asset id":                            "ID aset tidak valid.",
	"invalid charKey":                             "Kunci karakter tidak valid.",
	"invalid payload":                             "Data permintaan tidak valid.",
	"author not found":                            "Author tidak ditemukan.",
	"user not found":                              "Pengguna tidak ditemukan.",
	"report not found":                            "Laporan tidak ditemukan.",
	"cannot follow yourself":                      "Tidak bisa mengikuti akun sendiri.",
	"cannot remove yourself":                      "Tidak bisa menghapus akun sendiri.",
	"cannot reply to a reply":                     "Tidak bisa membalas komentar balasan.",
	"invalid like target":                         "Target suka tidak valid.",
	"mission not completed yet":                   "Misi belum selesai.",
	"invalid refresh token":                       "Token refresh tidak valid.",
	"invalid token type":                          "Tipe token tidak valid.",
	"refresh token not found or already used":     "Token refresh tidak ditemukan atau sudah digunakan.",
	"refresh token expired":                       "Token refresh sudah kedaluwarsa.",
	"user is suspended":                           "Akun ini sedang dinonaktifkan.",

	// English-seeded Badges, Season Categories, Rewards & Ledger Entries -> Indonesian
	"Unlock episode":                              "Buka episode",
	"Episode sale royalty":                        "Royalti penjualan episode",
	"Season Champion":                             "Juara Musim",
	"Author of the Season":                        "Kreator Terbaik Musim Ini",
	"Elite Author":                                "Kreator Elit",
	"Podium Author":                               "Kreator Podium",
	"Top 10 Author":                               "Kreator Top 10",
	"Emperor Supporter":                           "Supporter Kaisar",
	"Royal Supporter":                             "Supporter Bangsawan",
	"Top Supporter":                               "Supporter Teratas",
	"Top Reader XP":                               "Reader XP Teratas",
	"Top Author":                                  "Kreator Teratas",
	"Top 10 Author Badge":                         "Badge Kreator Top 10",
	"Emperor Supporter Rare Badge + Imperial Violet Nameplate + Pinned Supporter Spotlight": "Badge Langka Supporter Kaisar + Plat Nama Imperial Violet + Sorotan Supporter Tersemat",
	"Royal Supporter Rare Badge + Royal Diamond Nameplate":                                  "Badge Langka Supporter Bangsawan + Plat Nama Royal Diamond",
	"Top Supporter Rare Badge":                                                              "Badge Langka Supporter Teratas",
}
