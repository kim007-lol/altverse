"use client";

import React from "react";
import {
  Briefcase,
  Check,
  GraduationCap,
  Heart,
  MapPin,
  SlidersHorizontal,
  Star,
  X,
} from "lucide-react";
import {
  CLASSIC_FONT_FAMILY,
  CLASSIC_SAFE_INSET,
  getClassicCanvasDimensions,
  rewriteMediaForSameOriginCapture,
  type ClassicAspectRatio,
} from "@/lib/classic-render-engine";
import {
  extractBumbleMatchDoc,
  extractBumbleSwipeDoc,
  normalizeDatingSkin,
} from "@/lib/classic-dating-logic";
import {
  clampClassicFontScale,
  STATUS_BAR_PRESETS,
  type ClassicCastMember,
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

export interface ClassicDatingSlideCanvasProps {
  skin: string;
  theme?: "light" | "dark";
  aspectRatio?: ClassicAspectRatio;
  watermarkText?: string;
  slideNumber?: number;
  cast: ClassicCastMember[];
  docJson: ClassicPanelDocJson;
  defaultEmojiStyle?: ClassicEmojiStyle;
  canvasRef?: React.Ref<HTMLDivElement>;
  scale?: number;
}

function MatchAvatar({
  src,
  name,
  size = 112,
}: {
  src?: string;
  name: string;
  size?: number;
}) {
  const safeSrc = rewriteMediaForSameOriginCapture(src);
  const initial = (name || "A").trim().charAt(0).toUpperCase() || "A";
  return (
    <div
      style={{ width: size, height: size }}
      className="shrink-0 overflow-hidden rounded-full border-4 border-white bg-zinc-900 shadow-xl"
    >
      {safeSrc ? (
        <img
          src={safeSrc}
          alt={name}
          crossOrigin="anonymous"
          className="h-full w-full object-cover"
        />
      ) : (
        <div
          style={{ fontSize: Math.round(size * 0.36) }}
          className="flex h-full w-full items-center justify-center bg-gradient-to-br from-amber-700 to-zinc-900 font-extrabold text-white"
        >
          {initial}
        </div>
      )}
    </div>
  );
}

export const ClassicDatingSlideCanvas: React.FC<
  ClassicDatingSlideCanvasProps
> = ({
  skin,
  theme = "light",
  aspectRatio = "4:5",
  watermarkText,
  slideNumber,
  docJson,
  defaultEmojiStyle,
  canvasRef,
  scale = 1,
}) => {
  const safeSkin = normalizeDatingSkin(skin);
  const dark = theme === "dark";
  const dims = getClassicCanvasDimensions(aspectRatio);
  const statusBar = docJson.statusBar ?? STATUS_BAR_PRESETS.malam_2115;
  const fontScale = clampClassicFontScale(docJson.fontScale);
  const emojiStyle = normalizeClassicEmojiStyle(
    docJson.emojiStyle ?? defaultEmojiStyle,
  );
  const finalWatermark = String(docJson.watermarkText ?? watermarkText ?? "");
  const scaledPx = (basePx: number): string | undefined =>
    fontScale === 1
      ? undefined
      : `${Math.round(basePx * fontScale * 100) / 100}px`;

  if (safeSkin === "bumble_match") {
    const d = extractBumbleMatchDoc(docJson);
    const rootNode = (
      <div
        ref={canvasRef}
        style={{
          width: `${dims.logicalWidth}px`,
          height: `${dims.logicalHeight}px`,
          fontFamily: CLASSIC_FONT_FAMILY,
          background: dark
            ? "linear-gradient(165deg, #2B2108 0%, #1C1606 55%, #110F0A 100%)"
            : "linear-gradient(165deg, #FFD23F 0%, #FFC629 52%, #F5AF19 100%)",
          color: dark ? "#FEF3C7" : "#1A1A1A",
        }}
        className="relative flex flex-col justify-between overflow-hidden select-none"
      >
        <div style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 0` }}>
          <ClassicStatusBar statusBar={statusBar} />
        </div>

        <div className="flex flex-1 flex-col items-center justify-center px-8 text-center">
          <div className="mb-4 inline-flex items-center gap-1.5 rounded-full bg-black/10 px-3.5 py-1 text-[11.5px] font-extrabold uppercase tracking-widest">
            <span>bumble</span>
          </div>

          <h2
            style={{
              fontSize: scaledPx(34),
              lineHeight: scaledPx(40),
            }}
            className="text-[34px] font-black tracking-tight"
          >
            <ClassicEmojiText text={d.headline} emojiStyle={emojiStyle} />
          </h2>

          {d.expiryText ? (
            <span
              className={`mt-2 rounded-full px-3 py-0.5 text-[11.5px] font-bold ${
                dark
                  ? "bg-amber-400/20 text-amber-200"
                  : "bg-black/10 text-[#1A1A1A]"
              }`}
            >
              {d.expiryText}
            </span>
          ) : null}

          {/* Two overlapping avatars */}
          <div className="my-7 flex items-center justify-center">
            <div className="-mr-4 -rotate-3">
              <MatchAvatar src={d.matchAvatarUrl} name={d.matchName} size={118} />
            </div>
            <div className="z-10 flex h-11 w-11 items-center justify-center rounded-full bg-white text-[#FFC629] shadow-lg">
              <Heart className="h-5 w-5 fill-[#FFC629]" />
            </div>
            <div className="-ml-4 rotate-3">
              <MatchAvatar
                src={d.secondAvatarUrl}
                name={d.secondName}
                size={118}
              />
            </div>
          </div>

          <p className="text-[15px] font-extrabold">
            {d.matchName} &amp; {d.secondName}
          </p>

          <p
            style={{
              fontSize: scaledPx(14),
              lineHeight: scaledPx(20),
            }}
            className="mt-2 max-w-[360px] text-[14px] leading-[20px] opacity-85"
          >
            <ClassicEmojiText text={d.subtitle} emojiStyle={emojiStyle} />
          </p>

          {/* CTA Bar */}
          <div className="mt-7 w-full max-w-[330px] space-y-2.5">
            <div
              style={{
                backgroundColor: dark ? "#FFC629" : "#1A1A1A",
                color: dark ? "#1A1A1A" : "#FFFFFF",
              }}
              className="w-full rounded-full py-3.5 text-center text-[15px] font-bold shadow-md"
            >
              <ClassicEmojiText text={d.ctaText} emojiStyle={emojiStyle} />
            </div>
            <div className="text-[12.5px] font-semibold opacity-70">
              Lanjut cari pasangan lain
            </div>
          </div>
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
  }

  // Default: bumble_swipe
  const d = extractBumbleSwipeDoc(docJson);
  const photoSrc = rewriteMediaForSameOriginCapture(d.cardPhotoUrl);
  const isLeft = d.swipeState === "left";
  const isRight = d.swipeState === "right";
  const cardTransform = isLeft
    ? "rotate(-4deg) translateX(-10px)"
    : isRight
      ? "rotate(4deg) translateX(10px)"
      : "none";

  const rootNode = (
    <div
      ref={canvasRef}
      style={{
        width: `${dims.logicalWidth}px`,
        height: `${dims.logicalHeight}px`,
        fontFamily: CLASSIC_FONT_FAMILY,
        backgroundColor: dark ? "#121214" : "#FAF9F6",
        color: dark ? "#F4F4F5" : "#1A1A1A",
      }}
      className="relative flex flex-col justify-between overflow-hidden select-none"
    >
      <div style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 6px` }}>
        <ClassicStatusBar statusBar={statusBar} />
        <div className="mt-2.5 flex items-center justify-between">
          <div className="w-6" />
          <span className="text-[20px] font-black tracking-tight text-[#F5B800]">
            bumble
          </span>
          <SlidersHorizontal className="h-5 w-5 opacity-60" />
        </div>
      </div>

      {/* Main Swipe Card */}
      <div
        style={{ padding: `4px ${CLASSIC_SAFE_INSET}px 8px` }}
        className="flex min-h-0 flex-1 flex-col items-center justify-center"
      >
        <div
          style={{ transform: cardTransform }}
          className="relative flex h-full w-full flex-col justify-between overflow-hidden rounded-[26px] bg-gradient-to-br from-zinc-800 via-zinc-900 to-black text-white shadow-xl"
        >
          {photoSrc ? (
            <img
              src={photoSrc}
              alt={d.name}
              crossOrigin="anonymous"
              className="absolute inset-0 h-full w-full object-cover"
            />
          ) : (
            <div className="absolute inset-0 flex items-center justify-center bg-gradient-to-br from-amber-600/40 via-zinc-800 to-zinc-950">
              <span className="text-[76px] font-black text-white/20">
                {(d.name || "K").slice(0, 1).toUpperCase()}
              </span>
            </div>
          )}

          {/* Subtle gradient scrim for high-contrast text */}
          <div className="absolute inset-0 bg-gradient-to-b from-black/45 via-transparent to-black/88" />

          {/* Top photo segments indicator */}
          <div className="relative z-10 px-4 pt-3">
            <div className="flex gap-1.5">
              {Array.from({ length: d.photoCount }, (_, i) => {
                const active = i + 1 === d.activePhotoIndex;
                return (
                  <div
                    key={i}
                    className={`h-[3.5px] flex-1 rounded-full ${
                      active ? "bg-white" : "bg-white/35"
                    }`}
                  />
                );
              })}
            </div>
          </div>

          {/* Swipe Stamp Overlay */}
          {isLeft ? (
            <div className="pointer-events-none absolute right-6 top-12 z-20 rotate-12 rounded-xl border-4 border-rose-500 bg-rose-500/20 px-4 py-1 text-[24px] font-black tracking-widest text-rose-400">
              NOPE
            </div>
          ) : null}
          {isRight ? (
            <div className="pointer-events-none absolute left-6 top-12 z-20 -rotate-12 rounded-xl border-4 border-[#FFC629] bg-[#FFC629]/20 px-4 py-1 text-[24px] font-black tracking-widest text-[#FFC629]">
              LIKE
            </div>
          ) : null}

          {/* Bottom Profile Details */}
          <div className="relative z-10 mt-auto px-5 pb-5">
            <div className="flex items-center gap-2">
              <h3
                style={{ fontSize: scaledPx(26), lineHeight: scaledPx(30) }}
                className="truncate text-[26px] font-extrabold leading-[30px]"
              >
                {d.name}
                {d.age ? `, ${d.age}` : ""}
              </h3>
              {d.verified ? (
                <span className="inline-flex h-5 w-5 shrink-0 items-center justify-center rounded-full bg-[#1D9BF0] text-white">
                  <Check className="h-3.5 w-3.5 stroke-[3]" />
                </span>
              ) : null}
            </div>

            <div className="mt-1.5 space-y-1 text-[12.5px] text-white/90">
              {d.job ? (
                <div className="flex items-center gap-1.5">
                  <Briefcase className="h-3.5 w-3.5 shrink-0 text-[#FFC629]" />
                  <span className="truncate">{d.job}</span>
                </div>
              ) : null}
              {d.school ? (
                <div className="flex items-center gap-1.5">
                  <GraduationCap className="h-3.5 w-3.5 shrink-0 text-[#FFC629]" />
                  <span className="truncate">{d.school}</span>
                </div>
              ) : null}
              {d.distance ? (
                <div className="flex items-center gap-1.5 text-white/75">
                  <MapPin className="h-3.5 w-3.5 shrink-0" />
                  <span className="truncate">{d.distance}</span>
                </div>
              ) : null}
            </div>

            {d.bio ? (
              <p
                style={{
                  fontSize: scaledPx(13.5),
                  lineHeight: scaledPx(18.5),
                }}
                className="mt-2.5 line-clamp-3 whitespace-pre-line text-[13.5px] leading-[18.5px] text-white/95"
              >
                <ClassicEmojiText text={d.bio} emojiStyle={emojiStyle} />
              </p>
            ) : null}
          </div>
        </div>
      </div>

      {/* Bottom Bumble Action Buttons */}
      <div className="flex items-center justify-center gap-6 pb-2 pt-1">
        <div
          style={{
            boxShadow: isLeft
              ? "0 0 0 4px rgba(244,63,94,0.35), 0 8px 20px rgba(244,63,94,0.35)"
              : undefined,
          }}
          className={`flex h-13 w-13 items-center justify-center rounded-full border shadow-md ${
            isLeft
              ? "border-rose-500 bg-rose-500 text-white"
              : dark
                ? "border-zinc-700 bg-zinc-900 text-zinc-200"
                : "border-zinc-200 bg-white text-zinc-800"
          }`}
        >
          <X className="h-6 w-6 stroke-[2.5]" />
        </div>
        <div
          className={`flex h-11 w-11 items-center justify-center rounded-full border shadow-sm ${
            dark
              ? "border-zinc-700 bg-zinc-900 text-[#FFC629]"
              : "border-zinc-200 bg-white text-[#F5B800]"
          }`}
        >
          <Star className="h-5 w-5 fill-current" />
        </div>
        <div
          style={{
            boxShadow: isRight
              ? "0 0 0 4px rgba(255,198,41,0.42), 0 8px 22px rgba(255,198,41,0.45)"
              : undefined,
          }}
          className={`flex h-13 w-13 items-center justify-center rounded-full border shadow-md ${
            isRight
              ? "border-[#FFC629] bg-[#FFC629] text-[#1A1A1A]"
              : dark
                ? "border-zinc-700 bg-zinc-900 text-[#FFC629]"
                : "border-zinc-200 bg-white text-[#F5B800]"
          }`}
        >
          <Heart className="h-6 w-6 fill-current" />
        </div>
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
