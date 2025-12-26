package aiauthor

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"regexp"
	"strings"

	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/modernau"
)

type CompileOptions struct {
	InsertMode, AnchorSceneID, IDPrefix, DefaultRatio string
	AnchorChoiceIndex                                 *int
	AllowedCast, AllowedMedia                         map[string]bool
	CastAliases                                       map[string]string
}
type CompileResult struct {
	Document      json.RawMessage
	AddedSceneIDs []string
}

var ErrAmbiguousAnchor = errors.New("Pilih satu cabang atau adegan tujuan sebelum menerapkan hasil AI.")

func decodeProposal(raw json.RawMessage, target any) error {
	if len(raw) > 256<<10 {
		return ErrInvalidOutput
	}
	decoder := json.NewDecoder(bytes.NewReader(raw))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(target); err != nil {
		return ErrInvalidOutput
	}
	if decoder.Decode(new(any)) != io.EOF {
		return ErrInvalidOutput
	}
	return nil
}

var aiMediaKeys = map[string]bool{"imageurl": true, "image": true, "avatarurl": true, "avatar": true, "wallpaperurl": true, "musiccover": true, "bgimage": true, "backgroundimage": true, "photo": true, "photourl": true, "thumbnailurl": true, "bannerurl": true, "coverurl": true, "targetavatarurl": true, "hostavatarurl": true, "cohostavatarurl": true, "mediaurl": true, "frontcameraurl": true, "mainmediaurl": true, "cohostmediaurl": true, "url": true, "r2key": true, "frontimage": true, "backimage": true, "coverimage": true, "audiourl": true, "videourl": true}

func mediaKey(key string) string { return strings.ReplaceAll(strings.ToLower(key), "_", "") }
func checkGeneratedFields(value any, opts CompileOptions) error {
	switch v := value.(type) {
	case map[string]any:
		for key, item := range v {
			if key == "__proto__" || key == "prototype" || key == "constructor" {
				return ErrInvalidOutput
			}
			if aiMediaKeys[mediaKey(key)] {
				if ref, ok := item.(string); ok && ref != "" && !opts.AllowedMedia[ref] {
					return errors.New("AI memakai media yang belum dipilih dari aset cerita.")
				}
			}
			if mediaKey(key) == "images" || mediaKey(key) == "photos" {
				for _, element := range array(item) {
					if ref, ok := element.(string); ok && ref != "" && !opts.AllowedMedia[ref] {
						return errors.New("AI memakai gambar yang belum disetujui.")
					}
				}
			}
			if err := checkGeneratedFields(item, opts); err != nil {
				return err
			}
		}
	case []any:
		for _, item := range v {
			if err := checkGeneratedFields(item, opts); err != nil {
				return err
			}
		}
	}
	return nil
}
func approvedCast(key string, allowed map[string]bool) bool {
	return key == "" || key == "me" || key == "them" || key == "self" || key == "reader" || key == "system" || key == "narrator" || allowed[key]
}
func resolveCastAlias(key string, allowed map[string]bool, aliases map[string]string) string {
	trimmed := strings.TrimSpace(key)
	if trimmed == "" || approvedCast(trimmed, allowed) || len(aliases) == 0 {
		return trimmed
	}
	lower := strings.ToLower(strings.TrimPrefix(trimmed, "@"))
	if canonical, ok := aliases[lower]; ok && canonical != "" {
		return canonical
	}
	if canonical, ok := aliases[strings.ToLower(trimmed)]; ok && canonical != "" {
		return canonical
	}
	return trimmed
}

func resolveClassicCastRefs(value any, allowed map[string]bool, aliases map[string]string) {
	if len(aliases) == 0 {
		return
	}
	switch v := value.(type) {
	case map[string]any:
		for k, item := range v {
			lowerK := strings.ReplaceAll(strings.ToLower(k), "_", "")
			switch lowerK {
			case "contactid", "senderid", "authorid", "charkey", "characterkey", "sender":
				if s, ok := item.(string); ok {
					v[k] = resolveCastAlias(s, allowed, aliases)
				}
			case "participants":
				if arr, ok := item.([]any); ok {
					for i, elem := range arr {
						if s, isStr := elem.(string); isStr {
							arr[i] = resolveCastAlias(s, allowed, aliases)
						} else {
							resolveClassicCastRefs(elem, allowed, aliases)
						}
					}
				}
			default:
				resolveClassicCastRefs(item, allowed, aliases)
			}
		}
	case []any:
		for _, item := range v {
			resolveClassicCastRefs(item, allowed, aliases)
		}
	}
}

func CompileClassic(raw json.RawMessage, opts CompileOptions) ([]*classic.NormalizedPanel, error) {
	var candidate struct {
		Panels []struct {
			ID      string          `json:"id"`
			Title   string          `json:"title"`
			Skin    string          `json:"skin"`
			Mode    string          `json:"mode"`
			Doc     json.RawMessage `json:"doc"`
			DocJSON json.RawMessage `json:"doc_json"`
		} `json:"panels"`
	}
	if err := decodeProposal(raw, &candidate); err != nil {
		return nil, err
	}
	if len(candidate.Panels) == 0 || len(candidate.Panels) > 12 {
		return nil, ErrInvalidOutput
	}
	output := make([]*classic.NormalizedPanel, 0, len(candidate.Panels))
	for _, panel := range candidate.Panels {
		document := panel.Doc
		if len(document) == 0 {
			document = panel.DocJSON
		}
		var object map[string]any
		if json.Unmarshal(document, &object) != nil || object == nil {
			return nil, ErrInvalidOutput
		}
		for _, reserved := range []string{"panel_uid", "client_uid", "source_kind", "doc_hash", "render_r2_key", "rendered_doc_hash"} {
			if _, ok := object[reserved]; ok {
				return nil, ErrInvalidOutput
			}
		}
		if opts.DefaultRatio != "" {
			object["aspectRatio"] = opts.DefaultRatio
		}
		resolveClassicCastRefs(object, opts.AllowedCast, opts.CastAliases)
		for _, row := range array(object["messages"]) {
			message, ok := row.(map[string]any)
			if !ok {
				return nil, ErrInvalidOutput
			}
			sender := text(message["senderId"])
			if sender == "" {
				sender = text(message["sender"])
			}
			if !approvedCast(sender, opts.AllowedCast) {
				return nil, errors.New("Pengirim pesan AI belum ada pada pemeran cerita.")
			}
			if side, exists := message["isMe"]; exists {
				if _, ok := side.(bool); !ok {
					return nil, ErrInvalidOutput
				}
			} else {
				message["isMe"] = sender == "me" || sender == "self"
			}
		}
		if err := checkGeneratedFields(object, opts); err != nil {
			return nil, err
		}
		document, _ = json.Marshal(object)
		normalized, err := classic.ValidateAndNormalizePanel(context.Background(), classic.PanelInput{Mode: panel.Mode, Skin: panel.Skin, SourceKind: "studio", DocJSON: document}, nil)
		if err != nil {
			return nil, err
		}
		if skin, ok := classic.LookupSkin(normalized.Skin); !ok || skin.Mode != normalized.Mode {
			return nil, errors.New("Jenis panel dan skin hasil AI belum selaras. Susun ulang proposal agar dapat dirender dengan benar.")
		}
		for _, key := range normalized.CastRefs {
			if !approvedCast(key, opts.AllowedCast) {
				return nil, errors.New("Tokoh hasil AI belum ada pada pemeran seri. Tambahkan atau pilih tokoh yang sudah disetujui.")
			}
		}
		output = append(output, normalized)
	}
	return output, nil
}

var aiIDPattern = regexp.MustCompile(`^[A-Za-z0-9_-]{1,64}$`)
var sceneFields = map[string]bool{"id": true, "type": true, "title": true, "contact": true, "sender": true, "caller": true, "caller_avatar": true, "side": true, "is_me": true, "app": true, "next": true, "photo": true, "avatar": true, "audio_url": true, "video_url": true, "image_url": true, "transcript": true, "declined_text": true, "title_text": true, "note_id": true, "passcode": true, "unlock_code": true, "code": true, "hint": true, "mail": true, "ending_id": true, "target": true, "summary": true, "presentation": true, "delay_ms": true, "text": true, "dialogue": true, "content": true, "note_text": true, "post_text": true, "drafts": true, "options": true, "messages": true, "choices": true, "atmosphere": true, "caption": true, "subtitle": true, "timestamp": true, "time": true, "duration": true, "handle": true, "name": true, "author": true, "description": true}

func isEnding(scene map[string]any) bool {
	return text(scene["type"]) == "ending" || text(scene["type"]) == "blackout"
}

// normalizeModernSceneAliases maps common LLM field aliases onto canonical
// Modern Studio fields before validation, keeping all authored text intact.
func normalizeModernSceneAliases(scene map[string]any) {
	if text(scene["type"]) == "" && text(scene["scene_type"]) != "" {
		scene["type"] = text(scene["scene_type"])
	}
	if _, hasMessages := scene["messages"]; !hasMessages {
		if lines, ok := scene["lines"].([]any); ok && len(lines) > 0 {
			scene["messages"] = lines
		}
	}
	if _, hasChoices := scene["choices"]; !hasChoices {
		if opts, ok := scene["options"].([]any); ok && len(opts) > 0 {
			converted := make([]any, 0, len(opts))
			for _, raw := range opts {
				if m, ok := raw.(map[string]any); ok {
					converted = append(converted, m)
				} else if s, ok := raw.(string); ok && strings.TrimSpace(s) != "" {
					converted = append(converted, map[string]any{"text": strings.TrimSpace(s)})
				}
			}
			if len(converted) > 0 {
				scene["choices"] = converted
			}
		}
	}
	if text(scene["note_text"]) == "" {
		for _, alias := range []string{"note", "unlocked_text", "note_body"} {
			if s := text(scene[alias]); s != "" {
				scene["note_text"] = s
				break
			}
		}
	}
	if text(scene["title"]) == "" && text(scene["note_title"]) != "" {
		scene["title"] = text(scene["note_title"])
	}
	if text(scene["contact"]) == "" {
		if recipient := text(scene["recipient"]); recipient != "" {
			scene["contact"] = recipient
		}
	}
	normalizeMessageList := func(raw any) {
		for _, item := range array(raw) {
			msgObj := object(item)
			if msgObj == nil {
				continue
			}
			if text(msgObj["sender"]) == "" {
				for _, k := range []string{"senderId", "sender_id", "speaker", "author", "from"} {
					if v := text(msgObj[k]); v != "" {
						msgObj["sender"] = v
						delete(msgObj, k)
						break
					}
				}
			}
			if text(msgObj["text"]) == "" {
				for _, k := range []string{"content", "message", "body", "dialogue"} {
					if v := text(msgObj[k]); v != "" {
						msgObj["text"] = v
						break
					}
				}
			}
		}
	}
	normalizeMessageList(scene["messages"])
	normalizeMessageList(scene["transcript"])
	for _, item := range array(scene["choices"]) {
		choice := object(item)
		if choice == nil {
			continue
		}
		if text(choice["text"]) == "" {
			for _, k := range []string{"label", "title", "button_text", "reply", "option"} {
				if v := text(choice[k]); v != "" {
					choice["text"] = v
					break
				}
			}
		}
		if text(choice["to"]) == "" {
			for _, k := range []string{"next", "target", "target_id", "next_scene", "scene_id"} {
				if v := text(choice[k]); v != "" {
					choice["to"] = v
					break
				}
			}
		}
		normalizeMessageList(choice["responses"])
	}
}

func resolveModernCastValue(val string, allowed map[string]bool) (string, bool) {
	trimmed := strings.TrimSpace(val)
	if trimmed == "" {
		return "", true
	}
	check := func(candidate string) bool {
		c := strings.TrimSpace(candidate)
		if c == "" {
			return false
		}
		return approvedCast(c, allowed) || approvedCast(strings.ToLower(strings.TrimPrefix(c, "@")), allowed)
	}
	if check(trimmed) {
		return trimmed, true
	}
	// Strip parenthetical role annotations like "Rani (me)" or "Dimas (companion)".
	if idx := strings.Index(trimmed, "("); idx > 0 {
		base := strings.TrimSpace(trimmed[:idx])
		if check(base) {
			return base, true
		}
	}
	switch strings.ToLower(trimmed) {
	case "owner", "aku", "kamu", "saya", "user", "reader", "protagonist":
		return "me", true
	case "companion", "partner", "lawan bicara", "narrator", "narator", "system", "sistem":
		return "them", true
	}
	return trimmed, false
}
func CompileModern(current, proposal json.RawMessage, opts CompileOptions) (*CompileResult, error) {
	var doc map[string]any
	if json.Unmarshal(current, &doc) != nil || doc == nil {
		return nil, ErrInvalidOutput
	}
	if !aiIDPattern.MatchString(opts.IDPrefix) {
		return nil, ErrInvalidOutput
	}
	var candidate struct {
		Scenes []map[string]any `json:"scenes"`
	}
	if err := decodeProposal(proposal, &candidate); err != nil {
		return nil, err
	}
	if len(candidate.Scenes) == 0 || len(candidate.Scenes) > 12 {
		return nil, ErrInvalidOutput
	}
	extracted, err := ExtractModern(current)
	if err != nil {
		return nil, err
	}
	if opts.InsertMode != "append" && opts.InsertMode != "replace_empty" {
		return nil, ErrInvalidOutput
	}
	if opts.InsertMode == "replace_empty" && !extracted.Empty {
		return nil, errors.New("Draf sudah berisi cerita. Gunakan Tambahkan agar karya lama tetap aman.")
	}
	script := object(doc["script"])
	flow := object(script["flow"])
	oldScenes := array(flow["scenes"])
	if len(oldScenes) == 0 && !extracted.Empty {
		return nil, errors.New("Cerita lama masih memakai checkpoint. Buka dan simpan di Studio terlebih dahulu sebelum menambahkan hasil AI.")
	}
	oldByID := map[string]map[string]any{}
	for _, item := range oldScenes {
		scene := object(item)
		oldByID[text(scene["id"])] = scene
	}
	allowed := map[string]bool{}
	knownNotes := map[string]bool{}
	for _, notes := range []any{object(object(doc["phone"])["apps"])["notes"], script["notes"]} {
		for index, item := range array(notes) {
			note := object(item)
			id := text(note["id"])
			if n, ok := note["id"].(float64); ok {
				id = fmt.Sprintf("%.0f", n)
			}
			if id == "" {
				id = fmt.Sprint(index + 1)
			}
			knownNotes[id] = true
		}
	}
	for _, item := range oldScenes {
		sc := object(item)
		st := modernau.CanonicalSceneType(text(sc["type"]))
		if st == "note_unlock" || st == "write_note" {
			if nid := text(sc["note_id"]); nid != "" {
				knownNotes[nid] = true
			}
		}
	}
	for key, value := range opts.AllowedCast {
		allowed[key] = value
	}
	for _, value := range modernCharacters(object(doc["phone"])["characters"]) {
		character := object(value)
		for _, key := range []string{"id", "key", "char_key", "name", "handle"} {
			if id := text(character[key]); id != "" {
				allowed[id] = true
				allowed[strings.ToLower(id)] = true
				allowed[strings.TrimPrefix(id, "@")] = true
				allowed[strings.ToLower(strings.TrimPrefix(id, "@"))] = true
			}
		}
	}
	newIDs := map[string]string{}
	added := make([]string, 0, len(candidate.Scenes))
	for index, scene := range candidate.Scenes {
		normalizeModernSceneAliases(scene)
		// Run security checks across ALL keys (including auxiliary ones) before
		// stripping unrecognized non-schema metadata keys.
		if err := checkGeneratedFields(scene, opts); err != nil {
			return nil, err
		}
		for key := range scene {
			if !sceneFields[key] {
				delete(scene, key)
			}
		}
		kind := modernau.CanonicalSceneType(text(scene["type"]))
		if !modernau.IsKnownSceneType(kind) {
			return nil, errors.New("Jenis adegan AI belum didukung Studio.")
		}
		scene["type"] = kind
		if app := text(scene["app"]); app != "" && app != "x" {
			if _, ok := modernau.KnownApps[app]; !ok {
				return nil, errors.New("Aplikasi pada hasil AI belum didukung reader.")
			}
		}
		if kind == "note_unlock" {
			id := text(scene["note_id"])
			if id == "" {
				id = "1"
			}
			if !knownNotes[id] {
				if len(knownNotes) == 0 {
					// When the episode has no pre-existing phone notes at all, degrade
					// a model-suggested note_unlock into write_note so the author's
					// drafted note content is preserved instead of failing the job.
					kind = "write_note"
					scene["type"] = kind
					if text(scene["note_text"]) == "" && text(scene["text"]) != "" {
						scene["note_text"] = text(scene["text"])
					}
					delete(scene, "passcode")
					delete(scene, "unlock_code")
				} else {
					return nil, errors.New("Catatan yang akan dibuka belum tersedia. Buat catatan di aplikasi Notes terlebih dahulu.")
				}
			}
		}
		if (kind == "photo" || kind == "image" || kind == "send_photo") && len(opts.AllowedMedia) == 0 && text(scene["photo"]) == "" && text(scene["image_url"]) == "" {
			// When the episode has no uploaded story media yet and the model did
			// not invent an external URL, degrade the empty photo beat into narasi
			// so the written narrative/caption is preserved for author review.
			fallbackText := text(scene["text"])
			if fallbackText == "" {
				fallbackText = text(scene["caption"])
			}
			if fallbackText == "" {
				fallbackText = text(scene["description"])
			}
			if fallbackText == "" {
				fallbackText = text(scene["title"])
			}
			if fallbackText != "" {
				kind = "narasi"
				scene["type"] = kind
				scene["text"] = fallbackText
			}
		}
		for _, field := range []string{"sender", "contact", "caller"} {
			val := text(scene[field])
			if val == "" {
				continue
			}
			resolved, ok := resolveModernCastValue(val, allowed)
			if !ok {
				return nil, errors.New("Tokoh pada adegan AI belum disetujui pada pemeran cerita.")
			}
			scene[field] = resolved
		}
		for _, message := range array(scene["messages"]) {
			msgObj := object(message)
			if msgObj == nil {
				continue
			}
			val := text(msgObj["sender"])
			resolved, ok := resolveModernCastValue(val, allowed)
			if !ok {
				return nil, errors.New("Pengirim pesan AI belum ada pada pemeran cerita.")
			}
			msgObj["sender"] = resolved
		}
		for _, choiceRaw := range array(scene["choices"]) {
			choiceObj := object(choiceRaw)
			if choiceObj == nil {
				continue
			}
			for _, respRaw := range array(choiceObj["responses"]) {
				respObj := object(respRaw)
				if respObj == nil {
					continue
				}
				val := text(respObj["sender"])
				if val == "" {
					respObj["sender"] = "them"
					continue
				}
				resolved, ok := resolveModernCastValue(val, allowed)
				if !ok {
					return nil, errors.New("Pengirim balasan pilihan AI belum ada pada pemeran cerita.")
				}
				respObj["sender"] = resolved
			}
		}
		id := text(scene["id"])
		if id == "" {
			id = fmt.Sprintf("n%d", index+1)
		}
		if !aiIDPattern.MatchString(id) || newIDs[id] != "" {
			return nil, errors.New("ID adegan AI kosong, berulang, atau tidak valid.")
		}
		fresh := "ai_" + opts.IDPrefix + "_" + id
		if len(fresh) > 128 || oldByID[fresh] != nil {
			return nil, errors.New("ID adegan berbenturan. Susun proposal baru.")
		}
		newIDs[id] = fresh
		added = append(added, fresh)
		scene["id"] = fresh
	}
	// Identify one edge. Existing branch alternatives and endpoint metadata stay untouched.
	suffix := ""
	var edge map[string]any
	edgeField := "next"
	setStart := false
	start := text(flow["start"])
	if start == "" && len(oldScenes) > 0 {
		start = text(object(oldScenes[0])["id"])
	}
	if opts.InsertMode == "replace_empty" || len(oldScenes) == 0 {
		oldScenes = []any{}
		setStart = true
	} else {
		anchor := oldByID[opts.AnchorSceneID]
		if anchor == nil {
			return nil, ErrAmbiguousAnchor
		}
		if isEnding(anchor) {
			incoming := []struct {
				node  map[string]any
				field string
			}{}
			for _, item := range oldScenes {
				scene := object(item)
				if text(scene["next"]) == opts.AnchorSceneID {
					incoming = append(incoming, struct {
						node  map[string]any
						field string
					}{scene, "next"})
				}
				for _, item := range array(scene["choices"]) {
					choice := object(item)
					if text(choice["to"]) == opts.AnchorSceneID {
						incoming = append(incoming, struct {
							node  map[string]any
							field string
						}{choice, "to"})
					}
				}
			}
			if len(incoming) == 1 {
				edge = incoming[0].node
				edgeField = incoming[0].field
			} else if len(incoming) == 0 && start == opts.AnchorSceneID {
				setStart = true
			} else {
				return nil, ErrAmbiguousAnchor
			}
			suffix = opts.AnchorSceneID
		} else if choices := array(anchor["choices"]); len(choices) > 0 {
			if opts.AnchorChoiceIndex == nil || *opts.AnchorChoiceIndex < 0 || *opts.AnchorChoiceIndex >= len(choices) {
				return nil, ErrAmbiguousAnchor
			}
			edge = object(choices[*opts.AnchorChoiceIndex])
			edgeField = "to"
			suffix = text(edge[edgeField])
		} else {
			if opts.AnchorChoiceIndex != nil {
				return nil, ErrAmbiguousAnchor
			}
			edge = anchor
			suffix = text(anchor["next"])
		}
	}
	terminalCount := 0
	for index, scene := range candidate.Scenes {
		originalNext := text(scene["next"])
		linkedSuffix := false
		if suffix != "" && originalNext == suffix {
			linkedSuffix = true
			terminalCount++
		} else if originalNext != "" {
			next := newIDs[originalNext]
			if next == "" {
				return nil, errors.New("Tujuan adegan AI tidak ada pada proposal.")
			}
			scene["next"] = next
		}
		choices := array(scene["choices"])
		for _, item := range choices {
			choice := object(item)
			rawTo := text(choice["to"])
			var target string
			if rawTo == "" {
				if index+1 < len(candidate.Scenes) {
					target = added[index+1]
				} else if suffix != "" {
					target = suffix
					terminalCount++
				}
			} else if suffix != "" && rawTo == suffix {
				target = suffix
				terminalCount++
			} else {
				target = newIDs[rawTo]
			}
			if target == "" || text(choice["text"]) == "" {
				return nil, errors.New("Pilihan AI harus mempunyai teks dan tujuan yang valid.")
			}
			choice["to"] = target
		}
		if len(choices) == 0 && !linkedSuffix && originalNext == "" {
			if isEnding(scene) {
				if suffix != "" {
					scene["type"] = "narasi"
					if index+1 < len(candidate.Scenes) {
						scene["next"] = added[index+1]
					} else {
						scene["next"] = suffix
						terminalCount++
					}
				} else {
					terminalCount++
				}
			} else if index+1 < len(candidate.Scenes) {
				scene["next"] = added[index+1]
			} else {
				terminalCount++
				if suffix != "" {
					scene["next"] = suffix
				}
			}
		}
		switch text(scene["type"]) {
		case "chat":
			hasContent := text(scene["text"]) != "" || text(scene["dialogue"]) != "" || text(scene["content"]) != ""
			for _, item := range array(scene["messages"]) {
				message := object(item)
				if text(message["text"]) != "" || text(message["media_url"]) != "" {
					hasContent = true
				}
			}
			if !hasContent {
				return nil, errors.New("Percakapan AI belum berisi pesan.")
			}
		case "choice", "reply_choices":
			if len(choices) == 0 {
				return nil, errors.New("Adegan pilihan AI belum berisi opsi.")
			}
		case "photo", "image", "send_photo":
			if text(scene["photo"]) == "" && text(scene["image_url"]) == "" {
				return nil, errors.New("Pilih gambar dari aset cerita untuk adegan foto.")
			}
		case "call", "incoming_call", "facetime":
			hasTranscript := text(scene["transcript"]) != ""
			for _, item := range array(scene["transcript"]) {
				if text(object(item)["text"]) != "" {
					hasTranscript = true
				}
			}
			if !hasTranscript && text(scene["audio_url"]) == "" && text(scene["video_url"]) == "" && text(scene["text"]) == "" {
				return nil, errors.New("Panggilan AI belum mempunyai percakapan atau media.")
			}
		}
	}
	if terminalCount == 0 {
		return nil, errors.New("Alur hasil AI berputar tanpa adegan lanjutan atau penutup.")
	}
	// Every generated node must be able to leave its generated component. An
	// unrelated reachable ending does not make a different trapped cycle safe.
	canExit := map[string]bool{}
	for changed := true; changed; {
		changed = false
		for _, scene := range candidate.Scenes {
			id := text(scene["id"])
			if canExit[id] {
				continue
			}
			next := text(scene["next"])
			choices := array(scene["choices"])
			exits := isEnding(scene) || (next == "" && len(choices) == 0) || (suffix != "" && next == suffix) || canExit[next]
			for _, item := range choices {
				target := text(object(item)["to"])
				if (suffix != "" && target == suffix) || canExit[target] {
					exits = true
				}
			}
			if exits {
				canExit[id] = true
				changed = true
			}
		}
	}
	for _, id := range added {
		if !canExit[id] {
			return nil, errors.New("Ada cabang hasil AI yang berputar tanpa jalan keluar. Perbaiki alurnya sebelum menerapkan.")
		}
	}
	if setStart {
		flow["start"] = added[0]
	} else {
		edge[edgeField] = added[0]
		if start != "" {
			flow["start"] = start
		}
	}
	for _, scene := range candidate.Scenes {
		oldScenes = append(oldScenes, scene)
	}
	flow["scenes"] = oldScenes
	script["flow"] = flow
	doc["script"] = script
	byID := map[string]map[string]any{}
	for _, item := range oldScenes {
		scene := object(item)
		byID[text(scene["id"])] = scene
	}
	reachable := map[string]bool{}
	var visit func(string)
	visit = func(id string) {
		if reachable[id] {
			return
		}
		scene := byID[id]
		if scene == nil {
			return
		}
		reachable[id] = true
		if isEnding(scene) {
			return
		}
		visit(text(scene["next"]))
		for _, item := range array(scene["choices"]) {
			visit(text(object(item)["to"]))
		}
	}
	visit(text(flow["start"]))
	for _, id := range added {
		if !reachable[id] {
			return nil, errors.New("Ada adegan AI yang tidak tersambung ke alur pembaca.")
		}
	}
	merged, _ := json.Marshal(doc)
	normalized, err := modernau.NormalizeDocument(merged)
	if err != nil {
		return nil, err
	}
	if err = modernau.ValidateDraft(string(normalized["phone"]), modernau.KindPhone); err != nil {
		return nil, err
	}
	if err = modernau.ValidateDraft(string(normalized["script"]), modernau.KindScript); err != nil {
		return nil, err
	}
	merged, err = json.Marshal(normalized)
	if err != nil {
		return nil, err
	}
	return &CompileResult{Document: merged, AddedSceneIDs: added}, nil
}
