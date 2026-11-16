import {
  CLASSIC_DEFAULT_WATERMARK,
  clampWatermarkText,
  getClassicCanvasDimensions,
  isBannedClassicSkin,
  rewriteMediaForSameOriginCapture,
  type ClassicAspectRatio,
} from "./classic-render-engine.ts";
import {
  makeClassicUid,
  STATUS_BAR_PRESETS,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "./classic-studio-logic.ts";

export interface ClassicImageSkinMeta {
  id: "upload_image" | "photo_collage" | "cover_title";
  label: string;
}

export const CLASSIC_IMAGE_SKINS: readonly ClassicImageSkinMeta[] = [
  { id: "upload_image", label: "Foto Upload + Crop/Filter" },
  { id: "photo_collage", label: "Kolase 2-4 Foto" },
  { id: "cover_title", label: "Cover & Kartu Judul Part" },
] as const;

export const CLASSIC_PHOTO_EFFECTS = [
  { id: "none", label: "Normal" },
  { id: "flashback_sepia", label: "Flashback Sepia" },
  { id: "film_grain", label: "Film Grain" },
  { id: "cold_blue", label: "Cold Blue" },
] as const;

export type ClassicPhotoEffect = (typeof CLASSIC_PHOTO_EFFECTS)[number]["id"];
export type ClassicCollageLayout = "2_h" | "2_v" | "3_grid" | "4_grid";

export interface ClassicCropTransform {
  x: number;
  y: number;
  zoom: number;
}

export function normalizeImageSkin(
  raw?: string | null
): ClassicImageSkinMeta["id"] {
  if (!raw || typeof raw !== "string") return "upload_image";
  if (isBannedClassicSkin(raw)) return "upload_image";
  const key = raw.trim().toLowerCase();
  if (key === "photo_collage" || key === "collage") return "photo_collage";
  if (key === "cover_title" || key === "cover") return "cover_title";
  return "upload_image";
}

export function normalizePhotoEffect(raw?: string | null): ClassicPhotoEffect {
  const key = String(raw || "none").trim().toLowerCase();
  if (key === "flashback_sepia" || key === "film_grain" || key === "cold_blue") {
    return key;
  }
  return "none";
}

export function clampCropTransform(
  raw?: Partial<ClassicCropTransform> | Record<string, unknown> | null
): ClassicCropTransform {
  const r = raw ?? {};
  const num = (v: unknown, def: number) =>
    typeof v === "number" && Number.isFinite(v) ? v : Number(v ?? def);
  const x = Number.isFinite(num(r.x, 0)) ? num(r.x, 0) : 0;
  const y = Number.isFinite(num(r.y, 0)) ? num(r.y, 0) : 0;
  const zoom = Number.isFinite(num(r.zoom, 1)) ? num(r.zoom, 1) : 1;
  return {
    x: Math.max(-0.5, Math.min(0.5, Number(x.toFixed(3)))),
    y: Math.max(-0.5, Math.min(0.5, Number(y.toFixed(3)))),
    zoom: Math.max(1, Math.min(3, Number(zoom.toFixed(2)))),
  };
}

export function extractImageSlideDoc(
  docJson: ClassicPanelDocJson | Record<string, any> | undefined
) {
  const d = docJson ?? {};
  const layoutRaw = String(d.collageLayout || "2_h").toLowerCase();
  const collageLayout: ClassicCollageLayout =
    layoutRaw === "2_v" || layoutRaw === "3_grid" || layoutRaw === "4_grid"
      ? layoutRaw
      : "2_h";
  const rawPhotos = Array.isArray(d.photos) ? d.photos : [];
  const photos = rawPhotos
    .map((u: unknown) =>
      rewriteMediaForSameOriginCapture(typeof u === "string" ? u : "")
    )
    .filter(Boolean)
    .slice(0, 4);

  return {
    imageUrl: rewriteMediaForSameOriginCapture(
      typeof d.imageUrl === "string"
        ? d.imageUrl
        : typeof d.r2Key === "string"
        ? d.r2Key
        : ""
    ),
    photos,
    collageLayout,
    effect: normalizePhotoEffect(typeof d.effect === "string" ? d.effect : "none"),
    crop: clampCropTransform(
      (d.crop as Record<string, unknown> | undefined) ?? null
    ),
    partLabel: String(d.partLabel ?? "").slice(0, 60),
    title: String(d.title ?? "").slice(0, 140),
    subtitle: String(d.subtitle ?? "").slice(0, 300),
    caption: String(d.caption ?? "").slice(0, 500),
    accentColor: String(d.accentColor ?? "#38BDF8"),
  };
}

export function createStarterImagePanel(
  imageUrl = "",
  aspectRatio: ClassicAspectRatio = "4:5",
  watermarkText: string = CLASSIC_DEFAULT_WATERMARK
): ClassicPanelRecord {
  return {
    client_uid: makeClassicUid("img"),
    sort_order: 1,
    source_kind: "upload",
    mode: "image",
    skin: "upload_image",
    theme: "dark",
    aspect_ratio: getClassicCanvasDimensions(aspectRatio).ratio,
    needs_rerender: true,
    doc_json: {
      statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
      watermarkText: clampWatermarkText(watermarkText),
      imageUrl: rewriteMediaForSameOriginCapture(imageUrl),
      caption: "",
      effect: "none",
      crop: { x: 0, y: 0, zoom: 1 },
    },
  };
}

export function createStarterCollagePanel(
  collageLayout: ClassicCollageLayout = "3_grid",
  aspectRatio: ClassicAspectRatio = "4:5",
  watermarkText: string = CLASSIC_DEFAULT_WATERMARK
): ClassicPanelRecord {
  return {
    client_uid: makeClassicUid("col"),
    sort_order: 1,
    source_kind: "studio",
    mode: "image",
    skin: "photo_collage",
    theme: "dark",
    aspect_ratio: getClassicCanvasDimensions(aspectRatio).ratio,
    needs_rerender: true,
    doc_json: {
      statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
      watermarkText: clampWatermarkText(watermarkText),
      collageLayout,
      photos: [],
      caption: "Momen di malam hujan",
      effect: "none",
    },
  };
}

export function createStarterCoverPanel(
  partLabel = "PART 01",
  title = "Malam Tanpa Pulang",
  aspectRatio: ClassicAspectRatio = "4:5",
  watermarkText: string = CLASSIC_DEFAULT_WATERMARK
): ClassicPanelRecord {
  return {
    client_uid: makeClassicUid("cov"),
    sort_order: 1,
    source_kind: "studio",
    mode: "image",
    skin: "cover_title",
    theme: "dark",
    aspect_ratio: getClassicCanvasDimensions(aspectRatio).ratio,
    needs_rerender: true,
    doc_json: {
      statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
      watermarkText: clampWatermarkText(watermarkText),
      partLabel,
      title,
      subtitle: "Ketuk kanan untuk mulai membaca",
      effect: "none",
      crop: { x: 0, y: 0, zoom: 1 },
      accentColor: "#38BDF8",
    },
  };
}

