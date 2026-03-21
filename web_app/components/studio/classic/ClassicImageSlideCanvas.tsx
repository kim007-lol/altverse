"use client";

import React from "react";
import { ImageIcon, Sparkles } from "lucide-react";
import {
  CLASSIC_FONT_FAMILY,
  CLASSIC_SAFE_INSET,
  getClassicCanvasDimensions,
  type ClassicAspectRatio,
} from "@/lib/classic-render-engine";
import {
  STATUS_BAR_PRESETS,
  type ClassicPanelDocJson,
} from "@/lib/classic-studio-logic";
import {
  extractImageSlideDoc,
  normalizeImageSkin,
  type ClassicPhotoEffect,
} from "@/lib/classic-fase4-logic";
import {
  ClassicSlideWatermark,
  ClassicStatusBar,
  ScaledSlideWrapper,
} from "./classic-canvas-chrome";

export interface ClassicImageSlideCanvasProps {
  skin: string;
  aspectRatio?: ClassicAspectRatio;
  watermarkText?: string;
  slideNumber?: number;
  docJson: ClassicPanelDocJson;
  canvasRef?: React.Ref<HTMLDivElement>;
  scale?: number;
}

const EFFECT_FILTER: Record<ClassicPhotoEffect, string> = {
  none: "none",
  flashback_sepia: "sepia(0.72) contrast(1.06) brightness(0.96)",
  film_grain: "grayscale(0.28) contrast(1.16) brightness(0.95)",
  cold_blue: "saturate(0.8) contrast(1.08) hue-rotate(185deg) brightness(0.95)",
};

export const ClassicImageSlideCanvas: React.FC<
  ClassicImageSlideCanvasProps
> = ({
  skin,
  aspectRatio = "4:5",
  watermarkText,
  slideNumber,
  docJson,
  canvasRef,
  scale = 1,
}) => {
  const dims = getClassicCanvasDimensions(aspectRatio);
  const normSkin = normalizeImageSkin(skin);
  const doc = extractImageSlideDoc(docJson);
  const statusBar = docJson.statusBar ?? STATUS_BAR_PRESETS.malam_2115;
  const rawWatermark = String(docJson.watermarkText ?? watermarkText ?? "");
  const filterCss = EFFECT_FILTER[doc.effect] ?? "none";

  const imageStyle: React.CSSProperties = {
    filter: filterCss,
    transform: `scale(${doc.crop.zoom}) translate(${doc.crop.x * 100}%, ${
      doc.crop.y * 100
    }%)`,
    transformOrigin: "center center",
  };

  const renderBody = () => {
    if (normSkin === "cover_title") {
      return (
        <div
          ref={canvasRef}
          style={{
            width: `${dims.logicalWidth}px`,
            height: `${dims.logicalHeight}px`,
            fontFamily: CLASSIC_FONT_FAMILY,
            background:
              "radial-gradient(circle at top left, #1E293B 0%, #090D16 65%, #020617 100%)",
            color: "#FFFFFF",
          }}
          className="relative flex flex-col justify-between overflow-hidden select-none"
        >
          {doc.imageUrl ? (
            <img
              src={doc.imageUrl}
              alt={doc.title || "Cover"}
              style={imageStyle}
              className="absolute inset-0 h-full w-full object-cover opacity-55"
            />
          ) : null}
          <div
            aria-hidden="true"
            className="absolute inset-0 bg-gradient-to-t from-black/85 via-black/35 to-black/60"
          />
          {doc.effect === "film_grain" ? (
            <div
              aria-hidden="true"
              className="pointer-events-none absolute inset-0 bg-[radial-gradient(rgba(255,255,255,0.08)_1px,transparent_1px)] [background-size:6px_6px] opacity-35"
            />
          ) : null}

          <div
            style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 0` }}
            className="relative z-10"
          >
            <ClassicStatusBar statusBar={statusBar} />
          </div>

          <div
            style={{ padding: `24px ${CLASSIC_SAFE_INSET + 12}px` }}
            className="relative z-10 flex flex-1 flex-col items-center justify-center text-center"
          >
            {doc.partLabel ? (
              <span
                style={{ borderColor: doc.accentColor, color: doc.accentColor }}
                className="mb-4 inline-flex items-center gap-1.5 rounded-full border bg-black/50 px-3.5 py-1 text-[11px] font-bold uppercase tracking-[0.24em]"
              >
                <Sparkles className="h-3 w-3" />
                {doc.partLabel}
              </span>
            ) : null}
            <h1 className="text-[36px] font-extrabold leading-[1.15] tracking-tight text-white drop-shadow">
              {doc.title || "Judul Episode"}
            </h1>
            {doc.subtitle ? (
              <p className="mt-3 max-w-[380px] text-[15px] leading-relaxed text-slate-200/90">
                {doc.subtitle}
              </p>
            ) : null}
          </div>

          <div className="relative z-10">
            <ClassicSlideWatermark
              watermarkText={rawWatermark}
              slideNumber={slideNumber}
              hideWatermark={docJson?.showWatermark === false}
            />
          </div>
        </div>
      );
    }

    if (normSkin === "photo_collage") {
      const slotCount =
        doc.collageLayout === "4_grid"
          ? 4
          : doc.collageLayout === "3_grid"
            ? 3
            : 2;
      const slots = Array.from(
        { length: slotCount },
        (_, i) => doc.photos[i] || "",
      );

      return (
        <div
          ref={canvasRef}
          style={{
            width: `${dims.logicalWidth}px`,
            height: `${dims.logicalHeight}px`,
            fontFamily: CLASSIC_FONT_FAMILY,
            backgroundColor: "#0B0D14",
            color: "#FFFFFF",
          }}
          className="relative flex flex-col justify-between overflow-hidden select-none"
        >
          <div style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 0` }}>
            <ClassicStatusBar statusBar={statusBar} />
          </div>

          <div
            style={{ padding: `12px ${CLASSIC_SAFE_INSET}px` }}
            className="flex flex-1 flex-col gap-2.5 overflow-hidden"
          >
            <div
              className={`grid flex-1 gap-2 overflow-hidden ${
                doc.collageLayout === "2_v"
                  ? "grid-cols-1 grid-rows-2"
                  : "grid-cols-2 grid-rows-2"
              }`}
            >
              {slots.map((src, i) => {
                const spanClass =
                  doc.collageLayout === "2_h"
                    ? "row-span-2"
                    : doc.collageLayout === "3_grid" && i === 0
                      ? "row-span-2"
                      : "";
                return (
                  <div
                    key={i}
                    className={`relative overflow-hidden rounded-2xl border border-white/10 bg-slate-900 ${spanClass}`}
                  >
                    {src ? (
                      <img
                        src={src}
                        alt={`Kolase ${i + 1}`}
                        style={{ filter: filterCss }}
                        className="h-full w-full object-cover"
                      />
                    ) : (
                      <div className="flex h-full w-full items-center justify-center text-slate-600">
                        <ImageIcon className="h-8 w-8" />
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
            {doc.caption ? (
              <p className="rounded-xl bg-white/10 px-3 py-2 text-center text-[13px] font-medium text-white/95">
                {doc.caption}
              </p>
            ) : null}
          </div>

          <ClassicSlideWatermark
            watermarkText={rawWatermark}
            slideNumber={slideNumber}
            hideWatermark={docJson?.showWatermark === false}
          />
        </div>
      );
    }

    // upload_image: full photo slide with crop/pan/zoom + effect + optional caption
    return (
      <div
        ref={canvasRef}
        style={{
          width: `${dims.logicalWidth}px`,
          height: `${dims.logicalHeight}px`,
          fontFamily: CLASSIC_FONT_FAMILY,
          backgroundColor: "#05070C",
          color: "#FFFFFF",
        }}
        className="relative flex flex-col justify-between overflow-hidden select-none"
      >
        {doc.imageUrl ? (
          <img
            src={doc.imageUrl}
            alt={doc.caption || "Foto slide"}
            style={imageStyle}
            className="absolute inset-0 h-full w-full object-cover"
          />
        ) : (
          <div className="absolute inset-0 flex flex-col items-center justify-center gap-2 text-slate-500">
            <ImageIcon className="h-12 w-12" />
            <span className="text-xs">Belum ada foto terpasang</span>
          </div>
        )}
        {doc.effect === "film_grain" ? (
          <div
            aria-hidden="true"
            className="pointer-events-none absolute inset-0 bg-[radial-gradient(rgba(255,255,255,0.09)_1px,transparent_1px)] [background-size:6px_6px] opacity-40"
          />
        ) : null}
        <div
          aria-hidden="true"
          className="pointer-events-none absolute inset-x-0 bottom-0 h-32 bg-gradient-to-t from-black/75 to-transparent"
        />

        <div
          style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 0` }}
          className="relative z-10"
        >
          <ClassicStatusBar statusBar={statusBar} />
        </div>

        <div className="relative z-10 mt-auto">
          {doc.caption ? (
            <div style={{ padding: `0 ${CLASSIC_SAFE_INSET}px 6px` }}>
              <p className="rounded-xl bg-black/55 px-3.5 py-2 text-center text-[13.5px] font-medium text-white backdrop-blur-sm">
                {doc.caption}
              </p>
            </div>
          ) : null}
          <ClassicSlideWatermark
            watermarkText={rawWatermark}
            slideNumber={slideNumber}
            hideWatermark={docJson?.showWatermark === false}
          />
        </div>
      </div>
    );
  };

  return (
    <ScaledSlideWrapper
      logicalWidth={dims.logicalWidth}
      logicalHeight={dims.logicalHeight}
      scale={scale}
    >
      {renderBody()}
    </ScaledSlideWrapper>
  );
};
