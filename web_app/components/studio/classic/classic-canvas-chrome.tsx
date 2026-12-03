"use client";

import React, { useState } from "react";
import { Bluetooth, Plane, Wifi } from "lucide-react";
import {
  CLASSIC_DEFAULT_WATERMARK,
  CLASSIC_SAFE_INSET,
  clampWatermarkText,
  rewriteMediaForSameOriginCapture,
} from "@/lib/classic-render-engine";
import type {
  ClassicCastMember,
  ClassicStatusBarConfig,
} from "@/lib/classic-studio-logic";
import { parseSocialTextTokens } from "@/lib/classic-post-logic";
import type { ClassicEmojiStyle } from "@/lib/classic-emoji";
import { ClassicEmojiText } from "./ClassicEmojiText";

export function ClassicStatusBar({
  statusBar,
  className = "",
}: {
  statusBar: ClassicStatusBarConfig;
  className?: string;
}) {
  const battery = Math.max(0, Math.min(100, statusBar.battery ?? 80));
  const signalBars = Math.max(0, Math.min(4, statusBar.signalBars ?? 4));
  const showPercent = statusBar.showBatteryPercent !== false;

  return (
    <div
      className={`flex items-center justify-between text-[12px] font-semibold tracking-tight opacity-90 ${className}`}
    >
      <div className="flex items-center gap-1.5">
        <span>{statusBar.time || "21:15"}</span>
      </div>
      <div className="flex items-center gap-1.5">
        {statusBar.bluetooth ? (
          <Bluetooth className="h-3 w-3 opacity-80" />
        ) : null}
        {statusBar.airplaneMode ? (
          <Plane className="h-3.5 w-3.5" />
        ) : (
          <>
            {statusBar.carrier ? (
              <span className="text-[10.5px] opacity-75">
                {statusBar.carrier}
              </span>
            ) : null}
            <div
              className="flex items-end gap-[1.5px] h-2.5"
              aria-hidden="true"
            >
              {[1, 2, 3, 4].map((bar) => (
                <span
                  key={bar}
                  style={{ height: `${bar * 25}%` }}
                  className={`w-[2px] rounded-[1px] bg-current ${
                    bar <= signalBars ? "opacity-90" : "opacity-25"
                  }`}
                />
              ))}
            </div>
            {statusBar.network === "Wi-Fi" ? (
              <Wifi className="h-3.5 w-3.5" />
            ) : (
              <span className="text-[11px] font-bold">
                {statusBar.network || "5G"}
              </span>
            )}
          </>
        )}
        <div className="flex items-center gap-1">
          <div className="flex h-3 w-6 items-center rounded-[4px] border border-current p-[1.5px]">
            <div
              style={{
                width: `${battery}%`,
                backgroundColor: battery <= 15 ? "#EF4444" : "currentColor",
              }}
              className="h-full rounded-[2px]"
            />
          </div>
          {showPercent ? (
            <span className="text-[10px] font-bold">{battery}%</span>
          ) : null}
        </div>
      </div>
    </div>
  );
}

export function ClassicAvatar({
  participant,
  size = 36,
  ringGradient = false,
}: {
  participant: ClassicCastMember;
  size?: number;
  ringGradient?: boolean;
}) {
  const safeUrl = rewriteMediaForSameOriginCapture(participant.avatar_url);
  const [imgFailed, setImgFailed] = useState(false);
  const inner =
    safeUrl && !imgFailed ? (
      <img
        src={safeUrl}
        alt={participant.display_name}
        width={size}
        height={size}
        style={{ width: size, height: size }}
        onError={() => setImgFailed(true)}
        className="shrink-0 rounded-full object-cover"
      />
    ) : (
      <div
        style={{
          width: size,
          height: size,
          backgroundColor: participant.avatar_color || "#6366F1",
        }}
        className="flex shrink-0 items-center justify-center rounded-full text-sm font-bold text-white"
      >
        {(participant.display_name || "K").slice(0, 1).toUpperCase()}
      </div>
    );

  if (!ringGradient) return inner;
  return (
    <div
      className="shrink-0 rounded-full p-[2px]"
      style={{
        background: "linear-gradient(45deg, #F59E0B, #EC4899 55%, #8B5CF6)",
      }}
    >
      <div className="rounded-full bg-white p-[1.5px] dark:bg-black">
        {inner}
      </div>
    </div>
  );
}

export function ClassicVerifiedBadge({
  tier,
  size = 15,
}: {
  tier?: "none" | "blue" | "gold" | "grey";
  size?: number;
}) {
  if (!tier || tier === "none") return null;
  const fill =
    tier === "gold" ? "#EAB308" : tier === "grey" ? "#94A3B8" : "#1D9BF0";
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      aria-label={`Verified ${tier}`}
      className="inline-block shrink-0"
    >
      <circle cx="12" cy="12" r="10" fill={fill} />
      <path
        d="M8.5 12.2 L10.8 14.5 L15.6 9.5"
        stroke={tier === "gold" ? "#111827" : "#FFFFFF"}
        strokeWidth="2.4"
        strokeLinecap="round"
        strokeLinejoin="round"
        fill="none"
      />
    </svg>
  );
}

export function HighlightedSocialText({
  text,
  accentColor = "#1D9BF0",
  emojiStyle = "native",
}: {
  text: string;
  accentColor?: string;
  emojiStyle?: ClassicEmojiStyle;
}) {
  const tokens = parseSocialTextTokens(text);
  return (
    <>
      {tokens.map((tok, i) =>
        tok.highlight ? (
          <span key={i} style={{ color: accentColor }} className="font-medium">
            {tok.text}
          </span>
        ) : (
          <React.Fragment key={i}>
            <ClassicEmojiText text={tok.text} emojiStyle={emojiStyle} />
          </React.Fragment>
        ),
      )}
    </>
  );
}

export function ClassicSlideWatermark({
  watermarkText,
  slideNumber,
  hideWatermark = false,
  className = "",
}: {
  watermarkText?: string;
  slideNumber?: number;
  hideWatermark?: boolean;
  className?: string;
}) {
  if (hideWatermark) {
    return (
      <div
        style={{ padding: `6px ${CLASSIC_SAFE_INSET}px 12px` }}
        className={`flex flex-col gap-1 ${className}`}
      >
        <div className="mx-auto h-1 w-28 rounded-full bg-current opacity-20" />
      </div>
    );
  }
  const clamped = clampWatermarkText(watermarkText);
  const hasCustomAuthor =
    Boolean(watermarkText?.trim()) && clamped !== CLASSIC_DEFAULT_WATERMARK;
  return (
    <div
      style={{ padding: `8px ${CLASSIC_SAFE_INSET}px 14px` }}
      className={`flex flex-col gap-1.5 ${className}`}
    >
      <div className="flex items-center justify-between gap-2 text-[11px] font-semibold opacity-65">
        <span className="min-w-0 truncate">
          {CLASSIC_DEFAULT_WATERMARK}
          {hasCustomAuthor ? ` · ${clamped}` : ""}
        </span>
        {slideNumber ? <span className="shrink-0">{slideNumber}</span> : null}
      </div>
      <div className="mx-auto h-1 w-28 rounded-full bg-current opacity-20" />
    </div>
  );
}

export function ScaledSlideWrapper({
  logicalWidth,
  logicalHeight,
  scale = 1,
  children,
}: {
  logicalWidth: number;
  logicalHeight: number;
  scale?: number;
  children: React.ReactNode;
}) {
  if (scale === 1) return <>{children}</>;
  return (
    <div
      style={{
        width: `${Math.round(logicalWidth * scale)}px`,
        height: `${Math.round(logicalHeight * scale)}px`,
      }}
      className="relative overflow-hidden rounded-[22px] shadow-2xl"
    >
      <div
        style={{
          transform: `scale(${scale})`,
          transformOrigin: "top left",
          width: `${logicalWidth}px`,
          height: `${logicalHeight}px`,
        }}
      >
        {children}
      </div>
    </div>
  );
}
