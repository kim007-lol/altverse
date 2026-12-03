package aiauthor

import "strings"

// MediaReferences recognizes only document media slots. A URL mentioned inside
// dialogue or pinned notes is not permission for AI to turn it into an asset.
func MediaReferences(value any) []string {
	refs := []string{}
	var walk func(any)
	walk = func(value any) {
		switch node := value.(type) {
		case map[string]any:
			for key, item := range node {
				if aiMediaKeys[mediaKey(key)] {
					if ref, ok := item.(string); ok && strings.TrimSpace(ref) != "" {
						refs = append(refs, strings.TrimSpace(ref))
					}
				}
				if mediaKey(key) == "images" || mediaKey(key) == "photos" || mediaKey(key) == "wallpapers" {
					for _, row := range array(item) {
						if ref, ok := row.(string); ok && strings.TrimSpace(ref) != "" {
							refs = append(refs, strings.TrimSpace(ref))
						}
					}
				}
				walk(item)
			}
		case []any:
			for _, row := range node {
				walk(row)
			}
		}
	}
	walk(value)
	return unique(refs)
}
