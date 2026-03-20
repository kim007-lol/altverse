"use client";

import React, { useLayoutEffect, useRef } from "react";
import { classicChatFitScale } from "@/lib/classic-chat-fit";
import { safeCssUrl } from "@/lib/api-client";
import {
  CheckCheck,
  ChevronLeft,
  ChevronRight,
  Lock,
  Phone,
  Play,
  Video,
} from "lucide-react";
import {
  CLASSIC_CHAT_PALETTES,
  CLASSIC_FONT_FAMILY,
  CLASSIC_SAFE_INSET,
  getClassicCanvasDimensions,
  rewriteMediaForSameOriginCapture,
  type ClassicAspectRatio,
} from "@/lib/classic-render-engine";
import {
  clampClassicFontScale,
  computeGroupedBubbleShapes,
  classicGroupMemberCount,
  resolvePanelParticipant,
  STATUS_BAR_PRESETS,
  type ClassicCastMember,
  type ClassicChatMessage,
  type ClassicPanelDocJson,
} from "@/lib/classic-studio-logic";
import {
  ClassicAvatar,
  ClassicSlideWatermark,
  ClassicStatusBar,
  ClassicVerifiedBadge,
  ScaledSlideWrapper,
} from "./classic-canvas-chrome";
import {
  getReadableTextOnHex,
  sanitizeHexColor,
} from "@/lib/classic-autosplit";
import { getStoryBgPreset } from "@/lib/classic-fase6-logic";
import {
  normalizeClassicEmojiStyle,
  type ClassicEmojiStyle,
} from "@/lib/classic-emoji";
import { ClassicEmojiText } from "./ClassicEmojiText";

export interface ClassicChatSlideCanvasProps {
  skin: string;
  theme?: "light" | "dark";
  aspectRatio?: ClassicAspectRatio;
  watermarkText?: string;
  slideNumber?: number;
  cast: ClassicCastMember[];
  docJson: ClassicPanelDocJson;
  defaultWaWallpaperUrl?: string;
  defaultEmojiStyle?: ClassicEmojiStyle;
  canvasRef?: React.Ref<HTMLDivElement>;
  scale?: number;
  onMessageSelect?: (index: number) => void;
  onContentFit?: (scale: number) => void;
}

function BubbleTailSvg({
  color,
  isMe,
  skin,
}: {
  color: string;
  isMe: boolean;
  skin: string;
}) {
  if (
    skin === "ig_dm" ||
    skin === "messenger" ||
    skin === "bumble_chat" ||
    skin === "x_dm"
  ) {
    return null;
  }
  return (
    <svg
      width="12"
      height="16"
      viewBox="0 0 12 16"
      fill="none"
      aria-hidden="true"
      className={`pointer-events-none absolute bottom-0 ${
        isMe ? "-right-[6px]" : "-left-[6px] -scale-x-100"
      }`}
    >
      <path d="M0 0 C0 8 3 13 12 15.5 C5.5 15.5 1.5 12.5 0 10 Z" fill={color} />
    </svg>
  );
}

export const ClassicChatSlideCanvas: React.FC<ClassicChatSlideCanvasProps> = ({
  skin,
  theme = "light",
  aspectRatio = "4:5",
  watermarkText,
  slideNumber,
  cast,
  docJson,
  defaultWaWallpaperUrl,
  defaultEmojiStyle,
  canvasRef,
  scale = 1,
  onMessageSelect,
  onContentFit,
}) => {
  const messageAreaRef = useRef<HTMLDivElement>(null);
  const messageContentRef = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const area = messageAreaRef.current;
    const content = messageContentRef.current;
    if (!area || !content) return;
    const fit = () => {
      const scale = classicChatFitScale(area.clientHeight - 8, content.scrollHeight);
      content.style.transform = `scale(${scale})`;
      onContentFit?.(scale);
    };
    fit();
    const observer = new ResizeObserver(fit);
    observer.observe(area);
    observer.observe(content);
    return () => observer.disconnect();
  }, [docJson, aspectRatio, onContentFit]);
  const dims = getClassicCanvasDimensions(aspectRatio);
  const dark = theme === "dark";
  const paletteKey = skin in CLASSIC_CHAT_PALETTES ? skin : "imessage_glass";
  const palette = CLASSIC_CHAT_PALETTES[paletteKey][dark ? "dark" : "light"];
  const isGlass = paletteKey === "imessage_glass";
  const isWhatsApp = paletteKey === "whatsapp";
  const isLine = paletteKey === "line";
  const isTelegram = paletteKey === "telegram";
  const isMessenger = paletteKey === "messenger";
  const isIg = paletteKey === "ig_dm";
  const isDiscord = paletteKey === "discord";
  const isKakao = paletteKey === "kakao";
  const isBumble = paletteKey === "bumble_chat";
  const isXDm = paletteKey === "x_dm";
  const supportsStoryReply =
    isWhatsApp || isIg || isGlass || paletteKey === "imessage";
  const emojiStyle = normalizeClassicEmojiStyle(
    docJson.emojiStyle ?? defaultEmojiStyle,
  );
  const isSmsMode =
    (isGlass || paletteKey === "imessage") && docJson.messageArea === "sms";

  const statusBar = docJson.statusBar ?? STATUS_BAR_PRESETS.malam_2115;
  const overrides = docJson.participantNameOverrides;
  const primary = resolvePanelParticipant(cast, docJson.contactId, overrides);
  const headerName = docJson.isGroup
    ? (docJson.groupName || "Grup Chat").trim()
    : primary.display_name;

  const messages: ClassicChatMessage[] = Array.isArray(docJson.messages)
    ? docJson.messages
    : [];
  const shapes = computeGroupedBubbleShapes(messages);
  const rawWatermark = String(docJson.watermarkText ?? watermarkText ?? "");
  const headerStyle =
    docJson.headerStyle === "classic" || docJson.headerStyle === "glass"
      ? docJson.headerStyle
      : isGlass
        ? "glass"
        : "classic";
  const useGlassHeader = headerStyle === "glass";
  const wallpaperPreset =
    docJson.wallpaperPreset ??
    (docJson.wallpaperUrl
      ? "custom"
      : isWhatsApp
        ? "default_wa"
        : undefined);
  const customMeHex = sanitizeHexColor(docJson.meBubbleColor);
  const customMeFg = customMeHex ? getReadableTextOnHex(customMeHex) : null;

  const fontScale = clampClassicFontScale(docJson.fontScale);
  const scaledPx = (basePx: number): string | undefined =>
    fontScale === 1 ? undefined : `${Math.round(basePx * fontScale * 100) / 100}px`;

  const resolveWallpaperStyle = (): React.CSSProperties => {
    const customWp = docJson.wallpaperUrl
      ? rewriteMediaForSameOriginCapture(String(docJson.wallpaperUrl))
      : "";
    if (wallpaperPreset === "custom" && customWp) {
      return {
        backgroundImage: safeCssUrl(customWp),
        backgroundSize: "cover",
        backgroundPosition: "center",
      };
    }
    if (wallpaperPreset === "default_wa") {
      const inheritedWa =
        isWhatsApp && !customWp && defaultWaWallpaperUrl
          ? rewriteMediaForSameOriginCapture(defaultWaWallpaperUrl)
          : "";
      if (inheritedWa) {
        return {
          backgroundImage: safeCssUrl(inheritedWa),
          backgroundSize: "cover",
          backgroundPosition: "center",
        };
      }
      return {
        backgroundColor: dark ? "#0B141A" : "#EFEAE2",
        backgroundImage: dark
          ? "radial-gradient(rgba(255,255,255,0.045) 1px, transparent 1px)"
          : "radial-gradient(rgba(17,27,33,0.065) 1px, transparent 1px)",
        backgroundSize: "18px 18px",
      };
    }
    if (wallpaperPreset === "solid") {
      return {
        backgroundColor: dark ? "#0F172A" : "#FFFFFF",
        backgroundImage: "none",
      };
    }
    if (wallpaperPreset === "gradient") {
      return {
        backgroundColor: dark ? "#0F172A" : "#F8FAFC",
        backgroundImage: dark
          ? "linear-gradient(160deg, #0F172A 0%, #1E293B 55%, #172554 100%)"
          : "linear-gradient(160deg, #F8FAFC 0%, #EFF6FF 55%, #FDF2F8 100%)",
      };
    }
    if (wallpaperPreset === "sunset") {
      return {
        backgroundColor: dark ? "#24131D" : "#FFF7ED",
        backgroundImage: dark
          ? "linear-gradient(160deg, #1F1221 0%, #3A1C32 52%, #431D1E 100%)"
          : "linear-gradient(160deg, #FFF7ED 0%, #FFEDD5 48%, #FCE7F3 100%)",
      };
    }
    if (isGlass || paletteKey === "imessage") {
      return {
        backgroundImage: dark
          ? "linear-gradient(180deg, rgba(255,255,255,0.03) 0%, rgba(15,23,42,0.18) 100%)"
          : "linear-gradient(180deg, #F8FAFC 0%, #EFF3F8 100%)",
      };
    }
    if (customWp) {
      return {
        backgroundImage: safeCssUrl(customWp),
        backgroundSize: "cover",
        backgroundPosition: "center",
      };
    }
    return {};
  };

  const composerAccent = customMeHex
    ? customMeHex
    : isSmsMode
      ? "#34C759"
      : isWhatsApp
        ? "#00A884"
        : isLine
          ? "#06C755"
          : isIg
            ? "#7C3AED"
            : isBumble
              ? "#FFC629"
              : isXDm
                ? "#1D9BF0"
                : "#007AFF";

  const rootNode = (
    <div
      ref={canvasRef}
      style={{
        width: `${dims.logicalWidth}px`,
        height: `${dims.logicalHeight}px`,
        fontFamily: CLASSIC_FONT_FAMILY,
        backgroundColor: palette.bg,
        color: palette.otherText,
        ...resolveWallpaperStyle(),
      }}
      className="relative flex flex-col justify-between overflow-hidden select-none"
    >
      {/* Top Status Bar + App Header */}
      <div style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 10px` }}>
        <ClassicStatusBar statusBar={statusBar} className="mb-3" />

        {/* Skin Header Bar */}
        {isGlass || paletteKey === "imessage" ? (
          <div
            style={{
              backgroundColor: useGlassHeader
                ? dark
                  ? "rgba(28,28,30,0.78)"
                  : "rgba(248,250,252,0.88)"
                : palette.headerBg,
              borderColor: dark
                ? "rgba(255,255,255,0.1)"
                : "rgba(15,23,42,0.07)",
            }}
            className={`flex items-center justify-between border px-3.5 py-2.5 ${
              useGlassHeader
                ? "rounded-[24px] shadow-sm backdrop-blur-md"
                : "rounded-2xl"
            }`}
          >
            <div className="flex items-center gap-1 text-[#007AFF]">
              <ChevronLeft className="h-5 w-5" />
              <span className="rounded-full bg-[#007AFF] px-1.5 py-0.5 text-[10px] font-bold text-white">
                12
              </span>
            </div>
            <div className="flex flex-col items-center">
              <ClassicAvatar participant={primary} size={34} />
              <div className="mt-1 flex items-center gap-0.5">
                <span className="text-[14px] font-semibold leading-[17px]">
                  {headerName}
                </span>
                <ChevronRight className="h-3.5 w-3.5 opacity-55" />
              </div>
              {isSmsMode ? (
                <span className="text-[10px] font-medium text-emerald-600 dark:text-emerald-400">
                  Text Message · SMS
                </span>
              ) : null}
            </div>
            <Video className="h-5 w-5 text-[#007AFF]" />
          </div>
        ) : useGlassHeader && (isWhatsApp || isIg) ? (
          <div className="flex items-center justify-between gap-2">
            <div
              style={{
                backgroundColor: dark
                  ? "rgba(32,44,51,0.82)"
                  : "rgba(255,255,255,0.88)",
                borderColor: dark
                  ? "rgba(255,255,255,0.12)"
                  : "rgba(15,23,42,0.08)",
              }}
              className="flex items-center gap-2 rounded-full border px-3 py-1.5 shadow-sm backdrop-blur-md"
            >
              <ChevronLeft className="h-4.5 w-4.5 opacity-80" />
              <ClassicAvatar participant={primary} size={30} />
              <div className="min-w-0 pr-1">
                <p className="max-w-[175px] truncate text-[14px] font-semibold leading-[17px]">
                  {headerName}
                </p>
                <p
                  style={{ color: palette.subText }}
                  className="text-[10.5px] leading-[13px]"
                >
                  {docJson.isGroup
                    ? `${classicGroupMemberCount(docJson)} anggota`
                    : "online"}
                </p>
              </div>
            </div>
            <div
              style={{
                backgroundColor: dark
                  ? "rgba(32,44,51,0.82)"
                  : "rgba(255,255,255,0.88)",
                borderColor: dark
                  ? "rgba(255,255,255,0.12)"
                  : "rgba(15,23,42,0.08)",
              }}
              className="flex items-center gap-3 rounded-full border px-3.5 py-2 shadow-sm backdrop-blur-md opacity-90"
            >
              <Video className="h-4 w-4" />
              <Phone className="h-3.5 w-3.5" />
            </div>
          </div>
        ) : (
          <div
            style={{
              backgroundColor: palette.headerBg,
              color:
                isLine || isTelegram
                  ? "#FFFFFF"
                  : isBumble && !dark
                    ? "#1A1A1A"
                    : palette.otherText,
            }}
            className={`flex items-center justify-between rounded-2xl px-3.5 py-2.5 shadow-sm ${
              isXDm
                ? dark
                  ? "border border-[#2F3336]"
                  : "border border-[#EFF3F4]"
                : ""
            }`}
          >
            <div className="flex items-center gap-2.5">
              <ChevronLeft className="h-5 w-5 opacity-80" />
              <ClassicAvatar participant={primary} size={36} />
              <div>
                <p className="flex items-center gap-1 text-[16px] font-semibold leading-[20px]">
                  <span>
                    {isDiscord
                      ? `#${(docJson.groupName || "general-chat").replace(/^#/, "")}`
                      : headerName}
                  </span>
                  {isXDm ? (
                    <ClassicVerifiedBadge tier={primary.verified_tier} size={14} />
                  ) : null}
                </p>
                <p
                  style={{
                    color:
                      isLine || isTelegram
                        ? "rgba(255,255,255,0.8)"
                        : isBumble && !dark
                          ? "rgba(26,26,26,0.72)"
                          : palette.subText,
                  }}
                  className="text-[12px] leading-[15px]"
                >
                  {isDiscord
                    ? `${classicGroupMemberCount(docJson)} anggota`
                    : docJson.isGroup
                      ? `${classicGroupMemberCount(docJson)} anggota`
                      : isBumble
                        ? "Matched · Bumble"
                        : isXDm
                          ? `@${primary.handle || primary.char_key}`
                          : isTelegram
                            ? "last seen just now"
                            : "online"}
                </p>
              </div>
            </div>
            <div className="flex items-center gap-3 opacity-85">
              <Video className="h-4.5 w-4.5" />
              <Phone className="h-4 w-4" />
            </div>
          </div>
        )}
      </div>

      {/* Chat Messages Area */}
      <div
        ref={messageAreaRef}
        data-classic-chat-area="true"
        style={{ padding: `4px ${CLASSIC_SAFE_INSET}px` }}
        className="min-h-0 flex-1 overflow-hidden"
      >
        <div ref={messageContentRef} data-classic-chat-content="true" className="flow-root space-y-1.5" style={{ transformOrigin: "top center" }}>
        {isWhatsApp && messages.length > 0 ? (
          <div className="mb-2 flex justify-center">
            <span className="inline-flex items-center gap-1 rounded-lg bg-black/10 px-2.5 py-1 text-[10.5px] opacity-75">
              <Lock className="h-3 w-3" /> Pesan terenkripsi end-to-end
            </span>
          </div>
        ) : null}

        {messages.map((msg, idx) => {
          const shape = shapes[idx];
          if (msg.kind === "separator") {
            return (
              <div
                key={msg.id || idx}
                role={onMessageSelect ? "button" : undefined}
                tabIndex={onMessageSelect ? 0 : undefined}
                aria-label={
                  onMessageSelect ? "Edit pesan " + (idx + 1) : undefined
                }
                onClick={() => onMessageSelect?.(idx)}
                onKeyDown={(e) => {
                  if (onMessageSelect && (e.key === "Enter" || e.key === " ")) {
                    e.preventDefault();
                    onMessageSelect(idx);
                  }
                }}
                className="my-2 flex justify-center"
              >
                <span
                  style={{
                    backgroundColor: dark
                      ? "rgba(255,255,255,0.12)"
                      : "rgba(15,23,42,0.08)",
                    color: palette.subText,
                  }}
                  className="rounded-full px-3 py-1 text-[11px] font-semibold"
                >
                  <ClassicEmojiText text={msg.text} emojiStyle={emojiStyle} />
                </span>
              </div>
            );
          }

          if (msg.kind === "call_pill") {
            return (
              <div key={msg.id || idx} className="my-2 flex justify-center">
                <span
                  style={{
                    backgroundColor: palette.headerBg,
                    color: palette.otherText,
                  }}
                  className="inline-flex items-center gap-1.5 rounded-full border border-current/10 px-3 py-1.5 text-[11.5px] font-medium"
                >
                  <Phone className="h-3.5 w-3.5 text-emerald-500" />
                  {msg.text}
                </span>
              </div>
            );
          }

          const senderChar = resolvePanelParticipant(
            cast,
            msg.senderId || msg.sender || docJson.contactId,
            overrides,
          );
          let bubbleBg = msg.isMe
            ? customMeHex
              ? customMeHex
              : isSmsMode
                ? "#34C759"
                : palette.meBubble
            : palette.otherBubble;
          let bubbleFg = msg.isMe
            ? customMeFg ?? palette.meText
            : palette.otherText;
          if (msg.bubbleColor === "blue") {
            bubbleBg = "#007AFF";
            bubbleFg = "#FFFFFF";
          } else if (msg.bubbleColor === "green") {
            bubbleBg = "#34C759";
            bubbleFg = "#FFFFFF";
          } else if (msg.bubbleColor === "gray") {
            bubbleBg = dark ? "#262629" : "#E9E9EB";
            bubbleFg = dark ? "#F8FAFC" : "#111827";
          }

          const topLeft = !msg.isMe && !shape.isFirstInBurst ? 6 : 18;
          const bottomLeft = !msg.isMe && !shape.isLastInBurst ? 6 : 18;
          const topRight = msg.isMe && !shape.isFirstInBurst ? 6 : 18;
          const bottomRight = msg.isMe && !shape.isLastInBurst ? 6 : 18;

          const safePhotos = Array.isArray(msg.photos)
            ? msg.photos
                .map((u) => rewriteMediaForSameOriginCapture(u))
                .filter(Boolean)
                .slice(0, 6)
            : [];

          return (
            <div
              key={msg.id || idx}
              role={onMessageSelect ? "button" : undefined}
              tabIndex={onMessageSelect ? 0 : undefined}
              aria-label={
                onMessageSelect ? "Edit pesan " + (idx + 1) : undefined
              }
              onClick={() => onMessageSelect?.(idx)}
              onKeyDown={(e) => {
                if (onMessageSelect && (e.key === "Enter" || e.key === " ")) {
                  e.preventDefault();
                  onMessageSelect(idx);
                }
              }}
              className={`flex items-end gap-2 ${
                msg.isMe ? "justify-end" : "justify-start"
              } ${msg.reaction ? "mb-3" : ""}`}
            >
              {!msg.isMe && (docJson.isGroup || isIg || isMessenger || isBumble || isXDm) ? (
                shape.isLastInBurst ? (
                  <ClassicAvatar participant={senderChar} size={26} />
                ) : (
                  <div className="w-[26px] shrink-0" />
                )
              ) : null}

              {/* LINE & KakaoTalk side Read/Time outside left of me bubble */}
              {msg.isMe && (isLine || isKakao) ? (
                <div
                  style={{
                    color: isKakao ? "#334155" : "rgba(255,255,255,0.9)",
                    fontSize: scaledPx(10),
                    lineHeight: scaledPx(12),
                  }}
                  className="mb-0.5 flex flex-col items-end text-[10px] leading-[12px]"
                >
                  {isLine && msg.status === "read" ? <span>Read</span> : null}
                  {isKakao && msg.status !== "read" ? (
                    <span className="font-bold text-[#F59E0B]">1</span>
                  ) : null}
                  <span>{msg.time || "21:15"}</span>
                </div>
              ) : null}

              <div className="relative max-w-[78%]">
                {(docJson.isGroup || isDiscord) && shape.showSenderName ? (
                  <p
                    style={{
                      color: senderChar.role_color || "#0284C7",
                      fontSize: scaledPx(11.5),
                    }}
                    className="mb-0.5 ml-1 flex items-center gap-1.5 text-[11.5px] font-semibold"
                  >
                    <span>{senderChar.display_name}</span>
                    {isDiscord && senderChar.role_tag ? (
                      <span className="rounded bg-white/15 px-1.5 py-[1px] text-[9.5px] font-bold uppercase text-white">
                        {senderChar.role_tag}
                      </span>
                    ) : null}
                  </p>
                ) : null}

                <div
                  style={{
                    backgroundColor: bubbleBg,
                    color: bubbleFg,
                    borderTopLeftRadius: `${topLeft}px`,
                    borderTopRightRadius: `${topRight}px`,
                    borderBottomLeftRadius: `${bottomLeft}px`,
                    borderBottomRightRadius: `${bottomRight}px`,
                    fontSize: scaledPx(15.5),
                    lineHeight: scaledPx(21),
                  }}
                  className="relative px-3.5 py-2 text-[15.5px] leading-[21px] shadow-[0_1px_1px_rgba(0,0,0,0.06)]"
                >
                  {shape.showTail ? (
                    <BubbleTailSvg
                      color={bubbleBg}
                      isMe={msg.isMe}
                      skin={paletteKey}
                    />
                  ) : null}

                  {msg.storyReply && supportsStoryReply ? (
                    (() => {
                      const sr = msg.storyReply;
                      const srImg = rewriteMediaForSameOriginCapture(sr.imageUrl);
                      const srPreset = getStoryBgPreset(sr.bgPreset);
                      const isWaPlatform = sr.platform === "wa_status";
                      const replyLabel = isWaPlatform
                        ? `Status · ${sr.authorName || primary.display_name}`
                        : `Membalas story ${sr.authorName || primary.display_name}`;
                      return (
                        <div className="mb-2 space-y-1">
                          <div
                            style={{ fontSize: scaledPx(10.5) }}
                            className="text-[10.5px] font-semibold opacity-80"
                          >
                            {replyLabel}
                          </div>
                          <div
                            className={`flex items-stretch gap-2 overflow-hidden rounded-xl border ${
                              isWhatsApp
                                ? "border-l-[3px] border-l-[#00A884] border-black/10 bg-black/10 p-1.5"
                                : "border-white/15 bg-black/15 p-1.5"
                            }`}
                          >
                            <div
                              style={{
                                background: srImg ? "#111827" : srPreset.gradient,
                              }}
                              className="relative flex h-[76px] w-[44px] shrink-0 items-center justify-center overflow-hidden rounded-lg border border-white/20"
                            >
                              {srImg ? (
                                <img
                                  src={srImg}
                                  alt={sr.authorName || "Story"}
                                  crossOrigin="anonymous"
                                  className="h-full w-full object-cover"
                                />
                              ) : (
                                <span className="line-clamp-3 px-1 text-center text-[8px] font-semibold leading-tight text-white">
                                  <ClassicEmojiText
                                    text={sr.caption || (isWaPlatform ? "Status" : "Story")}
                                    emojiStyle={emojiStyle}
                                  />
                                </span>
                              )}
                            </div>
                            <div className="flex min-w-0 flex-1 flex-col justify-center pr-1">
                              <p
                                style={{ fontSize: scaledPx(11.5) }}
                                className="truncate text-[11.5px] font-bold opacity-95"
                              >
                                {sr.authorName || primary.display_name}
                              </p>
                              <p
                                style={{ fontSize: scaledPx(11.5) }}
                                className="mt-0.5 line-clamp-2 text-[11.5px] leading-snug opacity-80"
                              >
                                <ClassicEmojiText
                                  text={
                                    sr.caption ||
                                    (isWaPlatform ? "Status WhatsApp" : "Instagram Story")
                                  }
                                  emojiStyle={emojiStyle}
                                />
                              </p>
                            </div>
                          </div>
                        </div>
                      );
                    })()
                  ) : null}

                  {msg.replyToText ? (
                    <div
                      style={{
                        fontSize: scaledPx(12),
                        lineHeight: scaledPx(16),
                      }}
                      className="mb-1.5 rounded-lg bg-black/10 px-2.5 py-1 text-[12px] leading-[16px]"
                    >
                      <p className="font-semibold opacity-85">
                        {msg.replyToSender || senderChar.display_name}
                      </p>
                      <p className="line-clamp-1 opacity-75">
                        <ClassicEmojiText
                          text={msg.replyToText}
                          emojiStyle={emojiStyle}
                        />
                      </p>
                    </div>
                  ) : null}

                  {safePhotos.length > 0 ? (
                    <div
                      className={`mb-1.5 grid gap-1 overflow-hidden rounded-xl ${
                        safePhotos.length === 1 ? "grid-cols-1" : "grid-cols-2"
                      }`}
                    >
                      {safePhotos.map((src, pIdx) => (
                        <img
                          key={pIdx}
                          src={src}
                          alt={`Foto ${pIdx + 1}`}
                          className="h-32 w-full object-cover"
                        />
                      ))}
                    </div>
                  ) : null}

                  {msg.kind === "typing" ? (
                    <div className="flex items-center gap-1 py-1">
                      <span className="h-2 w-2 rounded-full bg-current opacity-45" />
                      <span className="h-2 w-2 rounded-full bg-current opacity-70" />
                      <span className="h-2 w-2 rounded-full bg-current opacity-95" />
                    </div>
                  ) : msg.kind === "voice" ? (
                    <div className="flex min-w-[170px] items-center gap-2.5 py-0.5">
                      <span className="flex h-7 w-7 items-center justify-center rounded-full bg-black/15">
                        <Play className="h-3.5 w-3.5 fill-current" />
                      </span>
                      <div className="flex flex-1 items-center gap-[2px]">
                        {[6, 12, 16, 10, 18, 14, 8, 15, 11, 7, 13, 9].map(
                          (h, wIdx) => (
                            <span
                              key={wIdx}
                              style={{ height: `${h}px` }}
                              className="w-[3px] rounded-full bg-current opacity-75"
                            />
                          ),
                        )}
                      </div>
                      <span
                        style={{ fontSize: scaledPx(11.5) }}
                        className="text-[11.5px] font-medium opacity-80"
                      >
                        {msg.voiceDuration || "0:14"}
                      </span>
                    </div>
                  ) : msg.kind === "unsent" ? (
                    <p
                      style={{ fontSize: scaledPx(13.5) }}
                      className="text-[13.5px] italic opacity-75"
                    >
                      {msg.text || "Pesan telah ditarik"}
                    </p>
                  ) : (
                    <p className="whitespace-pre-wrap break-words">
                      <ClassicEmojiText
                        text={msg.text}
                        emojiStyle={emojiStyle}
                      />
                    </p>
                  )}

                  {!isLine &&
                  !isKakao &&
                  !isGlass &&
                  paletteKey !== "imessage" &&
                  msg.kind !== "typing" ? (
                    <div
                      style={{
                        fontSize: scaledPx(10.5),
                        lineHeight: scaledPx(13),
                      }}
                      className="mt-1 flex items-center justify-end gap-1 text-[10.5px] leading-[13px] opacity-70"
                    >
                      {msg.edited ? <span>diedit</span> : null}
                      <span>{msg.time || "21:15"}</span>
                      {msg.isMe && (isWhatsApp || isTelegram) ? (
                        <CheckCheck
                          className={`h-3.5 w-3.5 ${
                            msg.status === "read" && isWhatsApp
                              ? "text-[#34B7F1]"
                              : ""
                          }`}
                        />
                      ) : null}
                    </div>
                  ) : null}
                </div>

                {msg.reaction ? (
                  <span
                    style={{
                      backgroundColor: dark ? "#27272A" : "#FFFFFF",
                      color: dark ? "#FAFAFA" : "#111827",
                    }}
                    className={`absolute -bottom-2.5 ${
                      msg.isMe ? "right-2" : "left-2"
                    } rounded-full border border-black/10 px-1.5 py-0.5 text-[11px] shadow-sm`}
                  >
                    <ClassicEmojiText
                      text={msg.reaction}
                      emojiStyle={emojiStyle}
                    />
                  </span>
                ) : null}

                {msg.isMe &&
                shape.isLastInBurst &&
                (isGlass || paletteKey === "imessage") ? (
                  <p
                    style={{
                      color: palette.subText,
                      fontSize: scaledPx(10.5),
                    }}
                    className="mt-0.5 text-right text-[10.5px] font-medium"
                  >
                    {msg.status === "read"
                      ? `Dibaca ${msg.time || ""}`
                      : msg.status === "sending"
                        ? "Mengirim..."
                        : msg.status === "delivered"
                          ? "Diterima"
                          : "Terkirim"}
                  </p>
                ) : null}

                {msg.isMe && shape.isLastInBurst && isMessenger ? (
                  <div className="mt-1 flex justify-end">
                    <ClassicAvatar participant={primary} size={14} />
                  </div>
                ) : null}
              </div>
            </div>
          );
        })}
        </div>
      </div>

      {/* Bottom Realistic App Input Bar + Watermark & Safe Footer */}
      <div
        style={{ padding: `4px ${CLASSIC_SAFE_INSET}px 2px` }}
        className="mt-2"
      >
        <div
          style={{
            backgroundColor: dark
              ? "rgba(255,255,255,0.08)"
              : "rgba(255,255,255,0.9)",
            borderColor: dark ? "rgba(255,255,255,0.12)" : "rgba(15,23,42,0.1)",
            color: palette.subText,
          }}
          className="flex items-center justify-between rounded-full border px-3.5 py-2 text-[12px]"
        >
          <span>
            {isSmsMode
              ? "Text Message"
              : isWhatsApp
                ? "Ketik pesan..."
                : isBumble
                  ? "Kirim pesan di Bumble..."
                  : isXDm
                    ? "Start a new message"
                    : isDiscord
                      ? `Kirim ke #${(docJson.groupName || "general-chat").replace(/^#/, "")}`
                      : "iMessage"}
          </span>
          <span
            style={{
              backgroundColor: composerAccent,
              color: isBumble && !customMeHex ? "#1A1A1A" : "#FFFFFF",
            }}
            className="flex h-5 w-5 items-center justify-center rounded-full text-[10px] font-bold"
          >
            ↑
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
