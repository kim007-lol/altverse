import { describe, it } from "node:test";
import assert from "node:assert/strict";
import {
  CLASSIC_IMAGE_SKINS,
  CLASSIC_PHOTO_EFFECTS,
  clampCropTransform,
  createStarterCollagePanel,
  createStarterCoverPanel,
  createStarterImagePanel,
  extractImageSlideDoc,
  normalizeImageSkin,
  normalizePhotoEffect,
} from "./classic-fase4-logic.ts";

describe("Fase 4 Image Upload, Cover, Collage, Effects & Crop Logic", () => {
  it("normalizes image skins and blocks banned skins", () => {
    assert.equal(CLASSIC_IMAGE_SKINS.length, 3);
    assert.equal(normalizeImageSkin("upload_image"), "upload_image");
    assert.equal(normalizeImageSkin("photo_collage"), "photo_collage");
    assert.equal(normalizeImageSkin("cover_title"), "cover_title");
    assert.equal(normalizeImageSkin("ktp"), "upload_image");
    assert.equal(normalizeImageSkin("bank_transfer"), "upload_image");
  });

  it("validates photo effects and clamps interactive crop bounds", () => {
    assert.equal(CLASSIC_PHOTO_EFFECTS.length, 4);
    assert.equal(normalizePhotoEffect("flashback_sepia"), "flashback_sepia");
    assert.equal(normalizePhotoEffect("film_grain"), "film_grain");
    assert.equal(normalizePhotoEffect("cold_blue"), "cold_blue");
    assert.equal(normalizePhotoEffect("xss_filter"), "none");

    const crop = clampCropTransform({ x: 2.5, y: -3, zoom: 9 });
    assert.equal(crop.x, 0.5);
    assert.equal(crop.y, -0.5);
    assert.equal(crop.zoom, 3);
  });

  it("extracts image/collage/cover slide doc safely and caps collage photos at 4", () => {
    const cover = createStarterCoverPanel("Bagian 05", "Hujan Stasiun", "4:5");
    assert.equal(cover.mode, "image");
    assert.equal(cover.skin, "cover_title");

    const collage = createStarterCollagePanel("4_grid", "4:5");
    collage.doc_json.photos = [
      "/api/images/classic/1.jpg",
      "javascript:alert(1)",
      "/api/images/classic/2.jpg",
      "data:image/svg+xml;base64,abc",
      "/api/images/classic/3.jpg",
      "/api/images/classic/4.jpg",
      "/api/images/classic/5.jpg",
    ];
    const parsed = extractImageSlideDoc(collage.doc_json);
    assert.equal(parsed.collageLayout, "4_grid");
    assert.deepEqual(parsed.photos, [
      "/api/images/classic/1.jpg",
      "/api/images/classic/2.jpg",
      "/api/images/classic/3.jpg",
      "/api/images/classic/4.jpg",
    ]);

    const single = createStarterImagePanel("/api/images/episodes/a.jpg", "4:5");
    assert.equal(single.source_kind, "upload");
    assert.equal(single.skin, "upload_image");
  });
});

