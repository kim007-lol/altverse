package aiauthor

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"sort"
	"strings"
	"unicode/utf8"

	"golang.org/x/net/html"
)

const ExtractorVersion = "altverse-native-1"

type ClassicPanel struct {
	ID               uint64
	Position         int
	SourceKind, Skin string
	Doc              json.RawMessage
	ImageKey         string
}
type Character struct {
	Key    string `json:"key"`
	Name   string `json:"name"`
	Handle string `json:"handle,omitempty"`
}
type Page struct {
	ID                 uint64
	Position           int
	ImageKey, Checksum string
}
type AnchorChoice struct {
	Index int    `json:"index"`
	Label string `json:"label"`
}
type Anchor struct {
	ID      string         `json:"id"`
	Title   string         `json:"title"`
	Choices []AnchorChoice `json:"choices,omitempty"`
}
type Branch struct {
	ID       string `json:"id"`
	Label    string `json:"label"`
	TailText string `json:"tail_text"`
}
type Extraction struct {
	Summary    string   `json:"summary"`
	TailText   string   `json:"tail_text"`
	Text       string   `json:"text"`
	Quality    string   `json:"quality"`
	SourceHash string   `json:"source_hash"`
	Empty      bool     `json:"is_empty"`
	Anchors    []Anchor `json:"anchors"`
	ImageKeys  []string `json:"image_keys"`
	Branches   []Branch `json:"branches"`
}

func Fingerprint(value any) (string, error) {
	raw, err := json.Marshal(value)
	if err != nil {
		return "", err
	}
	var canonical any
	decoder := json.NewDecoder(bytes.NewReader(raw))
	decoder.UseNumber()
	if err = decoder.Decode(&canonical); err != nil {
		return "", err
	}
	raw, err = json.Marshal(canonical)
	if err != nil {
		return "", err
	}
	sum := sha256.Sum256(raw)
	return hex.EncodeToString(sum[:]), nil
}
func clip(s string, limit int) string {
	if limit <= 0 {
		return ""
	}
	if utf8.RuneCountInString(s) <= limit {
		return s
	}
	r := []rune(s)
	return string(r[:limit])
}
func text(v any) string { s, _ := v.(string); return strings.TrimSpace(s) }
func object(v any) map[string]any {
	m, _ := v.(map[string]any)
	if m == nil {
		return map[string]any{}
	}
	return m
}
func array(v any) []any { a, _ := v.([]any); return a }

var storyFields = map[string]bool{"text": true, "content": true, "body": true, "message": true, "title": true, "caption": true, "note": true, "dialogue": true, "summary": true, "transcript": true, "post_text": true, "note_text": true, "description": true}
var imageFields = map[string]bool{"imageurl": true, "image_url": true, "photo": true, "photourl": true, "photo_url": true, "image_path": true}

func collectStory(v any, cast map[string]string, lines *[]string, images *[]string) {
	switch node := v.(type) {
	case []any:
		for _, child := range node {
			collectStory(child, cast, lines, images)
		}
	case map[string]any:
		keys := make([]string, 0, len(node))
		for key := range node {
			keys = append(keys, key)
		}
		sort.Strings(keys)
		speaker := ""
		for _, key := range []string{"senderId", "char_key", "sender", "contact", "authorId"} {
			if value := text(node[key]); value != "" {
				speaker = cast[value]
				if speaker == "" {
					speaker = value
				}
				break
			}
		}
		for _, key := range keys {
			value := node[key]
			if storyFields[strings.ToLower(key)] {
				if line := text(value); line != "" {
					if speaker != "" {
						line = speaker + ": " + line
					}
					*lines = append(*lines, clip(line, 2000))
					continue
				}
			}
			if imageFields[strings.ToLower(key)] {
				if key := text(value); key != "" {
					*images = append(*images, key)
					continue
				}
			}
			switch value.(type) {
			case map[string]any, []any:
				collectStory(value, cast, lines, images)
			}
		}
	}
}
func tail(lines []string, count int) string {
	if len(lines) > count {
		lines = lines[len(lines)-count:]
	}
	return clip(strings.Join(lines, "\n"), 5000)
}
func unique(values []string) []string {
	out := []string{}
	seen := map[string]bool{}
	for _, v := range values {
		if v != "" && !seen[v] {
			out = append(out, v)
			seen[v] = true
		}
	}
	return out
}

func ExtractClassic(panels []ClassicPanel, cast []Character, pages []Page) Extraction {
	panels = append([]ClassicPanel(nil), panels...)
	pages = append([]Page(nil), pages...)
	sort.SliceStable(panels, func(i, j int) bool {
		if panels[i].Position == panels[j].Position {
			return panels[i].ID < panels[j].ID
		}
		return panels[i].Position < panels[j].Position
	})
	sort.SliceStable(pages, func(i, j int) bool {
		if pages[i].Position == pages[j].Position {
			return pages[i].ID < pages[j].ID
		}
		return pages[i].Position < pages[j].Position
	})
	names := map[string]string{}
	for _, c := range cast {
		names[c.Key] = c.Name
	}
	result := Extraction{Quality: "native", Anchors: []Anchor{}, ImageKeys: []string{}, Branches: []Branch{}}
	lines := []string{}
	hasUploads := false
	panelRenders := map[string]bool{}
	for _, panel := range panels {
		if panel.ImageKey != "" {
			panelRenders[panel.ImageKey] = true
		}
		var doc map[string]any
		_ = json.Unmarshal(panel.Doc, &doc)
		if panel.SourceKind == "upload" {
			hasUploads = true
			key := panel.ImageKey
			if key == "" {
				key = text(doc["imageUrl"])
			}
			result.ImageKeys = append(result.ImageKeys, key)
		} else {
			collectStory(doc, names, &lines, &result.ImageKeys)
		}
		result.Anchors = append(result.Anchors, Anchor{ID: fmt.Sprint(panel.ID), Title: fmt.Sprintf("Slide %d", panel.Position)})
	}
	for _, page := range pages {
		if !panelRenders[page.ImageKey] {
			result.ImageKeys = append(result.ImageKeys, page.ImageKey)
		}
	}
	result.ImageKeys = unique(result.ImageKeys)
	result.Text = clip(strings.Join(lines, "\n"), 48000)
	result.Summary = clip(result.Text, 1200)
	result.TailText = tail(lines, 8)
	result.Empty = len(panels) == 0 && len(pages) == 0
	if len(result.ImageKeys) > 0 || hasUploads || (len(pages) > 0 && len(panels) == 0) {
		result.Quality = "partial"
		if result.Text == "" {
			result.Quality = "sparse"
		}
	}
	result.SourceHash, _ = Fingerprint(struct {
		Version string
		Panels  []ClassicPanel
		Cast    []Character
		Pages   []Page
	}{ExtractorVersion, panels, cast, pages})
	return result
}

// modernCharacters accepts the canonical owner/companion/people shape and the
// older list/array forms without losing live character names during migration.
func modernCharacters(value any) []any {
	if rows, ok := value.([]any); ok {
		return rows
	}
	m := object(value)
	rows := append([]any{}, array(m["people"])...)
	rows = append(rows, array(m["list"])...)
	for _, key := range []string{"owner", "companion", "me"} {
		if c, ok := m[key].(map[string]any); ok {
			rows = append(rows, c)
		}
	}
	return rows
}

func ExtractModern(raw json.RawMessage) (Extraction, error) {
	var doc map[string]any
	if json.Unmarshal(raw, &doc) != nil || doc == nil {
		return Extraction{}, ErrInvalidOutput
	}
	result := Extraction{Quality: "native", Anchors: []Anchor{}, ImageKeys: []string{}, Branches: []Branch{}}
	names := map[string]string{}
	phone := object(doc["phone"])
	for _, item := range modernCharacters(phone["characters"]) {
		c := object(item)
		key := text(c["id"])
		if key == "" {
			key = text(c["key"])
		}
		names[key] = text(c["name"])
	}
	canonicalCast := object(phone["characters"])
	for alias, role := range map[string]string{"me": "owner", "them": "companion"} {
		if name := text(object(canonicalCast[role])["name"]); name != "" {
			names[alias] = name
		}
	}
	script := object(doc["script"])
	flow := object(script["flow"])
	scenes := array(flow["scenes"])
	sceneByID := map[string]map[string]any{}
	sceneText := map[string]string{}
	allLines := []string{}
	for _, item := range scenes {
		scene := object(item)
		id := text(scene["id"])
		lines := []string{}
		collectStory(scene, names, &lines, &result.ImageKeys)
		allLines = append(allLines, lines...)
		sceneText[id] = strings.Join(lines, "\n")
		sceneByID[id] = scene
		anchor := Anchor{ID: id, Title: text(scene["title"])}
		if anchor.Title == "" {
			anchor.Title = text(scene["type"])
		}
		for index, item := range array(scene["choices"]) {
			anchor.Choices = append(anchor.Choices, AnchorChoice{Index: index, Label: text(object(item)["text"])})
		}
		result.Anchors = append(result.Anchors, anchor)
	}
	if len(scenes) == 0 {
		collectStory(script, names, &allLines, &result.ImageKeys)
	}
	start := text(flow["start"])
	if start == "" && len(scenes) > 0 {
		start = text(object(scenes[0])["id"])
	}
	var walk func(string, []string, map[string]bool, string)
	walk = func(id string, pathText []string, visited map[string]bool, label string) {
		if len(result.Branches) >= 32 || len(visited) > 200 {
			return
		}
		scene, ok := sceneByID[id]
		if !ok || visited[id] {
			return
		}
		nextVisited := map[string]bool{}
		for k, v := range visited {
			nextVisited[k] = v
		}
		nextVisited[id] = true
		pathText = append(append([]string(nil), pathText...), sceneText[id])
		choices := array(scene["choices"])
		if len(choices) > 0 {
			for _, item := range choices {
				choice := object(item)
				walk(text(choice["to"]), pathText, nextVisited, strings.TrimSpace(label+" / "+text(choice["text"])))
			}
			return
		}
		next := text(scene["next"])
		if next != "" && text(scene["type"]) != "ending" && text(scene["type"]) != "blackout" {
			walk(next, pathText, nextVisited, label)
			return
		}
		if label == "" {
			label = text(scene["title"])
		}
		if label == "" {
			label = "Akhir " + id
		}
		result.Branches = append(result.Branches, Branch{ID: id, Label: label, TailText: tail(pathText, 8)})
	}
	walk(start, nil, map[string]bool{}, "")
	result.Text = clip(strings.Join(allLines, "\n"), 48000)
	result.Summary = clip(result.Text, 1200)
	if len(result.Branches) == 1 {
		result.TailText = result.Branches[0].TailText
	} else if len(result.Branches) > 1 {
		parts := []string{"Beberapa kemungkinan akhir:"}
		for _, branch := range result.Branches {
			parts = append(parts, branch.Label+": "+branch.TailText)
		}
		result.TailText = clip(strings.Join(parts, "\n"), 6000)
	} else {
		result.TailText = tail(allLines, 8)
	}
	// A title alone does not turn the initial empty chat scaffold into a story.
	result.Empty = len(scenes) == 0 && len(array(script["blocks"])) == 0 && len(array(script["checkpoints"])) == 0
	if len(scenes) == 1 && len(array(script["blocks"])) == 0 && len(array(script["checkpoints"])) == 0 {
		scene := object(scenes[0])
		copy := map[string]any{}
		for k, v := range scene {
			if k != "title" && k != "id" && k != "type" {
				copy[k] = v
			}
		}
		lines := []string{}
		images := []string{}
		collectStory(copy, names, &lines, &images)
		result.Empty = len(lines) == 0 && len(images) == 0 && len(array(scene["choices"])) == 0 && (text(scene["type"]) == "chat" || text(scene["type"]) == "narasi")
	}
	result.ImageKeys = unique(result.ImageKeys)
	if len(result.ImageKeys) > 0 {
		result.Quality = "partial"
	}
	result.SourceHash, _ = Fingerprint(struct {
		Version  string
		Document any
	}{ExtractorVersion, doc})
	return result, nil
}

type ExternalText struct {
	Title, Description, Text, Quality, SourceHash string
	NeedsRecap                                    bool
}

func ExtractExternalHTML(data []byte) (ExternalText, error) {
	if len(data) > 128<<10 {
		return ExternalText{}, errors.New("HTML sumber melebihi batas pembacaan.")
	}
	root, err := html.Parse(bytes.NewReader(data))
	if err != nil {
		return ExternalText{}, err
	}
	result := ExternalText{Quality: "sparse", NeedsRecap: true}
	var lines []string
	locked := false
	var walk func(*html.Node, bool)
	walk = func(node *html.Node, skip bool) {
		if node.Type == html.ElementNode {
			tag := strings.ToLower(node.Data)
			if tag == "script" || tag == "style" || tag == "noscript" || tag == "nav" || tag == "svg" || tag == "form" || tag == "header" || tag == "footer" {
				skip = true
			}
			if tag == "input" {
				for _, a := range node.Attr {
					if a.Key == "type" && strings.EqualFold(a.Val, "password") {
						locked = true
					}
				}
			}
			for _, a := range node.Attr {
				if a.Key == "hidden" || (a.Key == "style" && (strings.Contains(strings.ReplaceAll(a.Val, " ", ""), "display:none") || strings.Contains(a.Val, "visibility:hidden"))) {
					skip = true
				}
			}
			if tag == "title" && node.FirstChild != nil {
				result.Title = clip(node.FirstChild.Data, 300)
				skip = true
			}
			if tag == "meta" {
				name, content := "", ""
				for _, a := range node.Attr {
					if a.Key == "name" || a.Key == "property" {
						name = a.Val
					}
					if a.Key == "content" {
						content = a.Val
					}
				}
				if name == "description" || name == "og:description" {
					result.Description = clip(content, 1000)
				}
			}
		}
		if node.Type == html.TextNode && !skip {
			if line := strings.Join(strings.Fields(node.Data), " "); line != "" {
				lines = append(lines, line)
			}
		}
		for child := node.FirstChild; child != nil; child = child.NextSibling {
			walk(child, skip)
		}
	}
	walk(root, false)
	result.Text = clip(strings.Join(lines, "\n"), 32000)
	if utf8.RuneCountInString(result.Text) >= 300 && !locked {
		result.Quality = "partial"
	}
	result.SourceHash, _ = Fingerprint(struct {
		Version string
		Bytes   string
	}{ExtractorVersion, string(data)})
	return result, nil
}
func SampleImageIndices(total, limit int) []int {
	if total <= 0 || limit <= 0 {
		return []int{}
	}
	if limit > total {
		limit = total
	}
	if total <= limit {
		out := make([]int, total)
		for i := range out {
			out[i] = i
		}
		return out
	}
	head := 3
	if head > limit/2 {
		head = limit / 2
	}
	out := make([]int, 0, limit)
	for i := 0; i < head; i++ {
		out = append(out, i)
	}
	for i := total - (limit - head); i < total; i++ {
		out = append(out, i)
	}
	return out
}
