import { test, describe } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { classicSkinFallback, classicSkinOptions } from "./classic-skin-catalog.ts";
import { CLASSIC_SKINS } from "./au-classic-schema.ts";

import {
  CLASSIC_LOGICAL_WIDTH,
  CLASSIC_PIXEL_RATIO,
  CLASSIC_SAFE_INSET,
  CLASSIC_DEFAULT_WATERMARK,
  CLASSIC_ASPECT_RATIOS,
  CLASSIC_BANNED_SKINS,
  getClassicCanvasDimensions,
  rewriteMediaForSameOriginCapture,
  clampWatermarkText,
  isBannedClassicSkin,
} from "./classic-render-engine.ts";
import {
  createEmptyLocalClassicDraft,
  saveLocalClassicDraft,
  loadLocalClassicDraft,
  clearLocalClassicDraft,
  buildCloudSyncPlan,
} from "./classic-local-draft.ts";

const SCHEMA_CONTRACT = JSON.parse(
  readFileSync(new URL("../../contracts/classic-panel-schema.json", import.meta.url), "utf8")
) as {
  format_version: number;
  default_watermark: string;
  banned_skins: string[];
  skins: { id: string; mode: string; label: string }[];
  aspect_ratios: Record<string, { width: number; height: number; logical_width: number; logical_height: number }>;
};

const TOKENS_CONTRACT = JSON.parse(
  readFileSync(new URL("../../contracts/classic-panel-tokens.json", import.meta.url), "utf8")
) as {
  logical_width: number;
  pixel_ratio: number;
  output_width: number;
  safe_inset: number;
  font_family: string;
};

describe("classic contract & render engine foundation (Task 0.3)", () => {
  test("offline skin picker covers every contract mode; server labels take precedence", () => {
    const keys = (skins: { mode: string; id: string }[]) =>
      skins.map(({ mode, id }) => mode + ":" + id).sort();
    assert.deepEqual(keys([...classicSkinFallback]), keys(SCHEMA_CONTRACT.skins));
    assert.deepEqual(
      CLASSIC_SKINS.map((skin) => skin.id).sort(),
      SCHEMA_CONTRACT.skins.map((skin) => skin.id).sort(),
    );
    assert.deepEqual(
      classicSkinOptions("chat", SCHEMA_CONTRACT.skins).map(({ label }) => label),
      classicSkinOptions("chat").map(({ id }) => SCHEMA_CONTRACT.skins.find((skin) => skin.id === id)?.label),
    );
    assert.ok(classicSkinOptions("image").some((skin) => skin.id === "cover_title"));
  });
  test("render dimensions & design tokens match shared JSON contracts", () => {
    assert.equal(CLASSIC_LOGICAL_WIDTH, TOKENS_CONTRACT.logical_width);
    assert.equal(CLASSIC_PIXEL_RATIO, TOKENS_CONTRACT.pixel_ratio);
    assert.equal(CLASSIC_SAFE_INSET, TOKENS_CONTRACT.safe_inset);
    assert.equal(CLASSIC_DEFAULT_WATERMARK, SCHEMA_CONTRACT.default_watermark);

    for (const [ratio, spec] of Object.entries(SCHEMA_CONTRACT.aspect_ratios)) {
      const got = getClassicCanvasDimensions(ratio as keyof typeof CLASSIC_ASPECT_RATIOS);
      assert.equal(got.logicalWidth, spec.logical_width);
      assert.equal(got.logicalHeight, spec.logical_height);
      assert.equal(got.outputWidth, spec.width);
      assert.equal(got.outputHeight, spec.height);
    }

    for (const banned of SCHEMA_CONTRACT.banned_skins) {
      assert.ok(CLASSIC_BANNED_SKINS.has(banned), `banned skin ${banned} missing from web list`);
      assert.equal(isBannedClassicSkin(banned), true);
    }
    assert.equal(isBannedClassicSkin("whatsapp"), false);
  });

  test("same-origin proxy rewriter keeps Safari/Chrome capture CORS-safe and blocks SVG XSS", () => {
    assert.equal(rewriteMediaForSameOriginCapture("classic/slide-1.webp"), "/api/images/classic/slide-1.webp");
    assert.equal(
      rewriteMediaForSameOriginCapture("https://cdn.altverse.id/episodes/9/p1.png"),
      "/api/images/episodes/9/p1.png"
    );
    assert.equal(rewriteMediaForSameOriginCapture("data:image/svg+xml;base64,PHN2Zz4="), "");
    assert.equal(rewriteMediaForSameOriginCapture("javascript:alert(1)"), "");
  });

  test("watermark sanitizer clamps to 48 chars and defaults safely", () => {
    assert.equal(clampWatermarkText(""), "Altverse · Cerita Fiksi");
    assert.equal(clampWatermarkText("  \u202EAuthor\u0000Bio "), "AuthorBio");
    assert.equal(clampWatermarkText("X".repeat(80)).length, 48);
  });

  test("Coba Tanpa Login local draft persists, recovers corruption, and emits cloud sync steps", () => {
    const store = new Map<string, string>();
    const fakeStorage = {
      getItem: (k: string) => store.get(k) ?? null,
      setItem: (k: string, v: string) => {
        store.set(k, v);
      },
      removeItem: (k: string) => {
        store.delete(k);
      },
    };

    const draft = createEmptyLocalClassicDraft("AU Lagi Viral");
    draft.characters.push({
      char_key: "c_hero",
      display_name: "Jeno",
      handle: "leejeno",
      avatar_color: "#6366F1",
      verified_tier: "blue",
    });
    draft.panels.push({
      local_id: "loc_1",
      mode: "chat",
      skin: "imessage_glass",
      doc_json: {
        contactId: "c_hero",
        messages: [{ senderId: "c_hero", sender: "Jeno", text: "Udah makan?", time: "19:30", isMe: false }],
      },
    });

    saveLocalClassicDraft(draft, fakeStorage);
    const loaded = loadLocalClassicDraft(fakeStorage);
    assert.ok(loaded);
    assert.equal(loaded.title, "AU Lagi Viral");
    assert.equal(loaded.panels.length, 1);

    const plan = buildCloudSyncPlan(loaded);
    assert.equal(plan.seriesPayload.au_type, "classic");
    assert.equal(plan.charactersPayloads.length, 1);
    assert.equal(plan.panelPayloads.length, 1);

    fakeStorage.setItem("altverse_classic_playground_draft_v2", "{corrupt-json");
    assert.equal(loadLocalClassicDraft(fakeStorage), null);

    clearLocalClassicDraft(fakeStorage);
    assert.equal(loadLocalClassicDraft(fakeStorage), null);
  });

  test("source regressions: unremovable disclaimer watermark, ratio-preserving promo export, bookmark preload & paid lock badges", () => {
    const chromeSrc = readFileSync(
      new URL("../components/studio/classic/classic-canvas-chrome.tsx", import.meta.url),
      "utf8"
    );
    assert.ok(chromeSrc.includes("CLASSIC_DEFAULT_WATERMARK"));
    const fase6Src = readFileSync(
      new URL("../components/studio/classic/ClassicFase6SlideCanvas.tsx", import.meta.url),
      "utf8"
    );
    assert.ok(!fase6Src.includes("showWatermark &&"));
    assert.ok(fase6Src.includes("ClassicSlideWatermark"));

    const workspaceSrc = readFileSync(
      new URL("../components/studio/classic/ClassicStudioWorkspace.tsx", import.meta.url),
      "utf8"
    );
    assert.ok(workspaceSrc.includes("panel as any).aspect_ratio"));

    const readerSrc = readFileSync(
      new URL("../components/reader/ClassicCarouselReader.tsx", import.meta.url),
      "utf8"
    );
    assert.ok(!readerSrc.includes("reader/bookmarks/panels?series_id="));
    assert.ok(readerSrc.includes('useState<ClassicReadMode>("horizontal")'));
    assert.ok(!readerSrc.includes("useRef<number>(Date.now())"));

    const masterlistSrc = readFileSync(
      new URL("../app/series/[id]/page.tsx", import.meta.url),
      "utf8"
    );
    assert.ok(masterlistSrc.includes("part.unlocked"));
  });
});

