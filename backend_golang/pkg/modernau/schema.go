// Package modernau mendefinisikan skema dokumen AU Modern (formatVersion 2),
// normalisasi dari versi lama, validasi, dan proyeksi untuk pembaca.
//
// Paket ini adalah satu-satunya sumber kebenaran bentuk dokumen AU Modern,
// dipakai baik oleh jalur author (studio) maupun jalur pembaca (player).
package modernau

import (
	"fmt"
	"strconv"
	"strings"
)

// CurrentFormatVersion adalah versi skema yang ditulis untuk dokumen baru.
const CurrentFormatVersion = 2

// Jenis dokumen AU Modern yang disimpan di R2.
const (
	KindScript = "script" // disimpan di cnt_episodes.au_script
	KindPhone  = "phone"  // disimpan di cnt_series.phone_config
)

// Tipe adegan. Empat terakhir sudah dipakai player sejak awal dan wajib tetap
// didukung; sisanya adalah kosakata yang dipakai Studio.
const (
	SceneChoice        = "choice"
	SceneCall          = "call"
	ScenePhoto         = "photo"
	SceneChat          = "chat"
	SceneTweet         = "tweet"
	SceneNarrative     = "narasi"
	SceneImage         = "image"
	SceneEnding        = "ending"
	SceneReplyChoices  = "reply_choices"
	SceneIncomingCall  = "incoming_call"
	SceneSendPhoto     = "send_photo"
	ScenePostOnX       = "post_on_x"
	SceneWriteNote     = "write_note"
	SceneOpenInstagram = "open_instagram"
	SceneFaceTime      = "facetime"
	SceneBank          = "bank"
	SceneYouTube       = "youtube"
	SceneShopee        = "shopee"
	// Dua tipe berikut sudah lama dirender kedua player dan ditawarkan Studio,
	// tetapi belum masuk kosakata validator. Akibatnya author yang memilihnya
	// gagal menyimpan karena ditolak IsKnownSceneType. Sekarang dilengkapi.
	SceneNoteUnlock = "note_unlock"
	SceneBlackout   = "blackout"
	SceneMail       = "mail"
)

// SceneTypes adalah daftar lengkap tipe adegan yang sah. Urutannya dipakai
// UI untuk menyusun pilihan, jadi jangan diacak tanpa alasan.
var SceneTypes = []string{
	SceneChat,
	SceneCall,
	SceneEnding,
	SceneTweet,
	SceneNarrative,
	ScenePhoto,
	SceneImage,
	SceneChoice,
	SceneReplyChoices,
	SceneIncomingCall,
	SceneSendPhoto,
	ScenePostOnX,
	SceneWriteNote,
	SceneOpenInstagram,
	SceneFaceTime,
	SceneBank,
	SceneYouTube,
	SceneShopee,
	SceneNoteUnlock,
	SceneBlackout,
	SceneMail,
}

// AuthorSceneTypes are the canonical scene types offered by current author
// studios. SceneTypes above also accepts legacy aliases for existing stories.
var AuthorSceneTypes = []string{
	SceneChat,
	SceneChoice,
	SceneSendPhoto,
	SceneCall,
	SceneFaceTime,
	ScenePostOnX,
	SceneWriteNote,
	SceneNoteUnlock,
	SceneOpenInstagram,
	SceneMail,
	ScenePhoto,
	SceneNarrative,
	SceneEnding,
	SceneYouTube,
	SceneShopee,
	SceneBank,
	SceneBlackout,
}

// Pengirim pesan di dalam adegan.
const (
	SenderMe   = "me"
	SenderThem = "them"
)

// KnownApps adalah katalog id aplikasi yang dikenali studio. Nama ini dipakai
// kedua UI untuk menyusun daftar pilihan ikon.
var KnownApps = map[string]string{
	"chat":      "Chat",
	"mail":      "Mail",
	"maps":      "Maps",
	"clock":     "Clock",
	"music":     "Music",
	"notes":     "Notes",
	"phone":     "Phone",
	"camera":    "Camera",
	"photos":    "Photos",
	"social":    "X",
	"browser":   "Safari",
	"weather":   "Weather",
	"calendar":  "Calendar",
	"instagram": "Instagram",
	"whatsapp":  "WhatsApp",
	"line":      "LINE",
	"kakao":     "KakaoTalk",
	"imessage":  "iMessage",
	"tiktok":    "TikTok",
	"youtube":   "YouTube",
	"shopee":    "Shopee",
	"bank":      "Bank / E-Wallet",
	"facetime":  "FaceTime",
	"wallet":    "Dompet",
	"voice":     "Voice Memos",
	"journal":   "Journal",
}

// Atmosphere mendefinisikan suasana dan efek suara sebelum adegan dimulai.
type Atmosphere struct {
	TransitionText string `json:"transition_text,omitempty"`
	SoundEffect    string `json:"sound_effect,omitempty"`
}

// Device adalah konfigurasi ponsel yang dibaca pembaca. Semua field opsional;
// yang kosong tidak ikut diserialisasi supaya dokumen tetap ringan.
//
// Field Owner, City, WeatherTemp, WeatherCond, dan ChatApp sudah ditulis
// Studio sejak awal, jadi harus dikenali agar normalizer dan validator tidak
// menolak dokumen yang sah.
type Device struct {
	Name             string         `json:"name,omitempty"`
	Owner            string         `json:"owner,omitempty"`
	City             string         `json:"city,omitempty"`
	PageTitle        string         `json:"page_title,omitempty"`
	Frame            string         `json:"frame,omitempty"`      // iphone | android
	Appearance       string         `json:"appearance,omitempty"` // light | dark
	FontFamily       string         `json:"font_family,omitempty"`
	ChatApp          string         `json:"chat_app,omitempty"`           // whatsapp | line | kakao | imessage
	SecondaryChatApp string         `json:"secondary_chat_app,omitempty"` // chat app kedua dalam 1 cerita
	AllowReaderName  bool           `json:"allow_reader_name,omitempty"`  // pembaca bisa set nama sendiri
	StartDate        string         `json:"start_date,omitempty"`
	StartMinute      int            `json:"start_minute,omitempty"` // 0-1439
	Passcode         string         `json:"passcode,omitempty"`
	PasscodeClue     string         `json:"passcode_clue,omitempty"`
	PasscodeHint     string         `json:"passcode_hint,omitempty"`
	WeatherTemp      string         `json:"weather_temp,omitempty"`
	WeatherCond      string         `json:"weather_cond,omitempty"`
	Wallpapers       []string       `json:"wallpapers,omitempty"`
	Unread           map[string]int `json:"unread,omitempty"`
	HomeScreen       *HomeScreen    `json:"home_screen,omitempty"`
}

// HomeScreen menyusun ikon di layar utama, bottom bar, dan widget.
// Menyembunyikan ikon tidak menghapus isinya.
type HomeScreen struct {
	Apps    []string `json:"apps,omitempty"`
	Dock    []string `json:"dock,omitempty"`
	Widgets []string `json:"widgets,omitempty"`
	Hidden  []string `json:"hidden,omitempty"`
}

// Meta adalah identitas cerita. ID internal dipakai untuk save pembaca dan
// sengaja dipisah dari slug publik agar alamat publik bisa berubah tanpa
// merusak progres pembaca.
type Meta struct {
	ID          string `json:"id,omitempty"`
	Title       string `json:"title,omitempty"`
	City        string `json:"city,omitempty"`
	District    string `json:"district,omitempty"`
	Description string `json:"description,omitempty"`
}

// Character adalah satu tokoh dalam cerita.
type Character struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Avatar string `json:"avatar,omitempty"`
	Bio    string `json:"bio,omitempty"`
	Role   string `json:"role,omitempty"` // owner | companion | person | group
}

// Characters menyimpan seluruh pemain. Display memisahkan id internal dari
// nama tampil supaya penulis bisa mengganti nama tanpa merusak referensi.
type Characters struct {
	Owner     *Character        `json:"owner,omitempty"`
	Companion *Character        `json:"companion,omitempty"`
	People    []Character       `json:"people,omitempty"`
	Display   map[string]string `json:"display,omitempty"`
	Groups    map[string]int    `json:"groups,omitempty"`
}

// Line adalah satu pesan dalam adegan.
type Line struct {
	Text     string   `json:"text"`
	Sender   string   `json:"sender"`
	Drafts   []string `json:"drafts,omitempty"` // pesan ketik-hapus sebelum pesan terkirim
	MediaURL string   `json:"media_url,omitempty"`
}

// Choice adalah satu cabang pilihan pembaca. Point disediakan untuk penentuan
// ending berbasis akumulasi poin; biarkan 0 bila tidak dipakai.
type Choice struct {
	Text      string `json:"text"`
	To        string `json:"to"`
	Point     int    `json:"point,omitempty"`
	Responses []Line `json:"responses,omitempty"`
}

// Scene adalah satu adegan. Type menentukan mana field yang bermakna.
type Scene struct {
	ID         string      `json:"id,omitempty"`
	Type       string      `json:"type"`
	Title      string      `json:"title,omitempty"`
	Contact    string      `json:"contact,omitempty"`
	Sender     string      `json:"sender,omitempty"`
	Caller     string      `json:"caller,omitempty"`
	Side       string      `json:"side,omitempty"`
	IsMe       bool        `json:"is_me,omitempty"`
	App        string      `json:"app,omitempty"` // whatsapp | line | kakao | imessage | instagram | x
	Next       string      `json:"next,omitempty"`
	Photo      string      `json:"photo,omitempty"`
	Avatar     string      `json:"avatar,omitempty"`
	AudioURL   string      `json:"audio_url,omitempty"`
	VideoURL   string      `json:"video_url,omitempty"`
	ImageURL   string      `json:"image_url,omitempty"`
	Transcript string      `json:"transcript,omitempty"`
	TitleText  string      `json:"title_text,omitempty"`
	NoteID     string      `json:"note_id,omitempty"`
	Text       string      `json:"text,omitempty"` // dipakai adegan ending, tweet, note
	Dialogue   string      `json:"dialogue,omitempty"`
	Content    string      `json:"content,omitempty"`
	NoteText   string      `json:"note_text,omitempty"`
	PostText   string      `json:"post_text,omitempty"`
	Drafts     []string    `json:"drafts,omitempty"`
	Options    []string    `json:"options,omitempty"`
	Messages   []Line      `json:"messages,omitempty"`
	Choices    []Choice    `json:"choices,omitempty"`
	Atmosphere *Atmosphere `json:"atmosphere,omitempty"`
}

// Ending adalah satu akhir cerita.
type Ending struct {
	Title   string `json:"title,omitempty"`
	Summary string `json:"summary,omitempty"`
	Lines   []any  `json:"lines,omitempty"`
}

// Flow adalah mesin alur. Start menunjuk id adegan pertama.
type Flow struct {
	Start              string            `json:"start,omitempty"`
	Scenes             []Scene           `json:"scenes,omitempty"`
	Endings            map[string]Ending `json:"endings,omitempty"`
	Playback           string            `json:"playback,omitempty"`
	SingleEnding       bool              `json:"single_ending,omitempty"`
	EndingThreshold    int               `json:"ending_threshold,omitempty"`
	EndingPresentation string            `json:"ending_presentation,omitempty"`
}

// Checkpoint adalah unit pemotongan progresif untuk player lama.
type Checkpoint struct {
	ID     int     `json:"id"`
	Title  string  `json:"title,omitempty"`
	Scenes []Scene `json:"scenes,omitempty"`
}

// ScriptDoc adalah dokumen naskah per episode, disimpan di
// cnt_episodes.au_script. Flow adalah mesin alurnya.
type ScriptDoc struct {
	FormatVersion int   `json:"format_version"`
	Revision      int   `json:"revision,omitempty"`
	Flow          *Flow `json:"flow,omitempty"`

	// Checkpoints dipertahankan untuk kompatibilitas dengan dokumen lama dan
	// dengan player yang sudah berjalan. Dokumen baru sebaiknya memakai Flow.
	Checkpoints []Checkpoint `json:"checkpoints,omitempty"`

	// Payload aplikasi opsional pada level episode.
	InstagramPosts []any `json:"instagram_posts,omitempty"`
	XPosts         []any `json:"x_posts,omitempty"`
	Notes          []any `json:"notes,omitempty"`
	Photos         []any `json:"photos,omitempty"`
}

// PhoneDoc adalah dokumen konfigurasi ponsel per serial, disimpan di
// cnt_series.phone_config. Berisi passcode, jadi TIDAK PERNAH dikirim utuh
// ke klien pembaca.
type PhoneDoc struct {
	FormatVersion int         `json:"format_version"`
	Revision      int         `json:"revision,omitempty"`
	Meta          *Meta       `json:"meta,omitempty"`
	Device        *Device     `json:"device,omitempty"`
	Characters    *Characters `json:"characters,omitempty"`
	Apps          *Apps       `json:"apps,omitempty"`
}

// Apps menampung konten tiap aplikasi. Semua opsional; yang kosong dianggap
// tidak dipakai cerita ini.
type Apps struct {
	Chat      *ChatApp       `json:"chat,omitempty"`
	Mail      []any          `json:"mail,omitempty"`
	Maps      *MapsApp       `json:"maps,omitempty"`
	Clock     *ClockApp      `json:"clock,omitempty"`
	Music     *MusicApp      `json:"music,omitempty"`
	Notes     []any          `json:"notes,omitempty"`
	Phone     *PhoneApp      `json:"phone,omitempty"`
	Camera    *CameraApp     `json:"camera,omitempty"`
	Photos    *PhotosApp     `json:"photos,omitempty"`
	Social    *SocialApp     `json:"social,omitempty"`
	Browser   *BrowserApp    `json:"browser,omitempty"`
	Weather   *WeatherApp    `json:"weather,omitempty"`
	Calendar  map[string]any `json:"calendar,omitempty"`
	Instagram *InstagramApp  `json:"instagram,omitempty"`
}

// ChatApp adalah aplikasi pesan. MediaLabels memetakan label dalam kurung
// siku di dialog ke path aset, sehingga penulis cukup menulis labelnya saja.
type ChatApp struct {
	App           string            `json:"app,omitempty"`
	Today         []Line            `json:"today,omitempty"`
	History       []Line            `json:"history,omitempty"`
	MediaLabels   map[string]string `json:"media_labels,omitempty"`
	Conversations map[string][]Line `json:"conversations,omitempty"`
}

// MapsApp menyimpan tempat favorit dan riwayat kunjungan.
type MapsApp struct {
	Places  []any `json:"places,omitempty"`
	Recents []any `json:"recents,omitempty"`
}

// ClockApp menyimpan alarm dan jam dunia.
type ClockApp struct {
	Alarms      []any `json:"alarms,omitempty"`
	WorldClocks []any `json:"world_clocks,omitempty"`
}

// MusicApp menyimpan daftar lagu dan catatan personal.
type MusicApp struct {
	Title       string `json:"title,omitempty"`
	Note        string `json:"note,omitempty"`
	PlaylistURL string `json:"playlist_url,omitempty"`
	Tracks      []any  `json:"tracks,omitempty"`
}

// PhoneApp menyimpan perilaku panggilan: sibuk, ditolak, dan pesan setelahnya.
type PhoneApp struct {
	Calls    []any          `json:"calls,omitempty"`
	Busy     []string       `json:"busy,omitempty"`
	Declined []string       `json:"declined,omitempty"`
	After    [][]string     `json:"after,omitempty"`
	Other    map[string]any `json:"other,omitempty"`
}

// CameraApp menyimpan foto dan video yang bisa ditemukan pembaca.
type CameraApp struct {
	Photo      string `json:"photo,omitempty"`
	VideoAsset string `json:"video_asset,omitempty"`
	VideoID    string `json:"video_id,omitempty"`
	Start      int    `json:"start,omitempty"`
}

// PhotosApp menyimpan album galeri.
type PhotosApp struct {
	Sections   []any `json:"sections,omitempty"`
	SavedStory any   `json:"saved_story,omitempty"`
}

// SocialApp adalah aplikasi X: profil, post, dan pesan.
type SocialApp struct {
	Self          string `json:"self,omitempty"`
	Posts         []any  `json:"posts,omitempty"`
	Profiles      []any  `json:"profiles,omitempty"`
	Messages      []any  `json:"messages,omitempty"`
	LinkedPosts   []any  `json:"linked_posts,omitempty"`
	Notifications []any  `json:"notifications,omitempty"`
}

// BrowserApp menyimpan artikel dan riwayat pencarian.
type BrowserApp struct {
	Articles []any    `json:"articles,omitempty"`
	Searches []string `json:"searches,omitempty"`
}

// WeatherApp menyimpan cuaca yang dikendalikan penulis, bukan cuaca nyata.
type WeatherApp struct {
	City          string `json:"city,omitempty"`
	Condition     string `json:"condition,omitempty"`
	Temperature   int    `json:"temperature,omitempty"`
	FeelsLike     int    `json:"feels_like,omitempty"`
	Humidity      int    `json:"humidity,omitempty"`
	Wind          int    `json:"wind,omitempty"`
	UV            int    `json:"uv,omitempty"`
	High          int    `json:"high,omitempty"`
	Low           int    `json:"low,omitempty"`
	Sunrise       string `json:"sunrise,omitempty"`
	Sunset        string `json:"sunset,omitempty"`
	Summary       string `json:"summary,omitempty"`
	Precipitation int    `json:"precipitation,omitempty"`
	Daily         []any  `json:"daily,omitempty"`
	Hourly        []any  `json:"hourly,omitempty"`
}

// InstagramApp adalah etalase karakter: profil, post, reels, dan stories.
type InstagramApp struct {
	Username  string `json:"username,omitempty"`
	Name      string `json:"name,omitempty"`
	Bio       string `json:"bio,omitempty"`
	Avatar    string `json:"avatar,omitempty"`
	Followers int    `json:"followers,omitempty"`
	Following int    `json:"following,omitempty"`
	Posts     []any  `json:"posts,omitempty"`
	Reels     []any  `json:"reels,omitempty"`
	Stories   []any  `json:"stories,omitempty"`
}

// --- Helper bersama ---
//
// Helper berikut sengaja diletakkan di sini, bukan di file konsumen, supaya
// normalize.go, project.go, dan validate.go bisa memakainya tanpa saling
// bergantung. Jangan pindahkan tanpa alasan kuat.

// str mengambil nilai string dari map hasil unmarshal JSON apa adanya.
// Tipe lain dikembalikan sebagai string kosong, bukan dipaksa dikonversi,
// supaya data aneh tidak diam-diam berubah bentuk.
func str(v any) string {
	if s, ok := v.(string); ok {
		return s
	}
	return ""
}

// defaultStr mengembalikan fallback bila v kosong setelah dirapikan.
func defaultStr(v, fallback string) string {
	if strings.TrimSpace(v) == "" {
		return fallback
	}
	return v
}

// toInt mengubah nilai JSON menjadi int. Angka desimal dipotong, bukan
// dibulatkan, karena field yang dipakai selalu bilangan bulat.
func toInt(v any) int {
	switch n := v.(type) {
	case float64:
		return int(n)
	case int:
		return n
	case string:
		i, _ := strconv.Atoi(strings.TrimSpace(n))
		return i
	case bool:
		if n {
			return 1
		}
	}
	return 0
}

// toBool mengubah nilai JSON menjadi bool.
func toBool(v any) bool {
	switch b := v.(type) {
	case bool:
		return b
	case string:
		return strings.TrimSpace(b) == "true"
	case float64:
		return b != 0
	}
	return false
}

// strSlice mengubah array JSON menjadi []string, membuang elemen yang bukan
// string. Elemen aneh dibuang, bukan dikonversi paksa.
func strSlice(v any) []string {
	arr, ok := v.([]any)
	if !ok {
		return nil
	}
	out := make([]string, 0, len(arr))
	for _, x := range arr {
		if s, ok := x.(string); ok {
			out = append(out, s)
		}
	}
	return out
}

// ClockToMinute mengubah "HH:MM" jadi menit sejak tengah malam. Mengembalikan
// 0 bila format tidak dikenali, yang artinya tengah malam.
func ClockToMinute(clock string) int {
	parts := strings.SplitN(strings.TrimSpace(clock), ":", 2)
	if len(parts) != 2 {
		return 0
	}
	h, err1 := strconv.Atoi(strings.TrimSpace(parts[0]))
	m, err2 := strconv.Atoi(strings.TrimSpace(parts[1]))
	if err1 != nil || err2 != nil || h < 0 || h > 23 || m < 0 || m > 59 {
		return 0
	}
	return h*60 + m
}

// MinuteToClock mengubah menit sejak tengah malam menjadi "HH:MM".
// Nilai di luar rentang satu hari dianggap tengah malam.
func MinuteToClock(minute int) string {
	if minute < 0 || minute > 1439 {
		minute = 0
	}
	return fmt.Sprintf("%02d:%02d", minute/60, minute%60)
}

// IsKnownSceneType melaporkan apakah tipe adegan didukung. String kosong
// dianggap sah karena dokumen lama sering tidak mengisi tipe.
func IsKnownSceneType(t string) bool {
	t = CanonicalSceneType(t)
	if strings.TrimSpace(t) == "" {
		return true
	}
	for _, known := range SceneTypes {
		if t == known {
			return true
		}
	}
	return false
}
