import { CLASSIC_EMOJI_COUNT, CLASSIC_EMOJI_MAP } from "./classic-emoji-map.ts";

export type ClassicEmojiStyle = "native" | "ios";

export type ClassicEmojiSegment =
  | { type: "text"; value: string }
  | { type: "emoji"; value: string; src: string };

export { CLASSIC_EMOJI_COUNT, CLASSIC_EMOJI_MAP };

export function normalizeClassicEmojiStyle(raw: unknown): ClassicEmojiStyle {
  if (typeof raw === "string" && raw.trim().toLowerCase() === "ios") {
    return "ios";
  }
  return "native";
}

/**
 * Converts a grapheme cluster to dash-separated lowercase hex codepoints.
 * Preserves ZWJ (200d) and variation selectors (fe0f) for exact manifest match.
 */
export function emojiGraphemeToHex(
  grapheme: string,
  options?: { stripFe0f?: boolean },
): string {
  const parts: string[] = [];
  for (const ch of grapheme) {
    const cp = ch.codePointAt(0);
    if (cp === undefined) continue;
    if (options?.stripFe0f && cp === 0xfe0f) continue;
    parts.push(cp.toString(16));
  }
  return parts.join("-");
}

/**
 * Looks up a local bundled 64x64 PNG path (/emoji/<file>.png) for a grapheme.
 * Returns null if the grapheme is plain text or not present in the local manifest.
 */
export function lookupLocalEmojiSrc(grapheme: string): string | null {
  if (!grapheme) return null;
  // Fast skip for ASCII text characters (digits/letters/punctuation)
  const firstCp = grapheme.codePointAt(0);
  if (firstCp !== undefined && firstCp < 0x80 && grapheme.length === 1) {
    return null;
  }

  const exactHex = emojiGraphemeToHex(grapheme);
  const direct = CLASSIC_EMOJI_MAP[exactHex];
  if (direct) return `/emoji/${direct}`;

  const strippedHex = emojiGraphemeToHex(grapheme, { stripFe0f: true });
  if (strippedHex !== exactHex) {
    const fallback = CLASSIC_EMOJI_MAP[strippedHex];
    if (fallback) return `/emoji/${fallback}`;
  }

  // Also try adding -fe0f for single codepoint symbols present with VS16
  if (!exactHex.includes("-") && CLASSIC_EMOJI_MAP[`${exactHex}-fe0f`]) {
    return `/emoji/${CLASSIC_EMOJI_MAP[`${exactHex}-fe0f`]}`;
  }

  return null;
}

const graphemeSegmenter: Intl.Segmenter | null =
  typeof Intl !== "undefined" && typeof Intl.Segmenter === "function"
    ? new Intl.Segmenter("en", { granularity: "grapheme" })
    : null;

function splitGraphemes(text: string): string[] {
  if (!text) return [];
  if (graphemeSegmenter) {
    const out: string[] = [];
    for (const seg of graphemeSegmenter.segment(text)) {
      out.push(seg.segment);
    }
    return out;
  }
  return Array.from(text);
}

/**
 * Tokenizes arbitrary text into alternating text and local iOS-style emoji segments.
 * Never performs external network requests; unknown emojis fall back cleanly to native text.
 */
export function tokenizeEmojiSegments(
  text: string,
  emojiStyle: ClassicEmojiStyle = "native",
): ClassicEmojiSegment[] {
  if (!text) return [];
  if (emojiStyle !== "ios") {
    return [{ type: "text", value: text }];
  }

  const graphemes = splitGraphemes(text);
  const segments: ClassicEmojiSegment[] = [];
  let textBuf = "";

  const flushText = () => {
    if (textBuf) {
      segments.push({ type: "text", value: textBuf });
      textBuf = "";
    }
  };

  for (const g of graphemes) {
    const src = lookupLocalEmojiSrc(g);
    if (src) {
      flushText();
      segments.push({ type: "emoji", value: g, src });
    } else {
      textBuf += g;
    }
  }
  flushText();

  return segments;
}
