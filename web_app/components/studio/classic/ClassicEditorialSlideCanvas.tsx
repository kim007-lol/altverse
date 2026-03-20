"use client";

import React from "react";
import {
  Camera,
  Disc3,
  Flashlight,
  Lock,
  Mic,
  MicOff,
  Music2,
  Pause,
  PhoneOff,
  Video,
  Volume2,
} from "lucide-react";
import {
  CLASSIC_FONT_FAMILY,
  CLASSIC_SAFE_INSET,
  getClassicCanvasDimensions,
  type ClassicAspectRatio,
} from "@/lib/classic-render-engine";
import {
  clampClassicFontScale,
  resolvePanelParticipant,
  STATUS_BAR_PRESETS,
  type ClassicCastMember,
  type ClassicPanelDocJson,
} from "@/lib/classic-studio-logic";
import {
  CLASSIC_NARRATION_PALETTES,
  CLASSIC_WALLPAPER_PRESETS,
  extractCallDoc,
  extractLockscreenDoc,
  extractNarrationDoc,
  normalizeCallSkin,
  normalizeNarrationSkin,
} from "@/lib/classic-fase3-logic";
import {
  ClassicAvatar,
  ClassicSlideWatermark,
  ClassicStatusBar,
  ScaledSlideWrapper,
} from "./classic-canvas-chrome";

export interface ClassicEditorialSlideCanvasProps {
  mode: "narration" | "lockscreen" | "call" | string;
  skin: string;
  theme?: "light" | "dark";
  aspectRatio?: ClassicAspectRatio;
  watermarkText?: string;
  slideNumber?: number;
  cast: ClassicCastMember[];
  docJson: ClassicPanelDocJson;
  canvasRef?: React.Ref<HTMLDivElement>;
  scale?: number;
}

const APP_BADGE_MAP: Record<string, { label: string; bg: string }> = {
  imessage: { label: "Messages", bg: "#22C55E" },
  whatsapp: { label: "WhatsApp", bg: "#10B981" },
  instagram: { label: "Instagram", bg: "#E1306C" },
  x: { label: "X", bg: "#0F172A" },
  tiktok: { label: "TikTok", bg: "#FE2C55" },
};

export const ClassicEditorialSlideCanvas: React.FC<
  ClassicEditorialSlideCanvasProps
> = ({
  mode,
  skin,
  aspectRatio = "4:5",
  watermarkText,
  slideNumber,
  cast,
  docJson,
  canvasRef,
  scale = 1,
}) => {
  const dims = getClassicCanvasDimensions(aspectRatio);
  const statusBar = docJson.statusBar ?? STATUS_BAR_PRESETS.malam_2115;
  const overrides = docJson.participantNameOverrides;
  const rawWatermark = String(docJson.watermarkText ?? watermarkText ?? "");
  const normMode = mode.trim().toLowerCase();
  const fontScale = clampClassicFontScale(docJson.fontScale);
  const scaledPx = (basePx: number): string | undefined =>
    fontScale === 1 ? undefined : `${Math.round(basePx * fontScale * 100) / 100}px`;

  // ── NARRATION (8 Paper / Canvas Skins) ──────────────────────
  const renderNarration = () => {
    const narSkin = normalizeNarrationSkin(skin);
    const pal = CLASSIC_NARRATION_PALETTES[narSkin];
    const nar = extractNarrationDoc(docJson);

    const fontFamily =
      nar.fontStyle === "serif"
        ? "Georgia, Cambria, 'Times New Roman', serif"
        : nar.fontStyle === "mono"
          ? "'Courier New', ui-monospace, SFMono-Regular, monospace"
          : CLASSIC_FONT_FAMILY;

    const highlightBg =
      nar.highlightColor === "yellow"
        ? "rgba(253, 224, 71, 0.55)"
        : nar.highlightColor === "pink"
          ? "rgba(249, 168, 212, 0.55)"
          : nar.highlightColor === "green"
            ? "rgba(110, 231, 183, 0.55)"
            : nar.highlightColor === "blue"
              ? "rgba(125, 211, 252, 0.55)"
              : "transparent";

    const paperBgStyle: React.CSSProperties =
      narSkin === "ruled_paper"
        ? {
            backgroundColor: pal.bg,
            backgroundImage: `linear-gradient(90deg, transparent 42px, rgba(239,68,68,0.35) 42px, rgba(239,68,68,0.35) 43px, transparent 43px), repeating-linear-gradient(180deg, transparent 0px, transparent 27px, ${pal.line} 27px, ${pal.line} 28px)`,
          }
        : narSkin === "crumpled_paper"
          ? {
              backgroundColor: pal.bg,
              backgroundImage:
                "linear-gradient(135deg, rgba(15,23,42,0.03) 25%, transparent 25%), linear-gradient(225deg, rgba(15,23,42,0.04) 25%, transparent 25%), linear-gradient(45deg, rgba(15,23,42,0.03) 25%, transparent 25%)",
            }
          : { backgroundColor: pal.bg };

    return (
      <div
        ref={canvasRef}
        style={{
          width: `${dims.logicalWidth}px`,
          height: `${dims.logicalHeight}px`,
          fontFamily: CLASSIC_FONT_FAMILY,
          color: pal.text,
          ...paperBgStyle,
        }}
        className="relative flex flex-col justify-between overflow-hidden select-none"
      >
        {narSkin === "creative_bg" && nar.backgroundImage ? (
          <img
            src={nar.backgroundImage}
            alt="Backdrop"
            className="absolute inset-0 h-full w-full object-cover opacity-55"
          />
        ) : null}

        {narSkin === "sticky_yellow" ? (
          <div
            aria-hidden="true"
            className="pointer-events-none absolute right-0 top-0 h-14 w-14 bg-gradient-to-bl from-black/15 to-transparent"
          />
        ) : null}

        <div
          style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 0` }}
          className="relative z-10"
        >
          <ClassicStatusBar statusBar={statusBar} />
        </div>

        <div
          style={{
            padding: `18px ${CLASSIC_SAFE_INSET + (narSkin === "ruled_paper" ? 18 : 0)}px`,
            fontFamily,
            textAlign: nar.textAlign,
          }}
          className={`relative z-10 flex flex-1 flex-col justify-center gap-4 overflow-hidden ${
            narSkin === "creative_bg"
              ? "mx-5 my-4 rounded-3xl bg-black/55 backdrop-blur-md"
              : ""
          }`}
        >
          {nar.sceneHeader ? (
            <p
              style={{ color: pal.accent, fontSize: scaledPx(11) }}
              className="text-[11px] font-bold uppercase tracking-[0.22em]"
            >
              {nar.sceneHeader}
            </p>
          ) : null}
          {nar.title ? (
            <h2
              style={{ fontSize: scaledPx(22) }}
              className="text-[22px] font-bold leading-snug"
            >
              {nar.title}
            </h2>
          ) : null}
          <p
            style={{
              fontSize: `${Math.round(nar.fontSizePx * fontScale * 100) / 100}px`,
              lineHeight: `${Math.round(nar.fontSizePx * fontScale * 1.55)}px`,
              fontWeight: nar.bold ? 700 : 400,
              fontStyle: nar.italic ? "italic" : "normal",
            }}
            className="whitespace-pre-line"
          >
            {nar.highlightColor !== "none" ? (
              <span
                style={{ backgroundColor: highlightBg }}
                className="rounded px-1.5 py-0.5"
              >
                {nar.text}
              </span>
            ) : (
              nar.text
            )}
          </p>

          {nar.photos.length > 0 ? (
            <div
              className={`grid gap-2 ${
                nar.photos.length === 1 ? "grid-cols-1" : "grid-cols-2"
              }`}
            >
              {nar.photos.slice(0, 2).map((src, idx) => (
                <img
                  key={idx}
                  src={src}
                  alt={`Narasi ${idx + 1}`}
                  className="max-h-40 w-full rounded-xl object-cover shadow"
                />
              ))}
            </div>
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
  };

  // ── LOCKSCREEN iOS + MUSIC PLAYER + STACKED NOTIFICATIONS (<= 8) ──
  const renderLockscreen = () => {
    const lock = extractLockscreenDoc(docJson);
    const bgCss =
      CLASSIC_WALLPAPER_PRESETS[lock.wallpaperPreset] ??
      CLASSIC_WALLPAPER_PRESETS.midnight;

    return (
      <div
        ref={canvasRef}
        style={{
          width: `${dims.logicalWidth}px`,
          height: `${dims.logicalHeight}px`,
          fontFamily: CLASSIC_FONT_FAMILY,
          backgroundImage: bgCss,
          color: "#FFFFFF",
        }}
        className="relative flex flex-col justify-between overflow-hidden select-none"
      >
        {lock.wallpaperUrl ? (
          <img
            src={lock.wallpaperUrl}
            alt="Wallpaper"
            className="absolute inset-0 h-full w-full object-cover opacity-100"
          />
        ) : null}
        <div
          aria-hidden="true"
          className="absolute inset-0 bg-gradient-to-b from-black/30 via-transparent to-black/60"
        />

        <div
          style={{ padding: `14px ${CLASSIC_SAFE_INSET}px 0` }}
          className="relative z-10"
        >
          <ClassicStatusBar statusBar={statusBar} />
          {lock.showDynamicIsland ? (
            <div className="mx-auto mt-1 h-5 w-24 rounded-full bg-black/90 ring-1 ring-white/15" />
          ) : null}

          <div className="mt-4 flex flex-col items-center text-center">
            <div className="flex items-center gap-1.5 text-[12px] font-semibold text-white/85">
              {lock.showLockIcon ? <Lock className="h-3.5 w-3.5" /> : null}
              <span>{lock.lockDate}</span>
            </div>
            <div className="mt-1 text-[64px] font-bold leading-none tracking-tight">
              {lock.lockTime}
            </div>
          </div>
        </div>

        <div
          style={{ padding: `8px ${CLASSIC_SAFE_INSET}px` }}
          className="relative z-10 flex flex-1 flex-col justify-end gap-2.5 overflow-hidden"
        >
          {lock.musicPlayer.enabled ? (
            <div className="flex items-center gap-3 rounded-2xl border border-white/20 bg-white/15 p-3 backdrop-blur-md">
              <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-sky-500/35">
                <Music2 className="h-5 w-5 text-sky-200" />
              </div>
              <div className="min-w-0 flex-1">
                <p className="truncate text-[13px] font-bold">
                  {lock.musicPlayer.title}
                </p>
                <p className="truncate text-[11px] text-white/75">
                  {lock.musicPlayer.artist}
                </p>
                <div className="mt-1.5 h-1 w-full overflow-hidden rounded-full bg-white/25">
                  <div
                    style={{
                      width: `${Math.round(lock.musicPlayer.progress * 100)}%`,
                    }}
                    className="h-full rounded-full bg-white"
                  />
                </div>
              </div>
              <Pause className="h-4 w-4 shrink-0 text-white" />
            </div>
          ) : null}

          <div className="space-y-1.5">
            {lock.notifications.map((n) => {
              const sender = resolvePanelParticipant(
                cast,
                n.senderId,
                overrides,
              );
              const badge = APP_BADGE_MAP[n.app] ?? APP_BADGE_MAP.imessage;
              return (
                <div
                  key={n.id}
                  className="flex items-start gap-2.5 rounded-2xl border border-white/15 bg-black/45 px-3 py-2.5 backdrop-blur-md"
                >
                  <ClassicAvatar participant={sender} size={34} />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center justify-between text-[11.5px]">
                      <div className="flex items-center gap-1.5">
                        <span className="font-bold">{sender.display_name}</span>
                        <span
                          style={{ backgroundColor: badge.bg }}
                          className="rounded px-1.5 py-0.5 text-[9px] font-bold uppercase text-white"
                        >
                          {badge.label}
                        </span>
                      </div>
                      <span className="text-[10.5px] text-white/65">
                        {n.time}
                      </span>
                    </div>
                    <p
                      style={{
                        fontSize: scaledPx(13),
                        lineHeight: scaledPx(17),
                      }}
                      className="mt-0.5 line-clamp-2 text-[13px] leading-[17px] text-white/95"
                    >
                      {n.text}
                    </p>
                  </div>
                </div>
              );
            })}
          </div>

          <div className="flex items-center justify-between px-4 pt-1 opacity-85">
            <span className="flex h-9 w-9 items-center justify-center rounded-full bg-white/15">
              <Flashlight className="h-4 w-4" />
            </span>
            <span className="flex h-9 w-9 items-center justify-center rounded-full bg-white/15">
              <Camera className="h-4 w-4" />
            </span>
          </div>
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
  };

  // ── CALL (iOS Audio, FaceTime Video, Group FaceTime <=6, Discord VC) ──
  const renderCall = () => {
    const callSkin = normalizeCallSkin(skin);
    const call = extractCallDoc(docJson);
    const primary = resolvePanelParticipant(cast, call.contactId, overrides);
    const participants =
      call.participantKeys.length > 0
        ? call.participantKeys.map((k) =>
            resolvePanelParticipant(cast, k, overrides),
          )
        : cast.length > 0
          ? cast.slice(0, 6)
          : [primary];

    const isDiscordVc = callSkin === "discord_call";
    const isGroup = callSkin === "group_facetime" || isDiscordVc;

    return (
      <div
        ref={canvasRef}
        style={{
          width: `${dims.logicalWidth}px`,
          height: `${dims.logicalHeight}px`,
          fontFamily: CLASSIC_FONT_FAMILY,
          background: isDiscordVc
            ? "#1E1F22"
            : "radial-gradient(circle at top, #1E293B 0%, #090D16 68%, #020408 100%)",
          color: "#FFFFFF",
        }}
        className="relative flex flex-col justify-between overflow-hidden select-none"
      >
        <div style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 0` }}>
          <ClassicStatusBar statusBar={statusBar} />
        </div>

        <div
          style={{ padding: `12px ${CLASSIC_SAFE_INSET}px` }}
          className="flex flex-1 flex-col justify-between"
        >
          {isGroup ? (
            <div className="flex flex-1 flex-col justify-center gap-3">
              <div className="flex items-center justify-between text-[13px] font-semibold text-white/80">
                <span>
                  {isDiscordVc
                    ? `Discord · ${call.channelName}`
                    : "Group FaceTime"}
                </span>
                <span className="text-emerald-400">{call.callDuration}</span>
              </div>
              <div
                className={`grid gap-3 ${
                  participants.length <= 2 ? "grid-cols-1" : "grid-cols-2"
                }`}
              >
                {participants.slice(0, 6).map((p, idx) => (
                  <div
                    key={p.char_key + idx}
                    className={`flex flex-col items-center justify-center gap-2 rounded-2xl border p-4 ${
                      idx === 0
                        ? "border-emerald-400 bg-white/10"
                        : "border-white/10 bg-white/5"
                    }`}
                  >
                    <ClassicAvatar participant={p} size={52} />
                    <span className="text-[13px] font-semibold">
                      {p.display_name}
                    </span>
                  </div>
                ))}
              </div>
            </div>
          ) : (
            <div className="relative flex flex-1 flex-col items-center justify-center text-center">
              {callSkin === "ios_video" ? (
                <div className="mb-4 flex items-center gap-2 rounded-full bg-white/10 px-3 py-1 text-[11px] font-semibold">
                  <Video className="h-3.5 w-3.5 text-emerald-400" />
                  <span>FaceTime Video · PIP Aktif</span>
                </div>
              ) : (
                <Disc3 className="mb-2 h-4 w-4 text-white/40" />
              )}
              <ClassicAvatar participant={primary} size={108} />
              <h2 className="mt-4 text-[26px] font-bold">
                {primary.display_name}
              </h2>
              <p className="mt-1 text-[14px] font-semibold text-emerald-400">
                {call.callStatus} · {call.callDuration}
              </p>
              {call.caption ? (
                <p
                  style={{ fontSize: scaledPx(14) }}
                  className="mt-4 max-w-[380px] rounded-2xl bg-white/10 px-4 py-2.5 text-[14px] italic text-white/90"
                >
                  &ldquo;{call.caption}&rdquo;
                </p>
              ) : null}
            </div>
          )}

          <div className="flex items-center justify-center gap-5 pb-2">
            <span className="flex h-12 w-12 items-center justify-center rounded-full bg-white/15">
              {call.micMuted ? (
                <MicOff className="h-5 w-5" />
              ) : (
                <Mic className="h-5 w-5" />
              )}
            </span>
            <span className="flex h-12 w-12 items-center justify-center rounded-full bg-white/15">
              <Video className="h-5 w-5" />
            </span>
            <span className="flex h-12 w-12 items-center justify-center rounded-full bg-white/15">
              <Volume2 className="h-5 w-5" />
            </span>
            <span className="flex h-12 w-12 items-center justify-center rounded-full bg-rose-600 text-white shadow-lg">
              <PhoneOff className="h-5 w-5" />
            </span>
          </div>
        </div>

        <ClassicSlideWatermark
          watermarkText={rawWatermark}
          slideNumber={slideNumber}
          hideWatermark={docJson?.showWatermark === false}
        />
      </div>
    );
  };

  const root =
    normMode === "lockscreen"
      ? renderLockscreen()
      : normMode === "call"
        ? renderCall()
        : renderNarration();

  return (
    <ScaledSlideWrapper
      logicalWidth={dims.logicalWidth}
      logicalHeight={dims.logicalHeight}
      scale={scale}
    >
      {root}
    </ScaledSlideWrapper>
  );
};
