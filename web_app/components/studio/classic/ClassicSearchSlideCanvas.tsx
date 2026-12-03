"use client";

import React from "react";
import { Globe, Mic, MoreVertical, Search, X } from "lucide-react";
import {
  CLASSIC_FONT_FAMILY,
  CLASSIC_SAFE_INSET,
  getClassicCanvasDimensions,
  type ClassicAspectRatio,
} from "@/lib/classic-render-engine";
import { extractGoogleSearchDoc } from "@/lib/classic-search-logic";
import {
  clampClassicFontScale,
  STATUS_BAR_PRESETS,
  type ClassicPanelDocJson,
} from "@/lib/classic-studio-logic";
import {
  normalizeClassicEmojiStyle,
  type ClassicEmojiStyle,
} from "@/lib/classic-emoji";
import {
  ClassicSlideWatermark,
  ClassicStatusBar,
  ScaledSlideWrapper,
} from "./classic-canvas-chrome";
import { ClassicEmojiText } from "./ClassicEmojiText";

export interface ClassicSearchSlideCanvasProps {
  theme?: "light" | "dark";
  aspectRatio?: ClassicAspectRatio;
  watermarkText?: string;
  slideNumber?: number;
  docJson: ClassicPanelDocJson;
  defaultEmojiStyle?: ClassicEmojiStyle;
  canvasRef?: React.Ref<HTMLDivElement>;
  scale?: number;
}

function GoogleWordmark() {
  return (
    <span className="text-[22px] font-bold tracking-tight">
      <span style={{ color: "#4285F4" }}>G</span>
      <span style={{ color: "#EA4335" }}>o</span>
      <span style={{ color: "#FBBC05" }}>o</span>
      <span style={{ color: "#4285F4" }}>g</span>
      <span style={{ color: "#34A853" }}>l</span>
      <span style={{ color: "#EA4335" }}>e</span>
    </span>
  );
}

export const ClassicSearchSlideCanvas: React.FC<
  ClassicSearchSlideCanvasProps
> = ({
  theme = "light",
  aspectRatio = "4:5",
  watermarkText,
  slideNumber,
  docJson,
  defaultEmojiStyle,
  canvasRef,
  scale = 1,
}) => {
  const dark = theme === "dark";
  const dims = getClassicCanvasDimensions(aspectRatio);
  const statusBar = docJson.statusBar ?? STATUS_BAR_PRESETS.malam_2115;
  const d = extractGoogleSearchDoc(docJson);
  const fontScale = clampClassicFontScale(docJson.fontScale);
  const emojiStyle = normalizeClassicEmojiStyle(
    docJson.emojiStyle ?? defaultEmojiStyle,
  );
  const finalWatermark = String(docJson.watermarkText ?? watermarkText ?? "");
  const scaledPx = (basePx: number): string | undefined =>
    fontScale === 1
      ? undefined
      : `${Math.round(basePx * fontScale * 100) / 100}px`;

  const bg = dark ? "#1F1F1F" : "#FFFFFF";
  const surface = dark ? "#303134" : "#F8F9FA";
  const border = dark ? "#3C4043" : "#DADCE0";
  const textPrimary = dark ? "#E8EAED" : "#202124";
  const textSub = dark ? "#BDC1C6" : "#4D5156";
  const linkColor = dark ? "#8AB4F8" : "#1A0DAB";
  const activeTabColor = dark ? "#8AB4F8" : "#1A73E8";

  const tabs = [
    { id: "all", label: "Semua" },
    { id: "images", label: "Gambar" },
    { id: "news", label: "Berita" },
    { id: "videos", label: "Video" },
  ] as const;

  const rootNode = (
    <div
      ref={canvasRef}
      style={{
        width: `${dims.logicalWidth}px`,
        height: `${dims.logicalHeight}px`,
        fontFamily: CLASSIC_FONT_FAMILY,
        backgroundColor: bg,
        color: textPrimary,
      }}
      className="relative flex flex-col justify-between overflow-hidden select-none"
    >
      {/* Top Status Bar & Google Header */}
      <div style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 0` }}>
        <ClassicStatusBar statusBar={statusBar} className="mb-3" />

        <div className="flex items-center justify-between pb-2.5">
          <div className="w-7" />
          <GoogleWordmark />
          <div
            style={{ backgroundColor: "#1A73E8" }}
            className="flex h-7 w-7 items-center justify-center rounded-full text-[12px] font-bold text-white"
          >
            A
          </div>
        </div>

        {/* Search Input Pill */}
        <div
          style={{
            backgroundColor: surface,
            borderColor: border,
          }}
          className="flex items-center gap-2.5 rounded-full border px-4 py-2.5 shadow-sm"
        >
          <Search
            style={{ color: textSub }}
            className="h-4 w-4 shrink-0"
          />
          <span
            style={{ fontSize: scaledPx(14) }}
            className="min-w-0 flex-1 truncate text-[14px] font-normal"
          >
            <ClassicEmojiText
              text={d.query || "Telusuri di Google..."}
              emojiStyle={emojiStyle}
            />
          </span>
          <X style={{ color: textSub }} className="h-4 w-4 shrink-0" />
          <Mic style={{ color: "#4285F4" }} className="h-4 w-4 shrink-0" />
        </div>

        {/* Autocomplete Dropdown */}
        {d.showSuggestions && d.suggestions.length > 0 ? (
          <div
            style={{
              backgroundColor: surface,
              borderColor: border,
            }}
            className="mt-2 overflow-hidden rounded-2xl border shadow-lg"
          >
            {d.suggestions.map((sug, idx) => (
              <div
                key={idx}
                style={{
                  borderColor: border,
                  fontSize: scaledPx(13.5),
                }}
                className={`flex items-center gap-3 px-4 py-2.5 text-[13.5px] ${
                  idx > 0 ? "border-t" : ""
                }`}
              >
                <Search
                  style={{ color: textSub }}
                  className="h-3.5 w-3.5 shrink-0 opacity-75"
                />
                <span className="truncate font-medium">
                  <ClassicEmojiText text={sug} emojiStyle={emojiStyle} />
                </span>
              </div>
            ))}
          </div>
        ) : (
          /* Tabs Bar */
          <div
            style={{ borderColor: border }}
            className="mt-3 flex items-center gap-5 border-b text-[12.5px] font-semibold"
          >
            {tabs.map((tab) => {
              const active = d.activeTab === tab.id;
              return (
                <div
                  key={tab.id}
                  style={{
                    color: active ? activeTabColor : textSub,
                    borderBottomColor: active ? activeTabColor : "transparent",
                  }}
                  className="border-b-2 pb-2"
                >
                  {tab.label}
                </div>
              );
            })}
          </div>
        )}
      </div>

      {/* Results Body */}
      <div
        style={{ padding: `10px ${CLASSIC_SAFE_INSET}px 6px` }}
        className="flex-1 space-y-3.5 overflow-hidden"
      >
        {d.searchResults.map((item) => (
          <article
            key={item.id}
            style={{ borderColor: border }}
            className="space-y-1 border-b pb-3 last:border-b-0"
          >
            <div className="flex items-center justify-between gap-2">
              <div className="flex min-w-0 items-center gap-2">
                <div
                  style={{
                    backgroundColor: dark ? "#303134" : "#F1F3F4",
                    color: textSub,
                  }}
                  className="flex h-6 w-6 shrink-0 items-center justify-center rounded-full"
                >
                  <Globe className="h-3.5 w-3.5" />
                </div>
                <div className="min-w-0 leading-tight">
                  <div className="truncate text-[12px] font-semibold">
                    {item.siteName}
                  </div>
                  <div
                    style={{ color: textSub }}
                    className="truncate text-[10.5px]"
                  >
                    {item.displayUrl}
                  </div>
                </div>
              </div>
              <MoreVertical
                style={{ color: textSub }}
                className="h-3.5 w-3.5 shrink-0 opacity-70"
              />
            </div>

            <h3
              style={{
                color: linkColor,
                fontSize: scaledPx(16),
                lineHeight: scaledPx(21),
              }}
              className="line-clamp-2 text-[16px] font-medium leading-[21px]"
            >
              <ClassicEmojiText text={item.title} emojiStyle={emojiStyle} />
            </h3>

            {item.snippet ? (
              <p
                style={{
                  color: textSub,
                  fontSize: scaledPx(12.5),
                  lineHeight: scaledPx(18),
                }}
                className="line-clamp-3 text-[12.5px] leading-[18px]"
              >
                {item.dateText ? (
                  <span className="font-medium opacity-80">
                    {item.dateText} ·{" "}
                  </span>
                ) : null}
                <ClassicEmojiText text={item.snippet} emojiStyle={emojiStyle} />
              </p>
            ) : null}
          </article>
        ))}
      </div>

      <ClassicSlideWatermark
        watermarkText={finalWatermark}
        slideNumber={slideNumber}
        hideWatermark={docJson?.showWatermark === false}
      />
    </div>
  );

  return (
    <ScaledSlideWrapper
      logicalWidth={dims.logicalWidth}
      logicalHeight={dims.logicalHeight}
      scale={scale}
    >
      {rootNode}
    </ScaledSlideWrapper>
  );
};
