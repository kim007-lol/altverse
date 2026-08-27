import { describe, test } from "node:test";
import assert from "node:assert/strict";
import {
  CLASSIC_SEARCH_LIMITS,
  CLASSIC_SEARCH_SKINS,
  createStarterSearchPanel,
  extractGoogleSearchDoc,
  normalizeSearchSkin,
} from "./classic-search-logic.ts";

describe("classic-search-logic (google_search)", () => {
  test("exposes google_search skin and rejects banned skins", () => {
    assert.deepEqual(
      CLASSIC_SEARCH_SKINS.map((s) => s.id),
      ["google_search"],
    );
    assert.equal(normalizeSearchSkin("google_search"), "google_search");
    assert.equal(normalizeSearchSkin("bank_transfer"), "google_search");
  });

  test("caps suggestions <= 8, searchResults <= 8, and uses displayUrl (never url)", () => {
    const doc = extractGoogleSearchDoc({
      query: "apakah dia kangen <script>x</script>",
      activeTab: "news",
      showSuggestions: true,
      suggestions: Array.from({ length: 14 }, (_, i) => `saran ${i + 1}`),
      searchResults: Array.from({ length: 15 }, (_, i) => ({
        id: `r_${i}`,
        siteName: `Situs ${i}`,
        displayUrl: `situs-${i}.id > berita`,
        title: `Judul ${i}`,
        snippet: `Cuplikan ${i}`,
      })),
    });

    assert.ok(!doc.query.includes("<script>"));
    assert.equal(doc.activeTab, "news");
    assert.equal(doc.showSuggestions, true);
    assert.equal(doc.suggestions.length, CLASSIC_SEARCH_LIMITS.maxSuggestions);
    assert.equal(
      doc.searchResults.length,
      CLASSIC_SEARCH_LIMITS.maxSearchResults,
    );
    for (const item of doc.searchResults) {
      assert.ok(typeof item.displayUrl === "string" && item.displayUrl.length > 0);
      assert.equal("url" in item, false);
    }
  });

  test("createStarterSearchPanel creates ready-to-edit panel with displayUrl fields only", () => {
    const panel = createStarterSearchPanel("4:5", "Altverse · Cerita Fiksi", "dark");
    assert.equal(panel.mode, "search");
    assert.equal(panel.skin, "google_search");
    assert.equal(panel.theme, "dark");
    const doc = extractGoogleSearchDoc(panel.doc_json);
    assert.ok(doc.query.length > 0);
    assert.ok(doc.searchResults.length >= 2);
    assert.ok(doc.suggestions.length >= 2);
    const serialized = JSON.stringify(panel.doc_json.searchResults);
    assert.equal(serialized.includes('"url":'), false);
    assert.equal(serialized.includes('"displayUrl":'), true);
  });
});
