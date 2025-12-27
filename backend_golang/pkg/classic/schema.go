package classic

import "strings"

const (
	CurrentFormatVersion = 2
	DefaultWatermark     = "Altverse · Cerita Fiksi"
	DefaultAspectRatio   = "4:5"
)

type CategoryDefinition struct {
	ID          string `json:"id"`
	Label       string `json:"label"`
	Description string `json:"description"`
}

type SkinDefinition struct {
	ID       string `json:"id"`
	Label    string `json:"label"`
	Category string `json:"category"`
	Mode     string `json:"mode"`
	Phase    int    `json:"phase"`
}

type AspectRatioSpec struct {
	Width         int    `json:"width"`
	Height        int    `json:"height"`
	LogicalWidth  int    `json:"logical_width"`
	LogicalHeight int    `json:"logical_height"`
	Label         string `json:"label"`
}

type SchemaLimits struct {
	MaxPanelsPerEpisode    int `json:"max_panels_per_episode"`
	MaxCharactersPerSeries int `json:"max_characters_per_series"`
	MaxMessagesPerPanel    int `json:"max_messages_per_panel"`
	MaxRepliesPerPanel     int `json:"max_replies_per_panel"`
	MaxNotificationsPanel  int `json:"max_notifications_per_panel"`
	MaxPhotosPerPanel      int `json:"max_photos_per_panel"`
	MaxWatermarkLen        int `json:"max_watermark_len"`
	MaxTextLen             int `json:"max_text_len"`
	MaxOutlineLen          int `json:"max_outline_len"`
	MaxDocBytes            int `json:"max_doc_bytes"`
	MaxSlideBytes          int `json:"max_slide_bytes"`
}

type TypographyToken struct {
	Size       float64 `json:"size"`
	LineHeight float64 `json:"line_height"`
	Weight     int     `json:"weight"`
}

type StatusBarTokens struct {
	Height   int `json:"height"`
	IconSize int `json:"icon_size"`
}

type BubbleRadiusTokens struct {
	Primary int `json:"primary"`
	Grouped int `json:"grouped"`
}

type DesignTokens struct {
	LogicalWidth int                                  `json:"logical_width"`
	PixelRatio   float64                              `json:"pixel_ratio"`
	OutputWidth  int                                  `json:"output_width"`
	SafeInset    int                                  `json:"safe_inset"`
	FontFamily   string                               `json:"font_family"`
	StatusBar    StatusBarTokens                      `json:"status_bar"`
	BubbleRadius BubbleRadiusTokens                   `json:"bubble_radius"`
	Typography   map[string]TypographyToken           `json:"typography"`
	Palette      map[string]map[string]map[string]string `json:"palette"`
}

var Categories = []CategoryDefinition{
	{ID: "chat", Label: "Chat & DM", Description: "iMessage iOS 26 Glass, WhatsApp, IG DM, LINE, Telegram, Messenger, KakaoTalk, Discord, TikTok DM, Collage"},
	{ID: "post", Label: "Post Medsos", Description: "X/Twitter, Threads, IG Carousel, Facebook, TikTok Post"},
	{ID: "narration", Label: "Narasi & Kertas", Description: "Notes Dark/Light, Sticky, Novel, Ruled, Kraft, Crumpled, Kanvas Foto"},
	{ID: "profile", Label: "Profil Akun", Description: "Profil X/Twitter, Instagram Grid, TikTok Profile"},
	{ID: "story", Label: "Story & Views", Description: "IG Story, BeReal Dual Cam, Views"},
	{ID: "story_notes", Label: "Story Notes", Description: "Gelembung IG Note & Balasan Note"},
	{ID: "call", Label: "Panggilan", Description: "iOS Audio/FaceTime, Group FaceTime 6 Orang, Discord Voice Call"},
	{ID: "lockscreen", Label: "Lockscreen", Description: "iOS Lockscreen, Stacked Notifications, Music Player"},
	{ID: "live", Label: "Live Stream", Description: "TikTok Live & Instagram Live"},
	{ID: "inbox", Label: "Daftar Inbox", Description: "iMessage Inbox, IG DM Inbox, X DM Inbox"},
	{ID: "corpo", Label: "Kantor / Corpo", Description: "Email Thread (Gmail) & Work Chat (Teams)"},
	{ID: "dating", Label: "Kencan / Bumble", Description: "Bumble Kartu Swipe & Match"},
	{ID: "search", Label: "Pencarian Web", Description: "Halaman Pencarian Google & Autocomplete"},
}

var PanelModes = []string{
	"chat", "post", "narration", "profile", "story", "story_notes",
	"call", "lockscreen", "live", "inbox", "corpo", "image", "cover",
	"dating", "search",
}

var Skins = []SkinDefinition{
	{ID: "imessage_glass", Label: "iMessage (iOS Liquid Glass)", Category: "chat", Mode: "chat", Phase: 1},
	{ID: "imessage", Label: "iMessage (iOS Classic)", Category: "chat", Mode: "chat", Phase: 1},
	{ID: "whatsapp", Label: "WhatsApp iOS", Category: "chat", Mode: "chat", Phase: 1},
	{ID: "ig_dm", Label: "Instagram DM", Category: "chat", Mode: "chat", Phase: 1},
	{ID: "line", Label: "LINE Messenger", Category: "chat", Mode: "chat", Phase: 1},
	{ID: "telegram", Label: "Telegram", Category: "chat", Mode: "chat", Phase: 1},
	{ID: "messenger", Label: "Messenger", Category: "chat", Mode: "chat", Phase: 1},
	{ID: "discord", Label: "Discord Channel", Category: "chat", Mode: "chat", Phase: 3},
	{ID: "kakao", Label: "KakaoTalk", Category: "chat", Mode: "chat", Phase: 3},
	{ID: "tiktok_dm", Label: "TikTok DM (Streak)", Category: "chat", Mode: "chat", Phase: 1},
	{ID: "creative_collage", Label: "Creative Photo Collage Chat", Category: "chat", Mode: "chat", Phase: 1},
	{ID: "twitter", Label: "X / Twitter Post & Thread", Category: "post", Mode: "post", Phase: 2},
	{ID: "threads_post", Label: "Threads Post", Category: "post", Mode: "post", Phase: 2},
	{ID: "instagram", Label: "Instagram Feed Carousel", Category: "post", Mode: "post", Phase: 2},
	{ID: "facebook", Label: "Facebook Wall Post", Category: "post", Mode: "post", Phase: 2},
	{ID: "tiktok_post", Label: "TikTok Video Post", Category: "post", Mode: "post", Phase: 2},
	{ID: "dark", Label: "Dark Cinematic", Category: "narration", Mode: "narration", Phase: 3},
	{ID: "light", Label: "Apple Notes Putih", Category: "narration", Mode: "narration", Phase: 3},
	{ID: "sticky_yellow", Label: "Sticky Note Kuning", Category: "narration", Mode: "narration", Phase: 3},
	{ID: "paper", Label: "Kertas Novel Hangat", Category: "narration", Mode: "narration", Phase: 3},
	{ID: "ruled_paper", Label: "Kertas Buku Bergaris", Category: "narration", Mode: "narration", Phase: 3},
	{ID: "kraft_paper", Label: "Kertas Cokelat Kraft", Category: "narration", Mode: "narration", Phase: 3},
	{ID: "crumpled_paper", Label: "Kertas Putih Kusut", Category: "narration", Mode: "narration", Phase: 3},
	{ID: "creative_bg", Label: "Kanvas Foto Estetik", Category: "narration", Mode: "narration", Phase: 3},
	{ID: "x_profile", Label: "Profil X / Twitter", Category: "profile", Mode: "profile", Phase: 6},
	{ID: "ig_profile", Label: "Profil Instagram (Grid & Highlight)", Category: "profile", Mode: "profile", Phase: 6},
	{ID: "tiktok_profile", Label: "Profil TikTok", Category: "profile", Mode: "profile", Phase: 6},
	{ID: "ig_story", Label: "Instagram Story + Music Card", Category: "story", Mode: "story", Phase: 6},
	{ID: "bereal_dual", Label: "BeReal Dual Camera", Category: "story", Mode: "story", Phase: 6},
	{ID: "story_views", Label: "Daftar Penonton Story (Views)", Category: "story", Mode: "story", Phase: 6},
	{ID: "ig_note", Label: "Instagram Notes Strip", Category: "story_notes", Mode: "story_notes", Phase: 6},
	{ID: "ig_note_reply", Label: "Balas Instagram Note (Sheet)", Category: "story_notes", Mode: "story_notes", Phase: 6},
	{ID: "ios_audio", Label: "Panggilan Suara iOS", Category: "call", Mode: "call", Phase: 3},
	{ID: "ios_video", Label: "FaceTime Video Call", Category: "call", Mode: "call", Phase: 3},
	{ID: "group_facetime", Label: "Group FaceTime (Grid)", Category: "call", Mode: "call", Phase: 3},
	{ID: "discord_call", Label: "Discord Voice Channel", Category: "call", Mode: "call", Phase: 3},
	{ID: "ios_lockscreen", Label: "iOS Lockscreen + Music & Notif", Category: "lockscreen", Mode: "lockscreen", Phase: 3},
	{ID: "tiktok_live", Label: "TikTok Live (Solo / Co-Host)", Category: "live", Mode: "live", Phase: 6},
	{ID: "ig_live", Label: "Instagram Live", Category: "live", Mode: "live", Phase: 6},
	{ID: "imessage_inbox", Label: "Kotak Masuk iMessage", Category: "inbox", Mode: "inbox", Phase: 6},
	{ID: "ig_inbox", Label: "Kotak Masuk Instagram DM", Category: "inbox", Mode: "inbox", Phase: 6},
	{ID: "gmail_thread", Label: "Email Thread (Gmail)", Category: "corpo", Mode: "corpo", Phase: 6},
	{ID: "teams_work_chat", Label: "Work Chat (Microsoft Teams)", Category: "corpo", Mode: "corpo", Phase: 6},
	{ID: "upload_image", Label: "Upload Foto Langsung", Category: "narration", Mode: "image", Phase: 4},
	{ID: "photo_collage", Label: "Kolase Foto (2-4 Grid)", Category: "narration", Mode: "image", Phase: 4},
	{ID: "cover_title", Label: "Kartu Judul / Cover Part", Category: "narration", Mode: "cover", Phase: 4},
	{ID: "wa_status", Label: "Status WhatsApp", Category: "story", Mode: "story", Phase: 7},
	{ID: "bumble_swipe", Label: "Bumble Kartu Swipe", Category: "dating", Mode: "dating", Phase: 7},
	{ID: "bumble_match", Label: "Bumble It's a Match", Category: "dating", Mode: "dating", Phase: 7},
	{ID: "bumble_chat", Label: "Bumble Chat", Category: "chat", Mode: "chat", Phase: 7},
	{ID: "x_dm", Label: "X / Twitter DM", Category: "chat", Mode: "chat", Phase: 7},
	{ID: "x_dm_inbox", Label: "Kotak Masuk DM X", Category: "inbox", Mode: "inbox", Phase: 7},
	{ID: "x_home", Label: "Beranda X (Multi-Post)", Category: "post", Mode: "post", Phase: 7},
	{ID: "google_search", Label: "Pencarian Google", Category: "search", Mode: "search", Phase: 7},
}

var SkinAliases = map[string]string{
	"imessage_ios26": "imessage_glass",
	"twitter_x":      "twitter",
	"ig_post":        "instagram",
	"notes_light":    "light",
	"notes_dark":     "dark",
	"novel_paper":    "paper",
	"photo_canvas":   "creative_bg",
	"group_call":     "group_facetime",
}

var BannedSkins = []string{
	"bank_transfer", "bri_transfer", "bca_transfer", "mandiri_transfer",
	"bni_transfer", "bsi_transfer", "gopay_transfer", "ovo_transfer",
	"dana_transfer", "shopeepay_transfer", "qris_receipt", "payment_receipt",
	"ktp", "sim", "paspor", "surat_resmi", "medical_record", "police_report",
}

var bannedKeywords = []string{
	"transfer", "receipt", "struk", "ktp", "paspor", "rekening",
	"invoice_resmi", "surat_resmi", "sim_",
}

var AspectRatios = map[string]AspectRatioSpec{
	"4:5":  {Width: 1080, Height: 1350, LogicalWidth: 540, LogicalHeight: 675, Label: "4:5 Portrait (IG Carousel)"},
	"1:1":  {Width: 1080, Height: 1080, LogicalWidth: 540, LogicalHeight: 540, Label: "1:1 Square"},
	"3:4":  {Width: 1080, Height: 1440, LogicalWidth: 540, LogicalHeight: 720, Label: "3:4 Tall Portrait"},
	"9:16": {Width: 1080, Height: 1920, LogicalWidth: 540, LogicalHeight: 960, Label: "9:16 Story"},
}

var Limits = SchemaLimits{
	MaxPanelsPerEpisode:    100,
	MaxCharactersPerSeries: 40,
	MaxMessagesPerPanel:    40,
	MaxRepliesPerPanel:     20,
	MaxNotificationsPanel:  8,
	MaxPhotosPerPanel:      6,
	MaxWatermarkLen:        48,
	MaxTextLen:             2000,
	MaxOutlineLen:          5000,
	MaxDocBytes:            262144,
	MaxSlideBytes:          2097152,
}

var Tokens = DesignTokens{
	LogicalWidth: 540,
	PixelRatio:   2.0,
	OutputWidth:  1080,
	SafeInset:    30,
	FontFamily:   "Inter",
	StatusBar:    StatusBarTokens{Height: 44, IconSize: 14},
	BubbleRadius: BubbleRadiusTokens{Primary: 18, Grouped: 6},
	Typography: map[string]TypographyToken{
		"header_name":    {Size: 16, LineHeight: 20, Weight: 600},
		"header_sub":     {Size: 12, LineHeight: 15, Weight: 400},
		"bubble_body":    {Size: 15.5, LineHeight: 21, Weight: 400},
		"meta_time":      {Size: 11.5, LineHeight: 14, Weight: 400},
		"post_body":      {Size: 16, LineHeight: 22, Weight: 400},
		"narration_body": {Size: 17, LineHeight: 27, Weight: 400},
		"watermark":      {Size: 11, LineHeight: 14, Weight: 600},
	},
	Palette: map[string]map[string]map[string]string{
		"imessage_glass": {
			"light": {"bg": "#FFFFFF", "headerBg": "#F8FAFC", "meBubble": "#007AFF", "meText": "#FFFFFF", "otherBubble": "#E9E9EB", "otherText": "#111827", "subText": "#64748B"},
			"dark":  {"bg": "#000000", "headerBg": "#121214", "meBubble": "#0A84FF", "meText": "#FFFFFF", "otherBubble": "#262629", "otherText": "#F8FAFC", "subText": "#94A3B8"},
		},
		"imessage": {
			"light": {"bg": "#FFFFFF", "headerBg": "#F9FAFB", "meBubble": "#007AFF", "meText": "#FFFFFF", "otherBubble": "#E5E5EA", "otherText": "#111827", "subText": "#6B7280"},
			"dark":  {"bg": "#0B0B0D", "headerBg": "#141416", "meBubble": "#0A84FF", "meText": "#FFFFFF", "otherBubble": "#262629", "otherText": "#F9FAFB", "subText": "#9CA3AF"},
		},
		"whatsapp": {
			"light": {"bg": "#EFEAE2", "headerBg": "#F7F8FA", "meBubble": "#D9FDD3", "meText": "#111B21", "otherBubble": "#FFFFFF", "otherText": "#111B21", "subText": "#667781"},
			"dark":  {"bg": "#0B141A", "headerBg": "#1F2C34", "meBubble": "#005C4B", "meText": "#E9EDEF", "otherBubble": "#202C33", "otherText": "#E9EDEF", "subText": "#8696A0"},
		},
		"ig_dm": {
			"light": {"bg": "#FFFFFF", "headerBg": "#FFFFFF", "meBubble": "#7C3AED", "meText": "#FFFFFF", "otherBubble": "#EFEFEF", "otherText": "#111827", "subText": "#737373"},
			"dark":  {"bg": "#000000", "headerBg": "#0A0A0A", "meBubble": "#7C3AED", "meText": "#FFFFFF", "otherBubble": "#262626", "otherText": "#FAFAFA", "subText": "#A3A3A3"},
		},
		"line": {
			"light": {"bg": "#7494C0", "headerBg": "#273142", "meBubble": "#8CE26F", "meText": "#111827", "otherBubble": "#FFFFFF", "otherText": "#111827", "subText": "#E2E8F0"},
			"dark":  {"bg": "#1A2230", "headerBg": "#111827", "meBubble": "#06C755", "meText": "#FFFFFF", "otherBubble": "#2A3441", "otherText": "#F8FAFC", "subText": "#94A3B8"},
		},
		"telegram": {
			"light": {"bg": "#DCE6F2", "headerBg": "#517DA2", "meBubble": "#EFFDDE", "meText": "#0F172A", "otherBubble": "#FFFFFF", "otherText": "#0F172A", "subText": "#E2E8F0"},
			"dark":  {"bg": "#0E1621", "headerBg": "#17212B", "meBubble": "#2B5278", "meText": "#F8FAFC", "otherBubble": "#182533", "otherText": "#F8FAFC", "subText": "#708499"},
		},
		"messenger": {
			"light": {"bg": "#FFFFFF", "headerBg": "#FFFFFF", "meBubble": "#0084FF", "meText": "#FFFFFF", "otherBubble": "#F0F2F5", "otherText": "#050505", "subText": "#65676B"},
			"dark":  {"bg": "#000000", "headerBg": "#121212", "meBubble": "#0084FF", "meText": "#FFFFFF", "otherBubble": "#242526", "otherText": "#E4E6EB", "subText": "#B0B3B8"},
		},
		"discord": {
			"light": {"bg": "#313338", "headerBg": "#2B2D31", "meBubble": "#383A40", "meText": "#DBDEE1", "otherBubble": "#313338", "otherText": "#DBDEE1", "subText": "#949BA4"},
			"dark":  {"bg": "#1E1F22", "headerBg": "#2B2D31", "meBubble": "#2B2D31", "meText": "#F2F3F5", "otherBubble": "#1E1F22", "otherText": "#F2F3F5", "subText": "#949BA4"},
		},
		"kakao": {
			"light": {"bg": "#BACEE0", "headerBg": "#A9BDCE", "meBubble": "#FEE500", "meText": "#191919", "otherBubble": "#FFFFFF", "otherText": "#191919", "subText": "#475569"},
			"dark":  {"bg": "#1A1D21", "headerBg": "#22262B", "meBubble": "#FEE500", "meText": "#191919", "otherBubble": "#2C3035", "otherText": "#F1F5F9", "subText": "#9CA3AF"},
		},
		"bumble_chat": {
			"light": {"bg": "#FFFFFF", "headerBg": "#FFFFFF", "meBubble": "#FFC629", "meText": "#1A1A1A", "otherBubble": "#F3F4F6", "otherText": "#111827", "subText": "#6B7280"},
			"dark":  {"bg": "#121212", "headerBg": "#1A1A1A", "meBubble": "#FFC629", "meText": "#1A1A1A", "otherBubble": "#262626", "otherText": "#F3F4F6", "subText": "#9CA3AF"},
		},
		"x_dm": {
			"light": {"bg": "#FFFFFF", "headerBg": "#FFFFFF", "meBubble": "#1D9BF0", "meText": "#FFFFFF", "otherBubble": "#EFF3F4", "otherText": "#0F1419", "subText": "#536471"},
			"dark":  {"bg": "#000000", "headerBg": "#000000", "meBubble": "#1D9BF0", "meText": "#FFFFFF", "otherBubble": "#2F3336", "otherText": "#E7E9EA", "subText": "#71767B"},
		},
		"twitter": {
			"light": {"bg": "#FFFFFF", "cardBg": "#FFFFFF", "text": "#0F1419", "subText": "#536471", "accent": "#1D9BF0", "border": "#EFF3F4"},
			"dark":  {"bg": "#000000", "cardBg": "#16181C", "text": "#E7E9EA", "subText": "#71767B", "accent": "#1D9BF0", "border": "#2F3336"},
		},
		"threads_post": {
			"light": {"bg": "#FFFFFF", "cardBg": "#FFFFFF", "text": "#101010", "subText": "#777777", "accent": "#101010", "border": "#E5E7EB"},
			"dark":  {"bg": "#101010", "cardBg": "#181818", "text": "#F5F5F5", "subText": "#777777", "accent": "#FFFFFF", "border": "#2D2D2D"},
		},
		"instagram": {
			"light": {"bg": "#FFFFFF", "cardBg": "#FFFFFF", "text": "#000000", "subText": "#737373", "accent": "#E1306C", "border": "#DBDBDB"},
			"dark":  {"bg": "#000000", "cardBg": "#121212", "text": "#FAFAFA", "subText": "#A8A8A8", "accent": "#E1306C", "border": "#262626"},
		},
		"facebook": {
			"light": {"bg": "#F0F2F5", "cardBg": "#FFFFFF", "text": "#050505", "subText": "#65676B", "accent": "#1877F2", "border": "#CED0D4"},
			"dark":  {"bg": "#18191A", "cardBg": "#242526", "text": "#E4E6EB", "subText": "#B0B3B8", "accent": "#2D88FF", "border": "#3A3B3C"},
		},
		"tiktok_post": {
			"light": {"bg": "#0F0F12", "cardBg": "#16161A", "text": "#FFFFFF", "subText": "#CBD5E1", "accent": "#FE2C55", "border": "#27272A"},
			"dark":  {"bg": "#0F0F12", "cardBg": "#16161A", "text": "#FFFFFF", "subText": "#CBD5E1", "accent": "#FE2C55", "border": "#27272A"},
		},
		"notes": {
			"light":          {"bg": "#FFFDF7", "text": "#1C1917", "accent": "#EAB308", "line": "#E7E5E4"},
			"dark":           {"bg": "#18181B", "text": "#F4F4F5", "accent": "#FBBF24", "line": "#27272A"},
			"sticky_yellow":  {"bg": "#FEF08A", "text": "#422006", "accent": "#CA8A04", "line": "#FDE047"},
			"paper":          {"bg": "#FBF7F0", "text": "#292524", "accent": "#9A3412", "line": "#E7DEC8"},
			"ruled_paper":    {"bg": "#FFFFFF", "text": "#1E293B", "accent": "#EF4444", "line": "#BFDBFE"},
			"kraft_paper":    {"bg": "#D6B78D", "text": "#2E1E0F", "accent": "#78350F", "line": "#C09A6B"},
			"crumpled_paper": {"bg": "#F8FAFC", "text": "#1E293B", "accent": "#475569", "line": "#CBD5E1"},
		},
	},
}

var (
	knownModesMap  map[string]bool
	knownSkinsMap  map[string]SkinDefinition
	bannedSkinsMap map[string]bool
)

func init() {
	knownModesMap = make(map[string]bool, len(PanelModes))
	for _, m := range PanelModes {
		knownModesMap[m] = true
	}
	knownSkinsMap = make(map[string]SkinDefinition, len(Skins))
	for _, s := range Skins {
		knownSkinsMap[s.ID] = s
	}
	bannedSkinsMap = make(map[string]bool, len(BannedSkins))
	for _, b := range BannedSkins {
		bannedSkinsMap[b] = true
	}
}

func NormalizeSkin(skin string) string {
	s := strings.ToLower(strings.TrimSpace(skin))
	if alias, ok := SkinAliases[s]; ok {
		return alias
	}
	return s
}

func IsBannedSkin(skin string) bool {
	s := strings.ToLower(strings.TrimSpace(skin))
	if bannedSkinsMap[s] {
		return true
	}
	for _, kw := range bannedKeywords {
		if strings.Contains(s, kw) {
			return true
		}
	}
	return false
}

func LookupSkin(skin string) (SkinDefinition, bool) {
	norm := NormalizeSkin(skin)
	def, ok := knownSkinsMap[norm]
	return def, ok
}

func IsValidMode(mode string) bool {
	return knownModesMap[strings.ToLower(strings.TrimSpace(mode))]
}

func ResolveAspectRatio(ratio string) (AspectRatioSpec, bool) {
	r := strings.TrimSpace(ratio)
	if r == "" {
		r = DefaultAspectRatio
	}
	spec, ok := AspectRatios[r]
	return spec, ok
}

func SchemaPayload() map[string]interface{} {
	return map[string]interface{}{
		"format_version":       CurrentFormatVersion,
		"default_watermark":    DefaultWatermark,
		"default_aspect_ratio": DefaultAspectRatio,
		"categories":           Categories,
		"panel_modes":          PanelModes,
		"skins":                Skins,
		"skin_aliases":         SkinAliases,
		"banned_skins":         BannedSkins,
		"aspect_ratios":        AspectRatios,
		"limits":               Limits,
		"tokens":               Tokens,
	}
}

