package modernau

import (
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/url"
	"strings"
	"unicode/utf8"

	"aureader/backend/errorhandler"
	"aureader/backend/pkg/media"
)

var nestedMediaRefKeys = map[string]bool{
	"url":           true,
	"image":         true,
	"image_url":     true,
	"photo":         true,
	"avatar":        true,
	"avatar_url":    true,
	"audio_url":     true,
	"video_url":     true,
	"playlist_url":  true,
	"wallpaper_url": true,
	"media_url":     true,
}

func validateNestedMediaValue(v any) error {
	switch val := v.(type) {
	case map[string]any:
		for k, item := range val {
			if nestedMediaRefKeys[strings.ToLower(strings.TrimSpace(k))] {
				switch s := item.(type) {
				case string:
					if err := validateModernMediaRef(s); err != nil {
						return err
					}
				case []any:
					for _, elem := range s {
						if strElem, ok := elem.(string); ok {
							if err := validateModernMediaRef(strElem); err != nil {
								return err
							}
						}
					}
				}
			}
			if err := validateNestedMediaValue(item); err != nil {
				return err
			}
		}
	case []any:
		for _, elem := range val {
			if err := validateNestedMediaValue(elem); err != nil {
				return err
			}
		}
	case []map[string]any:
		for _, elem := range val {
			if err := validateNestedMediaValue(elem); err != nil {
				return err
			}
		}
	}
	return nil
}

// Validate memeriksa BENTUK dokumen AU Modern dan mengembalikan pesan berbahasa
// Indonesia yang bisa dipahami penulis novel saat dokumen tidak sah.
//
// Validator ini sengaja TIDAK menegakkan kuota akun (jumlah checkpoint, jumlah
// adegan, audio kustom). Batas tersebut milik validateModernQuota di lapisan
// layanan supaya aturannya hanya hidup di satu tempat.
//
// Dokumen kosong selalu sah: artinya cerita belum diisi, bukan rusak. Fungsi
// ini mengembalikan error PERTAMA yang ditemukan, bukan mengumpulkan semuanya,
// supaya penulis langsung tahu apa yang harus diperbaiki.
func Validate(raw string, kind string) error {
	return validate(raw, kind, false)
}

// ValidatePublishScript checks canonical flow content in addition to the
// normal shape checks. Checkpoint-based stories keep their legacy rules.
func ValidatePublishScript(raw string) error {
	return validate(raw, KindScript, true)
}

func validate(raw string, kind string, forPublish bool) error {
	if strings.TrimSpace(raw) == "" {
		return nil
	}
	var rawObject map[string]any
	if json.Unmarshal([]byte(raw), &rawObject) != nil || rawObject == nil {
		if kind == KindPhone {
			return errorhandler.NewValidation("Konfigurasi ponsel bukan format yang dikenali.")
		}
		return errorhandler.NewValidation("Naskah episode bukan format yang dikenali.")
	}
	if err := validateNestedMediaValue(rawObject); err != nil {
		return err
	}
	raw = validationView(raw, kind)
	switch kind {
	case KindPhone:
		return validatePhone(raw)
	case KindScript:
		return validateScript(raw, forPublish)
	default:
		// Jenis tak dikenal bukan urusan validator bentuk; biarkan pemanggil
		// yang memutuskan. Dokumen dianggap belum perlu diperiksa.
		return nil
	}
}

func validatePhoneAssets(doc *PhoneDoc) error {
	if doc.Meta != nil {
		if utf8.RuneCountInString(doc.Meta.Title) > 120 {
			return errorhandler.NewValidation("Judul cerita melebihi batas maksimum 120 karakter.")
		}
		if utf8.RuneCountInString(doc.Meta.City) > 2000 {
			return errorhandler.NewValidation("Nama kota cerita melebihi batas maksimum.")
		}
		if utf8.RuneCountInString(doc.Meta.Description) > 10000 {
			return errorhandler.NewValidation("Deskripsi cerita melebihi batas maksimum 10000 karakter.")
		}
	}
	if doc.Characters != nil {
		if doc.Characters.Owner != nil {
			if err := validateModernMediaRef(doc.Characters.Owner.Avatar); err != nil {
				return err
			}
		}
		if doc.Characters.Companion != nil {
			if err := validateModernMediaRef(doc.Characters.Companion.Avatar); err != nil {
				return err
			}
		}
		if len(doc.Characters.People) > 100 {
			return errorhandler.NewValidation("Jumlah tokoh melebihi batas maksimum.")
		}
		for _, p := range doc.Characters.People {
			if err := validateModernMediaRef(p.Avatar); err != nil {
				return err
			}
		}
	}
	if doc.Apps != nil {
		if doc.Apps.Chat != nil {
			for _, label := range doc.Apps.Chat.MediaLabels {
				if err := validateModernMediaRef(label); err != nil {
					return err
				}
			}
		}
		if doc.Apps.Instagram != nil {
			if err := validateModernMediaRef(doc.Apps.Instagram.Avatar); err != nil {
				return err
			}
			if err := validateNestedMediaValue(doc.Apps.Instagram.Posts); err != nil {
				return err
			}
			if err := validateNestedMediaValue(doc.Apps.Instagram.Reels); err != nil {
				return err
			}
			if err := validateNestedMediaValue(doc.Apps.Instagram.Stories); err != nil {
				return err
			}
		}
		if doc.Apps.Social != nil {
			if err := validateNestedMediaValue(doc.Apps.Social.Posts); err != nil {
				return err
			}
			if err := validateNestedMediaValue(doc.Apps.Social.Profiles); err != nil {
				return err
			}
			if err := validateNestedMediaValue(doc.Apps.Social.Messages); err != nil {
				return err
			}
			if err := validateNestedMediaValue(doc.Apps.Social.LinkedPosts); err != nil {
				return err
			}
		}
		if doc.Apps.Photos != nil {
			if err := validateNestedMediaValue(doc.Apps.Photos.Sections); err != nil {
				return err
			}
			if err := validateNestedMediaValue(doc.Apps.Photos.SavedStory); err != nil {
				return err
			}
		}
		if doc.Apps.Camera != nil {
			if err := validateModernMediaRef(doc.Apps.Camera.Photo); err != nil {
				return err
			}
			if err := validateModernMediaRef(doc.Apps.Camera.VideoAsset); err != nil {
				return err
			}
		}
		if doc.Apps.Music != nil {
			if err := validateModernMediaRef(doc.Apps.Music.PlaylistURL); err != nil {
				return err
			}
			if err := validateNestedMediaValue(doc.Apps.Music.Tracks); err != nil {
				return err
			}
		}
		if doc.Apps.Browser != nil {
			if err := validateNestedMediaValue(doc.Apps.Browser.Articles); err != nil {
				return err
			}
		}
	}
	return nil
}

func describeUnmarshalError(err error, kind string) error {
	var ute *json.UnmarshalTypeError
	if errors.As(err, &ute) && strings.TrimSpace(ute.Field) != "" {
		fieldPath := strings.TrimSpace(ute.Field)
		docLabel := "konfigurasi ponsel"
		if kind == KindScript {
			docLabel = "naskah episode"
		}
		details := map[string]any{"field": kind + "." + fieldPath}
		switch fieldPath {
		case "device.home_screen":
			return errorhandler.NewValidationWithDetails("Bagian layar utama ponsel (home_screen) harus berupa objek berisi daftar aplikasi, dock, atau widget.", details)
		case "device.start_minute":
			return errorhandler.NewValidationWithDetails("Jam mulai ponsel (start_minute) harus berupa angka menit antara 0 dan 1439.", details)
		case "device.owner":
			return errorhandler.NewValidationWithDetails("Nama pemilik ponsel (device.owner) harus berupa teks.", details)
		case "device.wallpapers":
			return errorhandler.NewValidationWithDetails("Daftar wallpaper ponsel (device.wallpapers) harus berupa daftar teks tautan gambar.", details)
		case "characters", "characters.owner", "characters.companion", "characters.people":
			return errorhandler.NewValidationWithDetails(fmt.Sprintf("Bagian tokoh (%s) pada %s tidak sesuai format yang dikenali.", fieldPath, docLabel), details)
		default:
			return errorhandler.NewValidationWithDetails(fmt.Sprintf("Bagian %s pada %s tidak sesuai format yang dikenali.", fieldPath, docLabel), details)
		}
	}
	if kind == KindPhone {
		return errorhandler.NewValidation("Konfigurasi ponsel bukan format yang dikenali.")
	}
	return errorhandler.NewValidation("Naskah episode bukan format yang dikenali.")
}

// validatePhone memeriksa dokumen konfigurasi ponsel (KindPhone).
func validatePhone(raw string) error {
	var doc PhoneDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return describeUnmarshalError(err, KindPhone)
	}
	if err := validatePhoneAssets(&doc); err != nil {
		return err
	}
	if doc.Device == nil {
		return nil
	}
	d := doc.Device
	if utf8.RuneCountInString(d.Name) > 100 {
		return errorhandler.NewValidation("Nama ponsel melebihi batas maksimum 100 karakter.")
	}
	if utf8.RuneCountInString(d.Owner) > 100 {
		return errorhandler.NewValidation("Nama pemilik ponsel melebihi batas maksimum 100 karakter.")
	}

	if err := validatePasscode(d.Passcode); err != nil {
		return err
	}
	if d.StartMinute < 0 || d.StartMinute > 1439 {
		return errorhandler.NewValidation("Jam mulai cerita harus antara 00:00 dan 23:59.")
	}
	if err := validateEnum(d.Frame, []string{"iphone", "android"}, "Jenis bingkai ponsel tidak dikenal."); err != nil {
		return err
	}
	if err := validateEnum(d.Appearance, []string{"light", "dark"}, "Tema ponsel tidak dikenal."); err != nil {
		return err
	}
	if err := validateEnum(d.ChatApp, []string{"whatsapp", "line", "kakao", "imessage"}, "Aplikasi chat belum didukung."); err != nil {
		return err
	}
	if err := validateEnum(d.SecondaryChatApp, []string{"whatsapp", "line", "kakao", "imessage"}, "Aplikasi chat kedua belum didukung."); err != nil {
		return err
	}
	if err := validateHomeScreen(d.HomeScreen); err != nil {
		return err
	}
	for _, wp := range d.Wallpapers {
		if err := validateModernMediaRef(wp); err != nil {
			return err
		}
	}
	if doc.Apps != nil && doc.Apps.Weather != nil {
		w := doc.Apps.Weather
		if w.Temperature != 0 && (w.Temperature < -50 || w.Temperature > 60) {
			return errorhandler.NewValidation("Suhu cuaca di luar rentang yang wajar.")
		}
		if w.Humidity < 0 || w.Humidity > 100 {
			return errorhandler.NewValidation("Kelembapan cuaca harus antara 0 dan 100.")
		}
	}
	return nil
}

// validatePasscode memeriksa kode buka ponsel bila diisi. Kode buka kosong
// berarti ponsel terbuka, jadi sah. Kode buka hanya boleh angka 4 sampai 8.
func validatePasscode(passcode string) error {
	if passcode == "" {
		return nil
	}
	if len(passcode) < 4 || len(passcode) > 8 {
		return errorhandler.NewValidation("Kode buka harus 4 sampai 8 digit.")
	}
	for i := 0; i < len(passcode); i++ {
		if passcode[i] < '0' || passcode[i] > '9' {
			return errorhandler.NewValidation("Kode buka hanya boleh berisi angka.")
		}
	}
	return nil
}

// validateEnum memastikan nilai yang diisi (bila tidak kosong) termasuk daftar
// yang didukung. Nilai kosong selalu sah karena field opsional.
func validateEnum(value string, allowed []string, message string) error {
	v := strings.TrimSpace(value)
	if v == "" {
		return nil
	}
	for _, ok := range allowed {
		if v == ok {
			return nil
		}
	}
	return errorhandler.NewValidation(message)
}

// validateHomeScreen memeriksa setiap id aplikasi di layar utama, dock, widget,
// dan daftar tersembunyi sudah dikenal studio.
func validateHomeScreen(hs *HomeScreen) error {
	if hs == nil {
		return nil
	}
	if len(hs.Apps) > 12 {
		return errorhandler.NewValidation("Jumlah aplikasi di layar utama melebihi batas maksimum 12.")
	}
	if len(hs.Dock) > 4 {
		return errorhandler.NewValidation("Jumlah aplikasi di bilah bawah melebihi batas maksimum 4.")
	}
	for _, group := range [][]string{hs.Apps, hs.Dock, hs.Widgets, hs.Hidden} {
		for _, id := range group {
			if _, ok := KnownApps[id]; !ok {
				return errorhandler.NewValidation(fmt.Sprintf("Aplikasi %q belum didukung di layar utama.", id))
			}
		}
	}
	return nil
}

// validateScript memeriksa dokumen naskah episode (KindScript).
func validateScript(raw string, forPublish bool) error {
	var doc ScriptDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return describeUnmarshalError(err, KindScript)
	}

	if err := validateNestedMediaValue(doc.InstagramPosts); err != nil {
		return err
	}
	if err := validateNestedMediaValue(doc.XPosts); err != nil {
		return err
	}
	if err := validateNestedMediaValue(doc.Photos); err != nil {
		return err
	}

	if err := validateCheckpoints(doc.Checkpoints); err != nil {
		return err
	}

	// Dokumen lama mungkin hanya memakai checkpoint, jadi tidak ada flow yang
	// perlu diperiksa.
	if doc.Flow == nil || len(doc.Flow.Scenes) == 0 {
		return nil
	}
	return validateFlow(doc.Flow, forPublish)
}

func validateModernMediaRef(raw string) error {
	value := strings.TrimSpace(raw)
	if strings.HasPrefix(strings.ToLower(value), "http:") {
		return errorhandler.NewValidation("Gunakan tautan HTTPS agar media cerita dapat dibuka dengan aman.")
	}
	if strings.HasPrefix(strings.ToLower(value), "https:") {
		u, err := url.Parse(value)
		if err != nil || u.User != nil {
			return errorhandler.NewValidation("Tautan media tidak valid.")
		}
		host := strings.ToLower(strings.TrimSuffix(u.Hostname(), "."))
		ip := net.ParseIP(host)
		if host == "localhost" || strings.HasSuffix(host, ".localhost") || strings.HasSuffix(host, ".local") ||
			(ip != nil && (ip.IsPrivate() || ip.IsLoopback() || ip.IsUnspecified() || ip.IsLinkLocalUnicast() || ip.IsLinkLocalMulticast())) {
			return errorhandler.NewValidation("Gunakan tautan media publik, bukan alamat jaringan internal.")
		}
		if host == "altverse.web.id" || host == "admin.altverse.web.id" || host == "api.altverse.web.id" {
			if host != "api.altverse.web.id" || !strings.HasPrefix(u.Path, "/api/v1/images/") {
				return errorhandler.NewValidation("Tautan halaman Altverse bukan media cerita. Unggah media atau gunakan URL media langsung.")
			}
		}
	}
	if err := media.ValidateSafeMediaRef(raw); err != nil {
		return errorhandler.NewValidation("Tautan atau aset media tidak diizinkan.")
	}
	return nil
}

func validateSceneMedia(sc Scene) error {
	if err := validateModernMediaRef(sc.Photo); err != nil {
		return err
	}
	if err := validateModernMediaRef(sc.Avatar); err != nil {
		return err
	}
	if err := validateModernMediaRef(sc.AudioURL); err != nil {
		return err
	}
	if err := validateModernMediaRef(sc.ImageURL); err != nil {
		return err
	}
	return nil
}

// validateCheckpoints memeriksa jalur lama yang masih dipakai cerita terbitan.
func validateCheckpoints(checkpoints []Checkpoint) error {
	if len(checkpoints) > 100 {
		return errorhandler.NewValidation("Jumlah bagian cerita melebihi batas maksimum.")
	}
	seen := map[int]bool{}
	for i, cp := range checkpoints {
		if cp.ID <= 0 {
			return errorhandler.NewValidation(fmt.Sprintf("Checkpoint urutan ke-%d (field id) harus punya nomor lebih dari 0.", i+1))
		}
		if utf8.RuneCountInString(cp.Title) > 200 {
			return errorhandler.NewValidation("Judul bagian cerita melebihi batas maksimum 200 karakter.")
		}
		if seen[cp.ID] {
			return errorhandler.NewValidation(fmt.Sprintf("Nomor checkpoint %d dipakai dua kali.", cp.ID))
		}
		seen[cp.ID] = true
		if len(cp.Scenes) > 500 {
			return errorhandler.NewValidation("Jumlah adegan melebihi batas maksimum.")
		}
		for _, sc := range cp.Scenes {
			if utf8.RuneCountInString(sc.Title) > 200 {
				return errorhandler.NewValidation("Judul adegan melebihi batas maksimum 200 karakter.")
			}
			if !IsKnownSceneType(sc.Type) {
				return errorhandler.NewValidation(fmt.Sprintf("Jenis adegan %q belum didukung.", sc.Type))
			}
			if err := validateSceneMedia(sc); err != nil {
				return err
			}
		}
	}
	return nil
}

// validateFlow memeriksa mesin alur baru: id unik, tipe dikenal, pembuka ada,
// dan semua rujukan tujuan menunjuk adegan yang benar-benar ada. Adegan ending
// tidak butuh tujuan maupun pilihan karena ia menutup cerita.
func validateFlow(flow *Flow, forPublish bool) error {
	if len(flow.Scenes) > 500 {
		return errorhandler.NewValidation("Jumlah adegan melebihi batas maksimum.")
	}
	ids := map[string]bool{}
	sceneIDs := map[string]bool{}
	for id := range flow.Endings {
		if !forPublish || strings.TrimSpace(id) != "" {
			ids[id] = true
		}
	}
	for _, sc := range flow.Scenes {
		if strings.TrimSpace(sc.ID) == "" {
			return errorhandler.NewValidation("Setiap adegan harus punya id.")
		}
		if utf8.RuneCountInString(sc.Title) > 200 {
			return errorhandler.NewValidation("Judul adegan melebihi batas maksimum 200 karakter.")
		}
		if ids[sc.ID] {
			return errorhandler.NewValidation(fmt.Sprintf("Id adegan %q dipakai dua kali.", sc.ID))
		}
		ids[sc.ID] = true
		sceneIDs[sc.ID] = true
	}
	for _, sc := range flow.Scenes {
		if !IsKnownSceneType(sc.Type) {
			return errorhandler.NewValidation(fmt.Sprintf("Jenis adegan %q belum didukung.", sc.Type))
		}
		if err := validateSceneMedia(sc); err != nil {
			return err
		}
	}

	start := defaultStr(flow.Start, flow.Scenes[0].ID)
	if !ids[start] || forPublish && !sceneIDs[start] {
		return errorhandler.NewValidation(fmt.Sprintf("Adegan pembuka %q tidak ditemukan.", start))
	}

	for i, sc := range flow.Scenes {
		if next := strings.TrimSpace(sc.Next); next != "" && !ids[next] {
			return errorhandler.NewValidation(fmt.Sprintf("Adegan %q mengarah ke %q yang tidak ada.", sc.ID, next))
		}
		sceneType := CanonicalSceneType(sc.Type)
		if forPublish {
			if err := validateSceneContent(sc, sceneType, i); err != nil {
				return err
			}
		}
		if sceneType != SceneChoice && !(forPublish && sceneType == SceneReplyChoices) && len(sc.Choices) == 0 {
			continue
		}
		if len(sc.Choices) == 0 {
			return errorhandler.NewValidation(fmt.Sprintf("Adegan pilihan %q harus punya minimal satu pilihan.", sc.ID))
		}
		for _, ch := range sc.Choices {
			if strings.TrimSpace(ch.Text) == "" {
				return errorhandler.NewValidation(fmt.Sprintf("Pilihan di adegan %q tidak boleh kosong.", sc.ID))
			}
			if !ids[ch.To] {
				return errorhandler.NewValidation(fmt.Sprintf("Pilihan %q di adegan %q mengarah ke adegan yang tidak ada.", ch.Text, sc.ID))
			}
		}
	}
	return nil
}

func validateSceneContent(scene Scene, sceneType string, index int) error {
	nonblank := func(values ...string) bool {
		for _, value := range values {
			if strings.TrimSpace(value) != "" {
				return true
			}
		}
		return false
	}
	hasMessages := func() bool {
		for _, message := range scene.Messages {
			if nonblank(message.Text, message.MediaURL) {
				return true
			}
		}
		return false
	}
	name := defaultStr(strings.TrimSpace(scene.Title), fmt.Sprintf("Adegan %d", index+1))
	switch sceneType {
	case SceneChat:
		if !nonblank(scene.Text, scene.Dialogue, scene.Content) && !hasMessages() {
			return errorhandler.NewValidation(name + " masih kosong. Tambahkan minimal satu pesan.")
		}
	case SceneCall, SceneIncomingCall, SceneFaceTime:
		if !nonblank(scene.Transcript, scene.Text, scene.Dialogue, scene.Content, scene.AudioURL, scene.VideoURL) && !hasMessages() {
			return errorhandler.NewValidation(name + " belum berisi dialog panggilan. Tulis transkrip atau tambahkan media panggilan.")
		}
	case ScenePhoto, SceneImage, SceneSendPhoto:
		if !nonblank(scene.Photo, scene.ImageURL) {
			return errorhandler.NewValidation(name + " membutuhkan foto. Unggah atau pilih gambar sebelum menerbitkan.")
		}
	}
	return nil
}
