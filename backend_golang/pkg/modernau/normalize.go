package modernau

// Normalizer adalah jembatan kompatibilitas satu-satunya antara dokumen AU
// Modern versi lama (flat, v1) dan skema bersarang (v2). Jalur author memanggil
// ini saat menyimpan supaya dokumen lama naik versi tanpa migrasi manual.
//
// Aturan penting:
//   - Input kosong menghasilkan dokumen v2 minimal tanpa error.
//   - Dokumen yang sudah v2 dikembalikan apa adanya, byte demi byte.
//   - Input yang bukan objek JSON ditolak sebagai validation error (HTTP 422).
//   - Normalisasi harus idempotent dan tidak pernah panic.

import (
	"encoding/json"
	"strings"

	"aureader/backend/errorhandler"
)

// Pesan error dipakai UI apa adanya, jadi sengaja berbahasa Indonesia dan
// tidak menyebut detail teknis.
const (
	errDocUnknownFormat = "Dokumen AU Modern bukan format yang dikenali."
	errDocUnknownKind   = "Jenis dokumen AU Modern tidak dikenal."
)

// NormalizeToV2 menaikkan dokumen AU Modern versi lama ke formatVersion 2.
// kind harus KindPhone atau KindScript; nilai lain ditolak.
func NormalizeToV2(raw string, kind string) (string, error) {
	if kind != KindPhone && kind != KindScript {
		return "", errorhandler.NewValidation(errDocUnknownKind)
	}

	if strings.TrimSpace(raw) == "" {
		return normMinimalDoc(kind)
	}

	var source map[string]any
	if err := json.Unmarshal([]byte(raw), &source); err != nil || source == nil {
		// Unmarshal ke map gagal untuk array, angka, string, dan null, jadi
		// pemeriksaan ini sekaligus menolak "bukan dokumen".
		return "", errorhandler.NewValidation(errDocUnknownFormat)
	}

	// Sudah v2: jangan disentuh supaya field baru dari penulis tidak hilang
	// dan normalisasi tetap idempotent.
	if toInt(source["format_version"]) == CurrentFormatVersion {
		return raw, nil
	}

	if kind == KindPhone {
		normalized, err := normMarshalPhone(normBuildPhone(source))
		return mergeLegacyDocument(raw, normalized, err)
	}
	normalized, err := normMarshalScript(normBuildScript(source))
	return mergeLegacyDocument(raw, normalized, err)
}

// normMinimalDoc menghasilkan dokumen kosong yang tetap sah untuk kind terkait.
func normMinimalDoc(kind string) (string, error) {
	if kind == KindPhone {
		return normMarshalPhone(PhoneDoc{FormatVersion: CurrentFormatVersion})
	}
	return normMarshalScript(ScriptDoc{FormatVersion: CurrentFormatVersion})
}

func normMarshalPhone(doc PhoneDoc) (string, error) {
	doc.FormatVersion = CurrentFormatVersion
	b, err := json.Marshal(doc)
	if err != nil {
		return "", errorhandler.NewValidation(errDocUnknownFormat)
	}
	return string(b), nil
}

func normMarshalScript(doc ScriptDoc) (string, error) {
	doc.FormatVersion = CurrentFormatVersion
	b, err := json.Marshal(doc)
	if err != nil {
		return "", errorhandler.NewValidation(errDocUnknownFormat)
	}
	return string(b), nil
}

// --- Dokumen ponsel ---

func normBuildPhone(source map[string]any) PhoneDoc {
	doc := PhoneDoc{
		FormatVersion: CurrentFormatVersion,
		Revision:      toInt(source["revision"]),
		Meta:          normBuildMeta(source["meta"]),
		Device:        normBuildDevice(source),
		Characters:    normBuildCharacters(source["characters"]),
		Apps:          normBuildApps(source),
	}
	return doc
}

func normBuildMeta(v any) *Meta {
	m := normAsMap(v)
	if m == nil {
		return nil
	}
	var meta Meta
	if !normDecodeInto(m, &meta) {
		return nil
	}
	return &meta
}

// normBuildDevice menggabungkan bentuk bersarang (bila ada, untuk dokumen yang
// setengah termigrasi) dengan flat key v1. Flat key menang karena itulah yang
// ditulis studio lama.
func normBuildDevice(source map[string]any) *Device {
	var d Device
	populated := false

	if nested := normAsMap(source["device"]); nested != nil {
		if normDecodeInto(nested, &d) {
			populated = true
		}
	}

	if _, ok := source["story_clock"]; ok {
		d.StartMinute = ClockToMinute(str(source["story_clock"]))
		populated = true
	}
	for key, target := range map[string]*string{
		"story_date":         &d.StartDate,
		"phone_owner":        &d.Owner,
		"city":               &d.City,
		"weather_temp":       &d.WeatherTemp,
		"weather_cond":       &d.WeatherCond,
		"passcode":           &d.Passcode,
		"passcode_clue":      &d.PasscodeClue,
		"appearance":         &d.Appearance,
		"chat_app":           &d.ChatApp,
		"secondary_chat_app": &d.SecondaryChatApp,
		"device_name":        &d.Name,
		"page_title":         &d.PageTitle,
	} {
		if s := str(source[key]); s != "" {
			*target = s
			populated = true
		}
	}
	if d.SecondaryChatApp == "none" {
		d.SecondaryChatApp = ""
	}
	if _, ok := source["allow_reader_name"]; ok {
		d.AllowReaderName = toBool(source["allow_reader_name"])
		populated = true
	}

	// passcode_hint adalah alias lama untuk passcode_clue. Field kanonik tetap
	// passcode_clue; alias hanya dipakai bila clue kosong supaya tidak menimpa
	// nilai yang sudah ditulis penulis.
	if strings.TrimSpace(d.PasscodeClue) == "" {
		if hint := str(source["passcode_hint"]); hint != "" {
			d.PasscodeClue = hint
			populated = true
		}
	}

	// Wallpaper v1 berupa satu URL, v2 berupa daftar. String kosong tidak
	// menghasilkan elemen kosong.
	if url := strings.TrimSpace(str(source["wallpaper_url"])); url != "" {
		if !normContainsString(d.Wallpapers, url) {
			d.Wallpapers = append(d.Wallpapers, url)
		}
		populated = true
	}

	if home := normAsMap(source["home_screen"]); home != nil {
		var hs HomeScreen
		if normDecodeInto(home, &hs) {
			d.HomeScreen = &hs
			populated = true
		}
	}

	if unread := normAsMap(source["unread"]); unread != nil {
		if d.Unread == nil {
			d.Unread = map[string]int{}
		}
		for k, v := range unread {
			d.Unread[k] = toInt(v)
		}
		populated = true
	}

	if !populated && d.Wallpapers == nil && d.Unread == nil && d.HomeScreen == nil {
		return nil
	}
	return &d
}

// normChatAppID menentukan id aplikasi pesan. chat_app v1 adalah sumber utama;
// app_status hanya dipakai bila tidak ada, dan hanya bila entri statusnya
// benar-benar menunjuk aplikasi (bukan sekadar "active"/"hidden").
func normChatAppID(source map[string]any) string {
	if id := strings.TrimSpace(str(source["chat_app"])); id != "" {
		return id
	}
	status := normAsMap(source["app_status"])
	if status == nil {
		return ""
	}
	for _, key := range []string{"chat", "messages"} {
		v, ok := status[key]
		if !ok {
			continue
		}
		if raw := strings.TrimSpace(str(v)); raw != "" && !normIsStatusValue(raw) {
			return raw
		}
		return key
	}
	return ""
}

func normIsStatusValue(s string) bool {
	switch strings.ToLower(strings.TrimSpace(s)) {
	case "active", "hidden", "inactive", "off":
		return true
	}
	return false
}

func normBuildApps(source map[string]any) *Apps {
	var a Apps
	populated := false

	if nested := normAsMap(source["apps"]); nested != nil {
		if normDecodeInto(nested, &a) {
			populated = true
		}
	}

	if chatID := normChatAppID(source); chatID != "" {
		if a.Chat == nil {
			a.Chat = &ChatApp{}
		}
		if a.Chat.App == "" {
			a.Chat.App = chatID
		}
		populated = true
	}

	if notes := normAsSlice(source["notes"]); notes != nil {
		a.Notes = notes
		populated = true
	}
	if photos := normAsSlice(source["photos"]); photos != nil {
		if a.Photos == nil {
			a.Photos = &PhotosApp{}
		}
		a.Photos.Sections = photos
		populated = true
	}
	if posts := normAsSlice(source["instagram_posts"]); posts != nil {
		if a.Instagram == nil {
			a.Instagram = &InstagramApp{}
		}
		a.Instagram.Posts = posts
		populated = true
	}
	if posts := normAsSlice(source["x_posts"]); posts != nil {
		if a.Social == nil {
			a.Social = &SocialApp{}
		}
		a.Social.Posts = posts
		populated = true
	}

	if !populated {
		return nil
	}
	return &a
}

// normBuildCharacters menerima dua bentuk: objek v2 (owner/companion/people)
// dan array v1 yang dikirim studio lama. Array dipetakan berdasarkan role.
func normBuildCharacters(v any) *Characters {
	switch value := v.(type) {
	case map[string]any:
		var c Characters
		if !normDecodeInto(value, &c) {
			return nil
		}
		normEnsureDisplay(&c)
		return &c
	case []any:
		c := Characters{}
		for _, item := range value {
			m := normAsMap(item)
			if m == nil {
				continue
			}
			var ch Character
			if !normDecodeInto(m, &ch) {
				continue
			}
			switch strings.ToLower(strings.TrimSpace(ch.Role)) {
			case "owner":
				if c.Owner == nil {
					c.Owner = &ch
				} else {
					// Owner kedua tidak dibuang diam-diam; simpan sebagai orang
					// biasa agar referensinya tetap bisa dipakai cerita.
					c.People = append(c.People, ch)
				}
			case "companion":
				if c.Companion == nil {
					c.Companion = &ch
				} else {
					c.People = append(c.People, ch)
				}
			default:
				c.People = append(c.People, ch)
			}
		}
		normEnsureDisplay(&c)
		if c.Owner == nil && c.Companion == nil && len(c.People) == 0 && len(c.Display) == 0 && len(c.Groups) == 0 {
			return nil
		}
		return &c
	default:
		return nil
	}
}

// normEnsureDisplay mengisi peta nama tampil dari seluruh tokoh yang ada,
// tanpa menimpa pemetaan yang sudah dikirim penulis.
func normEnsureDisplay(c *Characters) {
	if c.Display == nil {
		c.Display = map[string]string{}
	}
	add := func(ch *Character) {
		if ch == nil {
			return
		}
		key := strings.TrimSpace(ch.ID)
		if key == "" {
			key = strings.TrimSpace(ch.Name)
		}
		if key == "" {
			return
		}
		if _, exists := c.Display[key]; exists {
			return
		}
		name := strings.TrimSpace(ch.Name)
		if name == "" {
			name = key
		}
		c.Display[key] = name
	}
	add(c.Owner)
	add(c.Companion)
	for i := range c.People {
		add(&c.People[i])
	}
	if len(c.Display) == 0 {
		c.Display = nil
	}
}

// --- Dokumen naskah ---

func normBuildScript(source map[string]any) ScriptDoc {
	doc := ScriptDoc{
		FormatVersion:  CurrentFormatVersion,
		Revision:       toInt(source["revision"]),
		Checkpoints:    normBuildCheckpoints(source["checkpoints"]),
		Flow:           normBuildFlow(source["flow"]),
		InstagramPosts: normAsSlice(source["instagram_posts"]),
		XPosts:         normAsSlice(source["x_posts"]),
		Notes:          normAsSlice(source["notes"]),
		Photos:         normAsSlice(source["photos"]),
	}
	return doc
}

func normBuildCheckpoints(v any) []Checkpoint {
	items := normAsSlice(v)
	if items == nil {
		return nil
	}
	out := make([]Checkpoint, 0, len(items))
	for _, item := range items {
		m := normAsMap(item)
		if m == nil {
			continue
		}
		out = append(out, Checkpoint{
			ID:     toInt(m["id"]),
			Title:  str(m["title"]),
			Scenes: normBuildScenes(m["scenes"]),
		})
	}
	if len(out) == 0 {
		return nil
	}
	return out
}

func normBuildFlow(v any) *Flow {
	m := normAsMap(v)
	if m == nil {
		return nil
	}
	var flow Flow
	if !normDecodeInto(m, &flow) {
		return nil
	}
	// Unmarshal struct sudah mempertahankan endings dan pengaturan playback,
	// tetapi tipe adegan tetap perlu default agar player tidak menerima tipe
	// kosong.
	if scenes := normBuildScenes(m["scenes"]); scenes != nil {
		flow.Scenes = scenes
	}
	return &flow
}

func normBuildScenes(v any) []Scene {
	items := normAsSlice(v)
	if items == nil {
		return nil
	}
	out := make([]Scene, 0, len(items))
	for _, item := range items {
		if m := normAsMap(item); m != nil {
			out = append(out, normBuildScene(m))
		}
	}
	if len(out) == 0 {
		return nil
	}
	return out
}

func normBuildScene(m map[string]any) Scene {
	sceneType := str(m["type"])
	if sceneType == "" {
		sceneType = str(m["scene_type"])
	}
	scene := Scene{
		ID:         str(m["id"]),
		Type:       defaultStr(sceneType, SceneChat),
		Title:      str(m["title"]),
		Contact:    str(m["contact"]),
		Sender:     str(m["sender"]),
		Caller:     str(m["caller"]),
		Side:       str(m["side"]),
		IsMe:       toBool(m["is_me"]),
		App:        str(m["app"]),
		Next:       str(m["next"]),
		Photo:      str(m["photo"]),
		Avatar:     str(m["avatar"]),
		AudioURL:   str(m["audio_url"]),
		ImageURL:   str(m["image_url"]),
		Transcript: str(m["transcript"]),
		TitleText:  str(m["title_text"]),
		NoteID:     str(m["note_id"]),
		Text:       str(m["text"]),
		Dialogue:   str(m["dialogue"]),
		Content:    str(m["content"]),
		NoteText:   str(m["note_text"]),
		PostText:   str(m["post_text"]),
	}

	if scene.Sender == "" && scene.Caller != "" {
		scene.Sender = scene.Caller
	}
	if scene.Caller == "" && scene.Sender != "" {
		scene.Caller = scene.Sender
	}
	if scene.Text == "" && scene.Dialogue != "" {
		scene.Text = scene.Dialogue
	}
	if scene.Dialogue == "" && scene.Text != "" {
		scene.Dialogue = scene.Text
	}
	if scene.Side == "right" {
		scene.IsMe = true
	} else if scene.IsMe && scene.Side == "" {
		scene.Side = "right"
	}

	if drafts := normAsSlice(m["drafts"]); drafts != nil {
		for _, d := range drafts {
			if ds := str(d); ds != "" {
				scene.Drafts = append(scene.Drafts, ds)
			}
		}
	}
	if options := normAsSlice(m["options"]); options != nil {
		for _, o := range options {
			if os := str(o); os != "" {
				scene.Options = append(scene.Options, os)
			} else if om := normAsMap(o); om != nil {
				label := defaultStr(str(om["label"]), str(om["text"]))
				if label != "" {
					scene.Options = append(scene.Options, label)
				}
			}
		}
	}
	if atmo := normAsMap(m["atmosphere"]); atmo != nil {
		scene.Atmosphere = &Atmosphere{
			TransitionText: str(atmo["transition_text"]),
			SoundEffect:    str(atmo["sound_effect"]),
		}
	}

	for _, item := range normAsSlice(m["messages"]) {
		if mm := normAsMap(item); mm != nil {
			scene.Messages = append(scene.Messages, normBuildLine(mm))
		}
	}
	for _, item := range normAsSlice(m["choices"]) {
		if mm := normAsMap(item); mm != nil {
			scene.Choices = append(scene.Choices, normBuildChoice(mm))
		}
	}
	return scene
}

func normBuildLine(m map[string]any) Line {
	return Line{
		Text:   str(m["text"]),
		Sender: str(m["sender"]),
	}
}

func normBuildChoice(m map[string]any) Choice {
	choice := Choice{
		Text:  str(m["text"]),
		To:    str(m["to"]),
		Point: toInt(m["point"]),
	}
	for _, item := range normAsSlice(m["responses"]) {
		if mm := normAsMap(item); mm != nil {
			choice.Responses = append(choice.Responses, normBuildLine(mm))
		}
	}
	return choice
}

// --- Helper internal ---
//
// Diberi awalan norm agar tidak bentrok dengan helper paket lain saat file
// validate.go dan project.go ditambahkan.

func normAsMap(v any) map[string]any {
	m, _ := v.(map[string]any)
	return m
}

func normAsSlice(v any) []any {
	a, _ := v.([]any)
	return a
}

// normDecodeInto menyalin nilai JSON apa adanya ke struct lewat round-trip.
// Gagal berarti bentuknya tidak cocok dan pemanggil memilih membuang.
func normDecodeInto(v any, out any) bool {
	b, err := json.Marshal(v)
	if err != nil {
		return false
	}
	return json.Unmarshal(b, out) == nil
}

func normContainsString(list []string, want string) bool {
	for _, s := range list {
		if s == want {
			return true
		}
	}
	return false
}
