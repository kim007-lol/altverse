"use client";

import React, { useEffect, useState } from "react";
import {
  Crop,
  FolderOpen,
  ImagePlus,
  RotateCcw,
  Sparkles,
  Trash2,
  Upload,
} from "lucide-react";
import { toast } from "sonner";
import {
  apiDelete,
  apiGet,
  apiPost,
  apiUploadMedia,
  resolveMediaUrl,
} from "@/lib/api-client";
import { rewriteMediaForSameOriginCapture } from "@/lib/classic-render-engine";
import type {
  ClassicPanelDocJson,
  ClassicPanelRecord,
} from "@/lib/classic-studio-logic";
import {
  CLASSIC_PHOTO_EFFECTS,
  clampCropTransform,
  extractImageSlideDoc,
  type ClassicCollageLayout,
  type ClassicPhotoEffect,
} from "@/lib/classic-fase4-logic";

export interface ClassicSeriesAssetRecord {
  id: number;
  series_id: number;
  char_key?: string;
  asset_type: string;
  label?: string;
  r2_key: string;
  width: number;
  height: number;
}

export interface ClassicFase4InspectorProps {
  seriesId?: number;
  episodeId?: number;
  panel: ClassicPanelRecord;
  onPatchDoc: (patch: Partial<ClassicPanelDocJson>) => void;
  onPanelsAdded?: (createdPanels: any[]) => void;
}

export const ClassicFase4Inspector: React.FC<ClassicFase4InspectorProps> = ({
  seriesId = 0,
  episodeId = 0,
  panel,
  onPatchDoc,
  onPanelsAdded,
}) => {
  const doc = extractImageSlideDoc(panel.doc_json);
  const [assets, setAssets] = useState<ClassicSeriesAssetRecord[]>([]);
  const [assetFilter, setAssetFilter] = useState<string>("");
  const [assetTypeUpload, setAssetTypeUpload] = useState<string>("scene");
  const [assetLabel, setAssetLabel] = useState<string>("");
  const [loadingAssets, setLoadingAssets] = useState(false);
  const [uploadingBatch, setUploadingBatch] = useState(false);

  const loadAssets = async () => {
    if (!seriesId) return;
    setLoadingAssets(true);
    try {
      const qs = assetFilter
        ? `?asset_type=${encodeURIComponent(assetFilter)}`
        : "";
      const res = await apiGet<{ assets: ClassicSeriesAssetRecord[] }>(
        `author/series/${seriesId}/classic-assets${qs}`,
        undefined,
        { forceRefresh: true },
      );
      if (res.success && Array.isArray(res.data?.assets)) {
        setAssets(res.data.assets);
      }
    } finally {
      setLoadingAssets(false);
    }
  };

  useEffect(() => {
    if (seriesId > 0) {
      loadAssets();
    }
  }, [seriesId, assetFilter]);

  const applyAssetUrlToPanel = (rawUrl: string) => {
    const safeUrl = rewriteMediaForSameOriginCapture(rawUrl);
    if (!safeUrl) return;
    if (panel.skin === "photo_collage") {
      if (doc.photos.length >= 4) {
        const next = [...doc.photos.slice(1), safeUrl];
        onPatchDoc({ photos: next });
      } else {
        onPatchDoc({ photos: [...doc.photos, safeUrl] });
      }
      return;
    }
    onPatchDoc({ imageUrl: safeUrl });
  };

  const handleUploadSingleOrCollage = async (
    file: File | undefined,
    slotIndex?: number,
  ) => {
    if (!file) return;
    const res = await apiUploadMedia(file, "page");
    if (!res.success || !res.data?.url) {
      toast.error(res.message || "Gagal mengunggah foto.");
      return;
    }
    const safe = rewriteMediaForSameOriginCapture(res.data.url);
    if (!safe) return;

    if (panel.skin === "photo_collage") {
      const next = [...doc.photos];
      if (typeof slotIndex === "number" && slotIndex >= 0 && slotIndex < 4) {
        next[slotIndex] = safe;
        onPatchDoc({ photos: next.filter(Boolean).slice(0, 4) });
      } else {
        onPatchDoc({ photos: [...next, safe].slice(0, 4) });
      }
      return;
    }
    onPatchDoc({ imageUrl: safe });
  };

  const handleQuickUploadMultiSlides = async (files: FileList | null) => {
    if (!files || files.length === 0 || !episodeId) return;
    setUploadingBatch(true);
    try {
      const items: Array<{
        r2_key: string;
        mime_type?: string;
        effect?: string;
      }> = [];
      for (const f of Array.from(files).slice(0, 20)) {
        const up = await apiUploadMedia(f, "page");
        if (!up.success || !up.data?.path) {
          toast.error(up.message || `Gagal mengunggah ${f.name}`);
          continue;
        }
        items.push({
          r2_key: up.data.path,
          mime_type: up.data.mime || f.type || "image/webp",
          effect: doc.effect,
        });
      }
      if (items.length === 0) return;
      const attach = await apiPost<{ panels: any[] }>(
        `author/episodes/${episodeId}/panels/upload-slides`,
        { items },
      );
      if (!attach.success || !attach.data?.panels) {
        toast.error(
          attach.message || "Gagal menyinkronkan foto menjadi slide.",
        );
        return;
      }
      onPanelsAdded?.(attach.data.panels);
      toast.success(
        `${attach.data.panels.length} foto ditambahkan ke Studio & Carousel Pembaca!`,
      );
    } finally {
      setUploadingBatch(false);
    }
  };

  const handleUploadToAssetBank = async (file: File | undefined) => {
    if (!file || !seriesId) return;
    const form = new FormData();
    form.append("file", file);
    form.append("asset_type", assetTypeUpload);
    if (assetLabel.trim()) form.append("label", assetLabel.trim());

    const res = await apiPost<{ asset: ClassicSeriesAssetRecord }>(
      `author/series/${seriesId}/classic-assets`,
      form,
    );
    if (!res.success || !res.data?.asset) {
      toast.error(res.message || "Gagal menyimpan aset ke Bank Seri.");
      return;
    }
    setAssetLabel("");
    toast.success("Aset tersimpan ke Bank Seri (SHA-256 anti-duplikat).");
    await loadAssets();
  };

  const handleDeleteAsset = async (assetId: number) => {
    if (!seriesId) return;
    const res = await apiDelete(
      `author/series/${seriesId}/classic-assets/${assetId}`,
    );
    if (res.success) {
      setAssets((prev) => prev.filter((a) => a.id !== assetId));
      toast.success("Aset dihapus dari Bank Seri.");
    }
  };

  return (
    <div className="space-y-4">
      <section className="space-y-3 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
        <div className="flex items-center justify-between">
          <span className="text-xs font-semibold text-slate-300">
            Visual, Foto & Efek ({panel.skin})
          </span>
          {episodeId > 0 ? (
            <label className="inline-flex cursor-pointer items-center gap-1.5 rounded-xl border border-indigo-400/30 bg-indigo-500/15 px-2.5 py-1 text-[11px] font-semibold text-indigo-200 hover:bg-indigo-500/25">
              <Upload className="h-3.5 w-3.5" />
              {uploadingBatch ? "Mengunggah..." : "Quick Upload Banyak Foto"}
              <input
                type="file"
                multiple
                accept="image/*"
                disabled={uploadingBatch}
                className="hidden"
                onChange={(e) => {
                  handleQuickUploadMultiSlides(e.target.files);
                  e.target.value = "";
                }}
              />
            </label>
          ) : null}
        </div>

        {panel.skin === "cover_title" ? (
          <div className="space-y-2">
            <input
              value={doc.partLabel}
              onChange={(e) => onPatchDoc({ partLabel: e.target.value })}
              placeholder="Label Part (mis. PART 01)"
              className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-1.5 text-xs text-white"
            />
            <input
              value={doc.title}
              onChange={(e) => onPatchDoc({ title: e.target.value })}
              placeholder="Judul Episode"
              className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-1.5 text-xs text-white"
            />
            <input
              value={doc.subtitle}
              onChange={(e) => onPatchDoc({ subtitle: e.target.value })}
              placeholder="Subjudul singkat"
              className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-1.5 text-xs text-white"
            />
          </div>
        ) : null}

        {panel.skin === "photo_collage" ? (
          <div className="space-y-2">
            <div className="flex flex-wrap gap-1.5">
              {(
                [
                  { id: "2_h", label: "2 Horisontal" },
                  { id: "2_v", label: "2 Vertikal" },
                  { id: "3_grid", label: "3 Grid" },
                  { id: "4_grid", label: "4 Grid" },
                ] as Array<{ id: ClassicCollageLayout; label: string }>
              ).map((lay) => (
                <button
                  key={lay.id}
                  type="button"
                  onClick={() => onPatchDoc({ collageLayout: lay.id })}
                  className={`rounded-lg border px-2.5 py-1 text-[11px] font-semibold ${
                    doc.collageLayout === lay.id
                      ? "border-indigo-400 bg-indigo-500/20 text-indigo-200"
                      : "border-white/10 bg-black/25 text-slate-400"
                  }`}
                >
                  {lay.label}
                </button>
              ))}
            </div>
            <div className="grid grid-cols-2 gap-2">
              {Array.from(
                {
                  length:
                    doc.collageLayout === "4_grid"
                      ? 4
                      : doc.collageLayout === "3_grid"
                        ? 3
                        : 2,
                },
                (_, idx) => (
                  <label
                    key={idx}
                    className="inline-flex cursor-pointer items-center justify-center gap-1 rounded-xl border border-white/10 bg-black/25 px-2.5 py-2 text-[11px] text-slate-200 hover:border-white/25"
                  >
                    <ImagePlus className="h-3.5 w-3.5" />
                    {doc.photos[idx]
                      ? `Ganti Foto #${idx + 1}`
                      : `Foto #${idx + 1}`}
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) =>
                        handleUploadSingleOrCollage(e.target.files?.[0], idx)
                      }
                    />
                  </label>
                ),
              )}
            </div>
          </div>
        ) : (
          <div className="flex flex-wrap items-center gap-2">
            <label className="inline-flex cursor-pointer items-center gap-1.5 rounded-xl border border-white/10 bg-black/30 px-3 py-1.5 text-xs text-slate-200 hover:border-white/25">
              <ImagePlus className="h-3.5 w-3.5" />
              {doc.imageUrl ? "Ganti Foto Latar" : "Unggah Foto Slide"}
              <input
                type="file"
                accept="image/*"
                className="hidden"
                onChange={(e) =>
                  handleUploadSingleOrCollage(e.target.files?.[0])
                }
              />
            </label>
          </div>
        )}

        {panel.skin !== "cover_title" ? (
          <input
            value={doc.caption}
            onChange={(e) => onPatchDoc({ caption: e.target.value })}
            placeholder="Keterangan singkat / caption bawah foto..."
            className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-1.5 text-xs text-white"
          />
        ) : null}

        <div className="space-y-2 border-t border-white/10 pt-2">
          <div className="flex items-center gap-1.5 text-[11px] font-semibold text-slate-300">
            <Sparkles className="h-3.5 w-3.5 text-amber-300" />
            Efek Visual Non-Destruktif
          </div>
          <div className="flex flex-wrap gap-1.5">
            {CLASSIC_PHOTO_EFFECTS.map((fx) => (
              <button
                key={fx.id}
                type="button"
                onClick={() =>
                  onPatchDoc({ effect: fx.id as ClassicPhotoEffect })
                }
                className={`rounded-lg border px-2.5 py-1 text-[11px] font-semibold ${
                  doc.effect === fx.id
                    ? "border-amber-400 bg-amber-500/20 text-amber-200"
                    : "border-white/10 bg-black/25 text-slate-400"
                }`}
              >
                {fx.label}
              </button>
            ))}
          </div>
        </div>

        {panel.skin !== "photo_collage" ? (
          <div className="space-y-2 border-t border-white/10 pt-2">
            <div className="flex items-center justify-between text-[11px] font-semibold text-slate-300">
              <span className="inline-flex items-center gap-1.5">
                <Crop className="h-3.5 w-3.5 text-sky-300" />
                Crop & Pan Interaktif ({doc.crop.zoom.toFixed(1)}x)
              </span>
              <button
                type="button"
                onClick={() => onPatchDoc({ crop: { x: 0, y: 0, zoom: 1 } })}
                className="inline-flex items-center gap-1 text-[10.5px] text-slate-400 hover:text-white"
              >
                <RotateCcw className="h-3 w-3" /> Reset
              </button>
            </div>
            <div className="grid grid-cols-3 gap-2 text-[10.5px] text-slate-400">
              <label className="space-y-1">
                <span>Zoom ({doc.crop.zoom.toFixed(1)}x)</span>
                <input
                  type="range"
                  min={1}
                  max={3}
                  step={0.1}
                  value={doc.crop.zoom}
                  onChange={(e) =>
                    onPatchDoc({
                      crop: clampCropTransform({
                        ...doc.crop,
                        zoom: Number(e.target.value),
                      }),
                    })
                  }
                  className="w-full"
                />
              </label>
              <label className="space-y-1">
                <span>Geser X</span>
                <input
                  type="range"
                  min={-0.5}
                  max={0.5}
                  step={0.05}
                  value={doc.crop.x}
                  onChange={(e) =>
                    onPatchDoc({
                      crop: clampCropTransform({
                        ...doc.crop,
                        x: Number(e.target.value),
                      }),
                    })
                  }
                  className="w-full"
                />
              </label>
              <label className="space-y-1">
                <span>Geser Y</span>
                <input
                  type="range"
                  min={-0.5}
                  max={0.5}
                  step={0.05}
                  value={doc.crop.y}
                  onChange={(e) =>
                    onPatchDoc({
                      crop: clampCropTransform({
                        ...doc.crop,
                        y: Number(e.target.value),
                      }),
                    })
                  }
                  className="w-full"
                />
              </label>
            </div>
          </div>
        ) : null}
      </section>

      {seriesId > 0 ? (
        <section className="space-y-2.5 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
          <div className="flex items-center justify-between">
            <span className="inline-flex items-center gap-1.5 text-xs font-semibold text-slate-300">
              <FolderOpen className="h-3.5 w-3.5 text-emerald-300" />
              Bank Aset Seri ({assets.length})
            </span>
            <select
              value={assetFilter}
              onChange={(e) => setAssetFilter(e.target.value)}
              className="rounded-lg border border-white/10 bg-[#151822] px-2 py-1 text-[11px] text-white"
            >
              <option value="">Semua Tipe</option>
              <option value="scene">Scene</option>
              <option value="backdrop">Backdrop</option>
              <option value="prop">Properti</option>
              <option value="character">Karakter</option>
            </select>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <select
              value={assetTypeUpload}
              onChange={(e) => setAssetTypeUpload(e.target.value)}
              className="rounded-xl border border-white/10 bg-[#151822] px-2 py-1.5 text-[11px] text-white"
            >
              <option value="scene">Scene</option>
              <option value="backdrop">Backdrop</option>
              <option value="prop">Properti</option>
              <option value="character">Karakter</option>
            </select>
            <input
              value={assetLabel}
              onChange={(e) => setAssetLabel(e.target.value)}
              placeholder="Label aset..."
              className="min-w-0 flex-1 rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
            />
            <label className="inline-flex cursor-pointer items-center gap-1 rounded-xl border border-emerald-400/30 bg-emerald-500/15 px-2.5 py-1.5 text-[11px] font-semibold text-emerald-200 hover:bg-emerald-500/25">
              <ImagePlus className="h-3.5 w-3.5" />
              Simpan
              <input
                type="file"
                accept="image/*"
                className="hidden"
                onChange={(e) => {
                  handleUploadToAssetBank(e.target.files?.[0]);
                  e.target.value = "";
                }}
              />
            </label>
          </div>

          {loadingAssets ? (
            <p className="text-[11px] text-slate-400">Memuat bank aset...</p>
          ) : assets.length === 0 ? (
            <p className="text-[11px] text-slate-500">
              Belum ada aset tersimpan di seri ini.
            </p>
          ) : (
            <div className="grid grid-cols-4 gap-2">
              {assets.map((a) => {
                const previewUrl = resolveMediaUrl(a.r2_key);
                return (
                  <div
                    key={a.id}
                    className="group relative overflow-hidden rounded-xl border border-white/10 bg-black/30"
                  >
                    <button
                      type="button"
                      onClick={() => applyAssetUrlToPanel(a.r2_key)}
                      title={`Pakai ${a.label || a.asset_type}`}
                      className="block w-full"
                    >
                      <img
                        src={previewUrl}
                        alt={a.label || a.asset_type}
                        className="h-16 w-full object-cover"
                      />
                    </button>
                    <button
                      type="button"
                      onClick={() => handleDeleteAsset(a.id)}
                      className="absolute right-1 top-1 hidden rounded bg-black/70 p-1 text-rose-400 group-hover:block"
                    >
                      <Trash2 className="h-3 w-3" />
                    </button>
                  </div>
                );
              })}
            </div>
          )}
        </section>
      ) : null}
    </div>
  );
};
