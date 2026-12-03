import { describe, test } from "node:test";
import assert from "node:assert/strict";

import {
  CLASSIC_EXPORT_PRESETS,
  buildClassicExportFilename,
  buildEpisodePromoCopy,
  chunkSlidesForPlatform,
} from "./classic-export-helpers.ts";

describe("classic-export-helpers promo copy, filenames & platform presets", () => {
  test("buildEpisodePromoCopy formats clean ID and EN promo text without em-dashes", () => {
    const idCopy = buildEpisodePromoCopy({
      seriesTitle: "Hujan di Sudirman",
      episodeNumber: 3,
      episodeTitle: "Payung Terakhir",
      synopsis: "Pertemuan tak terduga di lobi kampus saat hujan deras.",
      url: "https://altverse.web.id/series/hujan-di-sudirman/3",
      locale: "id",
    });
    assert.ok(idCopy.includes("Hujan di Sudirman - Part 3: Payung Terakhir"));
    assert.ok(idCopy.includes("Pertemuan tak terduga"));
    assert.ok(idCopy.includes("Baca selengkapnya: https://altverse.web.id/series/hujan-di-sudirman/3"));
    assert.equal(idCopy.includes("\u2014"), false);

    const enCopy = buildEpisodePromoCopy({
      seriesTitle: "Midnight Coffee",
      episodeNumber: 1,
      episodeTitle: "Late Shift",
      synopsis: "A strange text arrives right before midnight.",
      url: "https://altverse.web.id/series/midnight-coffee/1",
      locale: "en",
    });
    assert.ok(enCopy.includes("Midnight Coffee - Episode 1: Late Shift"));
    assert.ok(enCopy.includes("Read full episode: https://altverse.web.id/series/midnight-coffee/1"));
  });

  test("buildClassicExportFilename sanitizes illegal OS chars and formats cleanly", () => {
    const clean = buildClassicExportFilename({
      slideIndex: 1,
      episodeNumber: 1,
      episodeTitle: "Judul Episode",
      seriesTitle: "Judul Seri",
      ext: "png",
    });
    assert.equal(clean, "01 - Judul Episode - Part 1 - Judul Seri.png");

    const dirty = buildClassicExportFilename({
      slideIndex: 12,
      episodeNumber: 4,
      episodeTitle: 'Rahasia: <Apa?> "Hujan"/Malam\\Ini*|\u0007',
      seriesTitle: "Seri \u2014 Cinta?",
      ext: ".JPG",
    });
    assert.equal(/[<>:"/\\|?*\u0000-\u001F\u2014]/.test(dirty), false);
    assert.ok(dirty.startsWith("12 - "));
    assert.ok(dirty.endsWith(".jpg"));
  });

  test("CLASSIC_EXPORT_PRESETS and chunkSlidesForPlatform cover Instagram, X, and TikTok", () => {
    assert.equal(CLASSIC_EXPORT_PRESETS.instagram.aspectRatio, "4:5");
    assert.equal(CLASSIC_EXPORT_PRESETS.instagram.maxSlidesPerCarousel, 20);
    assert.equal(CLASSIC_EXPORT_PRESETS.x.chunkPerPost, 4);
    assert.equal(CLASSIC_EXPORT_PRESETS.x.chunkPerThread, 20);
    assert.equal(CLASSIC_EXPORT_PRESETS.tiktok.aspectRatio, "9:16");
    assert.equal(CLASSIC_EXPORT_PRESETS.tiktok.height, 1920);

    const slides25 = Array.from({ length: 25 }, (_, i) => i);
    const xPlan = chunkSlidesForPlatform(slides25, "x");
    assert.equal(xPlan.posts.length, 7); // 6*4 + 1
    assert.equal(xPlan.threads.length, 2); // 5 posts (20 imgs) + 2 posts (5 imgs)

    const igPlan = chunkSlidesForPlatform(slides25, "instagram");
    assert.equal(igPlan.posts.length, 2); // 20 + 5
  });
});
