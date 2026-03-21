"use client";

import React from "react";
import {
  Archive,
  AtSign,
  Bookmark,
  Camera,
  ChevronLeft,
  ChevronRight,
  ChevronUp,
  Ellipsis,
  Eye,
  Heart,
  Link2,
  Mail,
  MapPin,
  MessageCircle,
  MoreHorizontal,
  Music,
  Paperclip,
  Phone,
  Pin,
  Play,
  Plus,
  Reply,
  Search,
  Send,
  Settings,
  Share2,
  SquarePen,
  Star,
  Trash2,
  UserPlus,
  Users,
  Video,
} from "lucide-react";
import {
  getClassicCanvasDimensions,
  rewriteMediaForSameOriginCapture,
  type ClassicAspectRatio,
} from "@/lib/classic-render-engine";
import {
  defaultModeForFase6Skin,
  extractCorpoDoc,
  extractInboxDoc,
  extractLiveDoc,
  extractProfileDoc,
  extractStoryDoc,
  extractStoryNotesDoc,
  getStoryBgPreset,
  normalizeFase6Skin,
  type ClassicFase6Mode,
} from "@/lib/classic-fase6-logic";
import {
  clampClassicFontScale,
  type ClassicCastMember,
  type ClassicPanelDocJson,
} from "@/lib/classic-studio-logic";
import {
  normalizeClassicEmojiStyle,
  type ClassicEmojiStyle,
} from "@/lib/classic-emoji";
import { ClassicEmojiText } from "./ClassicEmojiText";

function scaledFontPx(basePx: number, fontScale: number): string | undefined {
  return fontScale === 1
    ? undefined
    : `${Math.round(basePx * fontScale * 100) / 100}px`;
}
import {
  ClassicSlideWatermark,
  ClassicStatusBar,
  ClassicVerifiedBadge,
} from "./classic-canvas-chrome";

export interface ClassicFase6SlideCanvasProps {
  mode: string;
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

function AvatarCircle({
  src,
  name,
  size = 40,
  ring = false,
  className = "",
}: {
  src?: string;
  name: string;
  size?: number;
  ring?: boolean;
  className?: string;
}) {
  const safeSrc = rewriteMediaForSameOriginCapture(src);
  const initial = (name || "A").trim().charAt(0).toUpperCase() || "A";

  const inner = safeSrc ? (
    <img
      src={safeSrc}
      alt={name}
      crossOrigin="anonymous"
      className="h-full w-full rounded-full object-cover"
    />
  ) : (
    <div className="flex h-full w-full items-center justify-center rounded-full bg-gradient-to-br from-slate-600 to-slate-800 font-bold text-white">
      {initial}
    </div>
  );

  if (ring) {
    return (
      <div
        className={`shrink-0 rounded-full bg-gradient-to-tr from-amber-400 via-pink-500 to-purple-600 p-[2.5px] ${className}`}
        style={{ width: size + 5, height: size + 5 }}
      >
        <div className="h-full w-full rounded-full bg-white p-[2px] dark:bg-black">
          {inner}
        </div>
      </div>
    );
  }

  return (
    <div
      className={`shrink-0 overflow-hidden rounded-full ${className}`}
      style={{
        width: size,
        height: size,
        fontSize: Math.max(12, Math.round(size * 0.4)),
      }}
    >
      {inner}
    </div>
  );
}

function ProfileCanvasBody({
  skin,
  dark,
  docJson,
  fontScale,
  emojiStyle,
}: {
  skin: string;
  dark: boolean;
  docJson: Record<string, any>;
  fontScale: number;
  emojiStyle: ClassicEmojiStyle;
}) {
  const d = extractProfileDoc(docJson);
  const bg = dark ? "bg-black text-zinc-100" : "bg-white text-zinc-900";
  const sub = dark ? "text-zinc-400" : "text-zinc-500";
  const border = dark ? "border-zinc-800" : "border-zinc-200";
  const bannerSrc = rewriteMediaForSameOriginCapture(d.bannerUrl);

  if (skin === "x_profile") {
    return (
      <div className={`flex flex-1 flex-col overflow-hidden ${bg}`}>
        {/* X Banner */}
        <div className="relative h-[132px] w-full shrink-0 bg-gradient-to-r from-sky-700 via-indigo-700 to-slate-900">
          {bannerSrc && (
            <img
              src={bannerSrc}
              alt=""
              crossOrigin="anonymous"
              className="h-full w-full object-cover"
            />
          )}
          <div className="absolute left-3.5 top-3 flex h-8 w-8 items-center justify-center rounded-full bg-black/55 text-white">
            <ChevronLeft className="h-4 w-4" />
          </div>
        </div>

        {/* Avatar + Follow row */}
        <div className="px-4 pb-3">
          <div className="flex items-end justify-between">
            <div
              className={`-mt-10 rounded-full border-4 ${dark ? "border-black" : "border-white"}`}
            >
              <AvatarCircle src={d.avatarUrl} name={d.displayName} size={76} />
            </div>
            <div className="mt-2.5 flex items-center gap-2">
              <div
                className={`flex h-8 w-8 items-center justify-center rounded-full border ${border}`}
              >
                <MoreHorizontal className="h-4 w-4" />
              </div>
              <div
                className={`rounded-full px-4 py-1.5 text-[13px] font-bold ${
                  d.isFollowing
                    ? `border ${border}`
                    : dark
                      ? "bg-white text-black"
                      : "bg-zinc-900 text-white"
                }`}
              >
                {d.isFollowing ? "Following" : "Follow"}
              </div>
            </div>
          </div>

          <div className="mt-2 flex items-center gap-1.5">
            <span className="text-[19px] font-extrabold leading-tight">
              {d.displayName}
            </span>
            <ClassicVerifiedBadge tier={d.verifiedTier} size={16} />
          </div>
          <div className={`text-[13px] ${sub}`}>{d.handle}</div>

          <p
            style={{ fontSize: scaledFontPx(13.5, fontScale) }}
            className="mt-2.5 whitespace-pre-line text-[13.5px] leading-snug"
          >
            <ClassicEmojiText text={d.bio} emojiStyle={emojiStyle} />
          </p>

          <div
            className={`mt-2.5 flex flex-wrap gap-x-3 gap-y-1 text-[12px] ${sub}`}
          >
            {d.locationText && (
              <span className="inline-flex items-center gap-1">
                <MapPin className="h-3.5 w-3.5" />
                {d.locationText}
              </span>
            )}
            {d.linkText && (
              <span className="inline-flex items-center gap-1 text-sky-500">
                <Link2 className="h-3.5 w-3.5" />
                {d.linkText}
              </span>
            )}
            {d.joinedText && <span>{d.joinedText}</span>}
          </div>

          <div className="mt-3 flex items-center gap-4 text-[13px]">
            <span>
              <strong className="font-bold">{d.followingCount}</strong>{" "}
              <span className={sub}>Following</span>
            </span>
            <span>
              <strong className="font-bold">{d.followersCount}</strong>{" "}
              <span className={sub}>Followers</span>
            </span>
          </div>
        </div>

        {/* Tabs */}
        <div
          className={`grid grid-cols-4 border-b text-center text-[12.5px] font-semibold ${border}`}
        >
          <div className="border-b-2 border-sky-500 py-2.5">Posts</div>
          <div className={`py-2.5 ${sub}`}>Replies</div>
          <div className={`py-2.5 ${sub}`}>Media</div>
          <div className={`py-2.5 ${sub}`}>Likes</div>
        </div>

        {/* Pinned Post Preview */}
        <div className={`flex-1 px-4 py-3`}>
          <div
            className={`mb-1.5 flex items-center gap-1.5 text-[11.5px] font-semibold ${sub}`}
          >
            <Pin className="h-3 w-3" />
            <span>Pinned</span>
          </div>
          <div className="flex gap-2.5">
            <AvatarCircle src={d.avatarUrl} name={d.displayName} size={38} />
            <div className="min-w-0 flex-1">
              <div className="flex items-center gap-1 text-[13px]">
                <span className="font-bold truncate">{d.displayName}</span>
                <ClassicVerifiedBadge tier={d.verifiedTier} size={13} />
                <span className={`truncate ${sub}`}>{d.handle} · 2h</span>
              </div>
              <p
                style={{ fontSize: scaledFontPx(13.5, fontScale) }}
                className="mt-1 whitespace-pre-line text-[13.5px] leading-snug"
              >
                <ClassicEmojiText text={d.pinnedText || d.bio} emojiStyle={emojiStyle} />
              </p>
              <div
                className={`mt-2.5 flex items-center justify-between pr-6 text-[11.5px] ${sub}`}
              >
                <span className="inline-flex items-center gap-1">
                  <MessageCircle className="h-3.5 w-3.5" /> 42
                </span>
                <span className="inline-flex items-center gap-1">
                  <Share2 className="h-3.5 w-3.5" /> 128
                </span>
                <span className="inline-flex items-center gap-1">
                  <Heart className="h-3.5 w-3.5" /> 1.9K
                </span>
                <span className="inline-flex items-center gap-1">
                  <Bookmark className="h-3.5 w-3.5" />
                </span>
              </div>
            </div>
          </div>
        </div>
      </div>
    );
  }

  if (skin === "tiktok_profile") {
    return (
      <div className={`flex flex-1 flex-col overflow-hidden ${bg}`}>
        <div className="flex items-center justify-between px-4 py-2.5">
          <UserPlus className="h-5 w-5" />
          <div className="flex items-center gap-1 text-[15px] font-bold">
            <span>{d.displayName}</span>
            <ClassicVerifiedBadge tier={d.verifiedTier} size={14} />
          </div>
          <MoreHorizontal className="h-5 w-5" />
        </div>

        <div className="flex flex-col items-center px-5 pt-2">
          <AvatarCircle src={d.avatarUrl} name={d.displayName} size={82} />
          <div className="mt-2 text-[14px] font-semibold">{d.handle}</div>

          <div className="mt-3.5 grid w-full max-w-[320px] grid-cols-3 text-center">
            <div>
              <div className="text-[16px] font-extrabold">
                {d.followingCount}
              </div>
              <div className={`text-[11.5px] ${sub}`}>Following</div>
            </div>
            <div>
              <div className="text-[16px] font-extrabold">
                {d.followersCount}
              </div>
              <div className={`text-[11.5px] ${sub}`}>Followers</div>
            </div>
            <div>
              <div className="text-[16px] font-extrabold">
                {d.postsOrLikesCount}
              </div>
              <div className={`text-[11.5px] ${sub}`}>Likes</div>
            </div>
          </div>

          <div className="mt-3 flex items-center gap-2">
            <div className="rounded-md bg-[#FE2C55] px-8 py-2 text-[13px] font-semibold text-white">
              {d.isFollowing ? "Following" : "Follow"}
            </div>
            <div
              className={`rounded-md border px-4 py-2 text-[13px] font-semibold ${border}`}
            >
              Message
            </div>
          </div>

          <p
            style={{ fontSize: scaledFontPx(12.5, fontScale) }}
            className="mt-3 whitespace-pre-line text-center text-[12.5px] leading-snug"
          >
            <ClassicEmojiText text={d.bio} emojiStyle={emojiStyle} />
          </p>
        </div>

        <div
          className={`mt-4 grid grid-cols-3 gap-0.5 border-t pt-0.5 ${border} flex-1 overflow-hidden`}
        >
          {(d.gridPhotos.length > 0
            ? d.gridPhotos
            : [
                { id: "1", url: "", caption: "Part 1", viewsText: "14.2K" },
                { id: "2", url: "", caption: "Part 2", viewsText: "9.8K" },
                { id: "3", url: "", caption: "Part 3", viewsText: "21.5K" },
              ]
          )
            .slice(0, 6)
            .map((item, idx) => {
              const img = rewriteMediaForSameOriginCapture(item.url);
              return (
                <div
                  key={item.id || idx}
                  className="relative aspect-[3/4] overflow-hidden bg-gradient-to-br from-zinc-700 to-zinc-900"
                >
                  {img ? (
                    <img
                      src={img}
                      alt=""
                      crossOrigin="anonymous"
                      className="h-full w-full object-cover"
                    />
                  ) : (
                    <div className="flex h-full w-full items-center justify-center p-2 text-center text-[11px] font-medium text-white/80">
                      {item.caption || `Video ${idx + 1}`}
                    </div>
                  )}
                  {item.isPinned && (
                    <span className="absolute left-1.5 top-1.5 rounded bg-[#FE2C55] px-1.5 py-0.5 text-[9.5px] font-bold text-white">
                      Pinned
                    </span>
                  )}
                  <div className="absolute bottom-1.5 left-1.5 flex items-center gap-1 text-[11px] font-semibold text-white drop-shadow">
                    <Play className="h-3 w-3 fill-white" />
                    <span>{item.viewsText || "12K"}</span>
                  </div>
                </div>
              );
            })}
        </div>
      </div>
    );
  }

  // Default: ig_profile
  return (
    <div className={`flex flex-1 flex-col overflow-hidden ${bg}`}>
      <div className="flex items-center justify-between px-4 py-2.5">
        <div className="flex items-center gap-1 text-[16px] font-bold">
          <span>{d.handle.replace(/^@/, "")}</span>
          <ClassicVerifiedBadge tier={d.verifiedTier} size={14} />
        </div>
        <div className="flex items-center gap-3.5">
          <Plus className="h-5 w-5" />
          <MoreHorizontal className="h-5 w-5" />
        </div>
      </div>

      <div className="px-4">
        <div className="flex items-center gap-5">
          <AvatarCircle src={d.avatarUrl} name={d.displayName} size={74} ring />
          <div className="grid flex-1 grid-cols-3 text-center">
            <div>
              <div className="text-[15.5px] font-bold">
                {d.postsOrLikesCount || "48"}
              </div>
              <div className="text-[11.5px]">posts</div>
            </div>
            <div>
              <div className="text-[15.5px] font-bold">{d.followersCount}</div>
              <div className="text-[11.5px]">followers</div>
            </div>
            <div>
              <div className="text-[15.5px] font-bold">{d.followingCount}</div>
              <div className="text-[11.5px]">following</div>
            </div>
          </div>
        </div>

        <div className="mt-2.5 text-[13px] font-semibold">{d.displayName}</div>
        <p
          style={{ fontSize: scaledFontPx(12.5, fontScale) }}
          className="mt-0.5 whitespace-pre-line text-[12.5px] leading-snug"
        >
          <ClassicEmojiText text={d.bio} emojiStyle={emojiStyle} />
        </p>
        {d.linkText && (
          <div className="mt-1 flex items-center gap-1 text-[12px] font-medium text-sky-500">
            <Link2 className="h-3 w-3" />
            <span>{d.linkText}</span>
          </div>
        )}

        <div className="mt-3 grid grid-cols-2 gap-2">
          <div
            className={`rounded-lg py-1.5 text-center text-[12.5px] font-semibold ${
              d.isFollowing
                ? dark
                  ? "bg-zinc-800 text-white"
                  : "bg-zinc-100 text-zinc-900"
                : "bg-[#0095F6] text-white"
            }`}
          >
            {d.isFollowing ? "Following" : "Follow"}
          </div>
          <div
            className={`rounded-lg py-1.5 text-center text-[12.5px] font-semibold ${
              dark ? "bg-zinc-800 text-white" : "bg-zinc-100 text-zinc-900"
            }`}
          >
            Message
          </div>
        </div>

        {/* Highlights strip */}
        {d.highlights.length > 0 && (
          <div className="mt-3.5 flex items-center gap-3.5 overflow-hidden">
            {d.highlights.slice(0, 4).map((hl) => {
              const hlSrc = rewriteMediaForSameOriginCapture(hl.coverUrl);
              return (
                <div
                  key={hl.id}
                  className="flex w-14 shrink-0 flex-col items-center gap-1"
                >
                  <div
                    className={`flex h-14 w-14 items-center justify-center rounded-full border p-0.5 ${border}`}
                  >
                    <div className="h-full w-full overflow-hidden rounded-full bg-gradient-to-br from-slate-300 to-slate-500 dark:from-zinc-700 dark:to-zinc-900">
                      {hlSrc && (
                        <img
                          src={hlSrc}
                          alt=""
                          crossOrigin="anonymous"
                          className="h-full w-full object-cover"
                        />
                      )}
                    </div>
                  </div>
                  <span className="max-w-full truncate text-[10.5px]">
                    {hl.title}
                  </span>
                </div>
              );
            })}
          </div>
        )}
      </div>

      {/* IG 3-Column Photo Grid */}
      <div
        className={`mt-3 grid flex-1 grid-cols-3 gap-0.5 border-t pt-0.5 ${border} overflow-hidden`}
      >
        {(d.gridPhotos.length > 0
          ? d.gridPhotos
          : [
              { id: "1", url: "", caption: "Foto 1" },
              { id: "2", url: "", caption: "Foto 2" },
              { id: "3", url: "", caption: "Foto 3" },
            ]
        )
          .slice(0, 6)
          .map((item, idx) => {
            const img = rewriteMediaForSameOriginCapture(item.url);
            return (
              <div
                key={item.id || idx}
                className="aspect-square overflow-hidden bg-gradient-to-br from-indigo-900/40 via-slate-700 to-zinc-800"
              >
                {img ? (
                  <img
                    src={img}
                    alt=""
                    crossOrigin="anonymous"
                    className="h-full w-full object-cover"
                  />
                ) : (
                  <div className="flex h-full w-full items-center justify-center p-2 text-center text-[11px] font-medium text-white/80">
                    {item.caption || `Post ${idx + 1}`}
                  </div>
                )}
              </div>
            );
          })}
      </div>
    </div>
  );
}

function StoryCanvasBody({
  skin,
  docJson,
  fontScale,
  emojiStyle,
}: {
  skin: string;
  docJson: Record<string, any>;
  fontScale: number;
  emojiStyle: ClassicEmojiStyle;
}) {
  const d = extractStoryDoc(docJson);
  const mainImg = rewriteMediaForSameOriginCapture(d.mediaUrl);
  const frontImg = rewriteMediaForSameOriginCapture(d.frontCameraUrl);
  const preset = getStoryBgPreset(d.bgPreset);

  if (skin === "wa_status") {
    return (
      <div
        style={{ background: mainImg ? "#0B141A" : preset.gradient }}
        className="relative flex flex-1 flex-col justify-between overflow-hidden text-white"
      >
        {mainImg ? (
          <>
            <img
              src={mainImg}
              alt=""
              crossOrigin="anonymous"
              className="absolute inset-0 h-full w-full object-cover"
            />
            <div className="absolute inset-0 bg-gradient-to-b from-black/60 via-transparent to-black/75" />
          </>
        ) : null}

        {/* Top WhatsApp Status progress bars + header */}
        <div className="relative z-10 px-3.5 pt-2.5">
          <div className="flex gap-1.5">
            <div className="h-[3px] flex-1 rounded-full bg-white" />
            <div className="h-[3px] flex-1 rounded-full bg-white/35" />
          </div>

          <div className="mt-3 flex items-center justify-between gap-2">
            <div className="flex min-w-0 items-center gap-2.5">
              <ChevronLeft className="h-5 w-5 shrink-0 text-white/90" />
              <div className="shrink-0 rounded-full border-2 border-white/85 p-[1px]">
                <AvatarCircle src={d.avatarUrl} name={d.displayName} size={34} />
              </div>
              <div className="min-w-0">
                <div className="truncate text-[14px] font-semibold leading-tight text-white">
                  {d.displayName}
                </div>
                <div className="truncate text-[11.5px] text-white/80">
                  {d.timeText || d.timeAgo || "Hari ini, 23:12"}
                </div>
              </div>
            </div>
            <MoreHorizontal className="h-5 w-5 shrink-0 text-white/90" />
          </div>
        </div>

        {/* Center Status Content */}
        {mainImg ? (
          <div className="relative z-10 mt-auto px-5 pb-3 text-center">
            {d.caption ? (
              <div
                style={{ fontSize: scaledFontPx(15.5, fontScale) }}
                className="inline-block max-w-[92%] whitespace-pre-line rounded-xl bg-black/50 px-4 py-2 text-[15.5px] font-medium leading-snug text-white backdrop-blur-sm"
              >
                <ClassicEmojiText text={d.caption} emojiStyle={emojiStyle} />
              </div>
            ) : null}
          </div>
        ) : (
          <div className="relative z-10 flex flex-1 items-center justify-center px-8 text-center">
            <p
              style={{
                fontSize: scaledFontPx(25, fontScale),
                lineHeight: scaledFontPx(34, fontScale),
              }}
              className="whitespace-pre-line text-[25px] font-semibold leading-[34px] tracking-tight text-white drop-shadow-[0_1px_2px_rgba(0,0,0,0.28)]"
            >
              <ClassicEmojiText
                text={d.caption || "Status WhatsApp"}
                emojiStyle={emojiStyle}
              />
            </p>
          </div>
        )}

        {/* Bottom WhatsApp Reply Bar */}
        <div className="relative z-10 flex flex-col items-center gap-1.5 px-4 pb-4 pt-2">
          <ChevronUp className="h-4 w-4 text-white/85" />
          <div className="rounded-full bg-black/35 px-5 py-1.5 text-[12.5px] font-semibold text-white/95 backdrop-blur-sm">
            Balas
          </div>
        </div>
      </div>
    );
  }

  if (skin === "bereal_dual") {
    return (
      <div className="flex flex-1 flex-col bg-black px-3 pb-3 pt-1 text-white">
        <div className="mb-2 flex items-center justify-between px-1">
          <div className="w-6" />
          <div className="text-center">
            <div className="text-[18px] font-black tracking-tight">BeReal.</div>
            <div className="text-[11px] font-medium text-zinc-400">
              {d.displayName} · {d.timeAgo} late
            </div>
          </div>
          <MoreHorizontal className="h-5 w-5 text-zinc-300" />
        </div>

        <div className="relative flex-1 overflow-hidden rounded-2xl bg-gradient-to-br from-slate-800 via-zinc-900 to-black">
          {mainImg ? (
            <img
              src={mainImg}
              alt=""
              crossOrigin="anonymous"
              className="h-full w-full object-cover"
            />
          ) : (
            <div className="flex h-full w-full flex-col items-center justify-center gap-2 text-zinc-400">
              <Camera className="h-10 w-10 opacity-50" />
              <span className="text-xs">Kamera Belakang BeReal</span>
            </div>
          )}

          {/* Front Dual PiP */}
          <div className="absolute left-3.5 top-3.5 h-[132px] w-[100px] overflow-hidden rounded-xl border-2 border-black bg-zinc-800 shadow-xl ring-1 ring-white/25">
            {frontImg ? (
              <img
                src={frontImg}
                alt=""
                crossOrigin="anonymous"
                className="h-full w-full object-cover"
              />
            ) : (
              <div className="flex h-full w-full flex-col items-center justify-center text-zinc-400">
                <Camera className="h-5 w-5 opacity-60" />
                <span className="mt-1 text-[10px]">Selfie PiP</span>
              </div>
            )}
          </div>

          {d.locationTag && (
            <div className="absolute bottom-3 left-3 rounded-full bg-black/65 px-2.5 py-1 text-[11px] font-medium text-white backdrop-blur-sm">
              {d.locationTag}
            </div>
          )}
        </div>

        {d.caption && (
          <div
            style={{ fontSize: scaledFontPx(13.5, fontScale) }}
            className="mt-2.5 px-1 text-center text-[13.5px] font-medium text-zinc-100"
          >
            <ClassicEmojiText text={d.caption} emojiStyle={emojiStyle} />
          </div>
        )}
      </div>
    );
  }

  if (skin === "story_views") {
    return (
      <div className="flex flex-1 flex-col bg-zinc-950 text-white">
        {/* Mini story preview strip */}
        <div className="flex items-center justify-center gap-3 border-b border-zinc-800 bg-black py-4">
          <div className="h-24 w-14 overflow-hidden rounded-lg border-2 border-white bg-gradient-to-br from-indigo-700 to-purple-800">
            {mainImg && (
              <img
                src={mainImg}
                alt=""
                crossOrigin="anonymous"
                className="h-full w-full object-cover"
              />
            )}
          </div>
          <div className="max-w-[260px]">
            <div className="text-[12px] font-semibold text-zinc-400">
              Story Aktif · {d.timeAgo}
            </div>
            <div className="mt-1 line-clamp-2 text-[13px] font-medium text-zinc-100">
              {d.caption}
            </div>
          </div>
        </div>

        {/* Viewer Sheet Header */}
        <div className="flex items-center justify-between border-b border-zinc-800 px-4 py-3">
          <div className="flex items-center gap-2 text-[15px] font-bold">
            <Eye className="h-4 w-4 text-zinc-300" />
            <span>{d.viewCount}</span>
          </div>
          <div className="text-[12px] font-medium text-zinc-400">
            Penonton Story
          </div>
        </div>

        {/* Viewer Rows */}
        <div className="flex-1 divide-y divide-zinc-900 overflow-hidden px-4 py-2">
          {(d.viewers.length > 0
            ? d.viewers
            : [
                {
                  id: "1",
                  name: "Sena Kirana",
                  handle: "@senakirana",
                  avatarUrl: "",
                  likedStory: true,
                },
              ]
          ).map((v) => (
            <div key={v.id} className="flex items-center gap-3 py-2.5">
              <AvatarCircle
                src={v.avatarUrl}
                name={v.name}
                size={42}
                ring={Boolean(v.likedStory)}
              />
              <div className="min-w-0 flex-1">
                <div className="flex items-center gap-1.5 text-[13.5px] font-semibold">
                  <span className="truncate">{v.name}</span>
                  {v.likedStory && (
                    <Heart className="h-3.5 w-3.5 fill-rose-500 text-rose-500" />
                  )}
                </div>
                <div className="truncate text-[12px] text-zinc-400">
                  {v.handle}
                </div>
                {v.repliedText && (
                  <div className="mt-0.5 truncate text-[12px] text-sky-400">
                    Membalas: &ldquo;{v.repliedText}&rdquo;
                  </div>
                )}
              </div>
              <Send className="h-4 w-4 text-zinc-500" />
            </div>
          ))}
        </div>
      </div>
    );
  }

  // Default: ig_story
  return (
    <div
      style={{ background: mainImg ? "#09090B" : preset.gradient }}
      className="relative flex flex-1 flex-col justify-between overflow-hidden text-white"
    >
      {mainImg && (
        <img
          src={mainImg}
          alt=""
          crossOrigin="anonymous"
          className="absolute inset-0 h-full w-full object-cover"
        />
      )}
      <div className="absolute inset-0 bg-gradient-to-b from-black/50 via-transparent to-black/75" />

      {/* Top progress + header */}
      <div className="relative z-10 px-3.5 pt-2.5">
        <div className="flex gap-1">
          <div className="h-[2.5px] flex-1 rounded-full bg-white" />
          <div className="h-[2.5px] flex-1 rounded-full bg-white/35" />
          <div className="h-[2.5px] flex-1 rounded-full bg-white/35" />
        </div>

        <div className="mt-2.5 flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <AvatarCircle src={d.avatarUrl} name={d.displayName} size={34} />
            <div>
              <div className="flex items-center gap-1.5 text-[13px] font-bold">
                <span>{d.displayName}</span>
                <span className="font-normal text-white/75">{d.timeAgo}</span>
              </div>
              {d.musicTitle && (
                <div className="flex items-center gap-1 text-[11px] text-white/90">
                  <Music className="h-3 w-3" />
                  <span className="truncate font-medium">
                    {d.musicTitle} · {d.musicArtist}
                  </span>
                </div>
              )}
            </div>
          </div>

          <div className="flex items-center gap-2">
            {d.closeFriends && (
              <span className="rounded-md bg-emerald-500 px-2 py-0.5 text-[10.5px] font-bold text-white">
                Close Friends
              </span>
            )}
            <MoreHorizontal className="h-5 w-5" />
          </div>
        </div>
      </div>

      {/* Center overlay caption / sticker */}
      <div className="relative z-10 flex flex-1 flex-col items-center justify-center px-6 text-center">
        {d.stickerText && (
          <div
            style={{ fontSize: scaledFontPx(13, fontScale) }}
            className="mb-3 rounded-xl bg-white px-4 py-2 text-[13px] font-bold text-black shadow-lg"
          >
            <ClassicEmojiText text={d.stickerText} emojiStyle={emojiStyle} />
          </div>
        )}
        {d.caption && (
          <div
            style={{ fontSize: scaledFontPx(16, fontScale) }}
            className="rounded-xl bg-black/55 px-4 py-2.5 text-[16px] font-medium leading-snug text-white backdrop-blur-sm"
          >
            <ClassicEmojiText text={d.caption} emojiStyle={emojiStyle} />
          </div>
        )}
        {d.locationTag && (
          <div className="mt-3 inline-flex items-center gap-1 rounded-md bg-white/90 px-2.5 py-1 text-[11.5px] font-bold text-zinc-900">
            <MapPin className="h-3 w-3 text-rose-500" />
            <span>{d.locationTag}</span>
          </div>
        )}
      </div>

      {/* Bottom reply bar */}
      <div className="relative z-10 flex items-center gap-3 px-3.5 pb-4">
        <div className="flex-1 rounded-full border border-white/60 px-4 py-2.5 text-[13px] text-white/85">
          Send message...
        </div>
        <Heart className="h-6 w-6" />
        <Send className="h-6 w-6" />
      </div>
    </div>
  );
}

function StoryNotesCanvasBody({
  skin,
  dark,
  docJson,
  fontScale,
  emojiStyle,
}: {
  skin: string;
  dark: boolean;
  docJson: Record<string, any>;
  fontScale: number;
  emojiStyle: ClassicEmojiStyle;
}) {
  const d = extractStoryNotesDoc(docJson);
  const bg = dark ? "bg-black text-white" : "bg-white text-zinc-900";
  const bubbleBg = dark
    ? "bg-zinc-800 text-zinc-100"
    : "bg-white text-zinc-900 shadow-md border border-zinc-200";
  const sub = dark ? "text-zinc-400" : "text-zinc-500";

  return (
    <div className={`relative flex flex-1 flex-col overflow-hidden ${bg}`}>
      <div className="flex items-center justify-between px-4 py-3">
        <div className="flex items-center gap-2 text-[17px] font-bold">
          <ChevronLeft className="h-5 w-5" />
          <span>{d.headerHandle}</span>
        </div>
        <SquarePen className="h-5 w-5" />
      </div>

      {/* Notes Horizontal Bubble Row */}
      <div className="px-4 pb-3 pt-2">
        <div className="flex items-end gap-4 overflow-hidden">
          {d.notes.slice(0, 4).map((n) => (
            <div
              key={n.id}
              className="relative flex w-[108px] shrink-0 flex-col items-center pt-10"
            >
              <div
                style={{ fontSize: scaledFontPx(11, fontScale) }}
                className={`absolute top-0 z-10 max-w-[114px] rounded-2xl px-3 py-1.5 text-center text-[11px] font-medium leading-tight ${bubbleBg}`}
              >
                <div className="line-clamp-2">
                  <ClassicEmojiText text={n.note} emojiStyle={emojiStyle} />
                </div>
                {n.musicTitle && (
                  <div className="mt-0.5 flex items-center justify-center gap-1 truncate text-[9.5px] font-semibold text-emerald-500">
                    <Music className="h-2.5 w-2.5 shrink-0" />
                    <span className="truncate">{n.musicTitle}</span>
                  </div>
                )}
              </div>
              <AvatarCircle src={n.avatarUrl} name={n.name} size={62} />
              <span
                className={`mt-1.5 max-w-full truncate text-[11.5px] ${sub}`}
              >
                {n.isMe ? "Your note" : n.name}
              </span>
            </div>
          ))}
        </div>
      </div>

      {skin === "ig_note_reply" ? (
        <div className="relative flex flex-1 flex-col justify-end bg-black/50 p-4">
          <div
            className={`rounded-2xl p-4 shadow-2xl ${dark ? "bg-zinc-900 text-white" : "bg-white text-zinc-900"}`}
          >
            <div className="flex items-center gap-3">
              <AvatarCircle
                src={d.targetAvatarUrl}
                name={d.targetName}
                size={44}
              />
              <div>
                <div className="text-[14px] font-bold">{d.targetName}</div>
                <div className={`text-[12px] ${sub}`}>
                  Shared a note · {d.replyTime}
                </div>
              </div>
            </div>
            <div
              style={{ fontSize: scaledFontPx(14, fontScale) }}
              className={`mt-3 rounded-xl px-3.5 py-2.5 text-[14px] font-medium ${dark ? "bg-zinc-800" : "bg-zinc-100"}`}
            >
              &ldquo;<ClassicEmojiText text={d.targetNote} emojiStyle={emojiStyle} />&rdquo;
            </div>
            <div
              style={{ fontSize: scaledFontPx(13.5, fontScale) }}
              className="mt-4 flex items-center gap-2 rounded-full border border-zinc-300/60 px-4 py-2.5 text-[13.5px]"
            >
              <span className="flex-1 font-medium">
                <ClassicEmojiText text={d.replyText} emojiStyle={emojiStyle} />
              </span>
              <span className="text-[12.5px] font-bold text-[#0095F6]">
                Send
              </span>
            </div>
          </div>
        </div>
      ) : (
        <div
          className={`flex-1 space-y-3 border-t px-4 py-4 ${dark ? "border-zinc-800" : "border-zinc-100"}`}
        >
          <div className="text-[13px] font-bold">Messages</div>
          {d.notes
            .filter((n) => !n.isMe)
            .slice(0, 3)
            .map((n) => (
              <div key={n.id} className="flex items-center gap-3">
                <AvatarCircle src={n.avatarUrl} name={n.name} size={46} />
                <div className="min-w-0 flex-1">
                  <div className="text-[13.5px] font-semibold">{n.name}</div>
                  <div className={`truncate text-[12px] ${sub}`}>
                    Aktif baru saja · {n.note}
                  </div>
                </div>
                <Camera className={`h-5 w-5 ${sub}`} />
              </div>
            ))}
        </div>
      )}
    </div>
  );
}

function LiveCanvasBody({
  skin,
  docJson,
  fontScale,
  emojiStyle,
}: {
  skin: string;
  docJson: Record<string, any>;
  fontScale: number;
  emojiStyle: ClassicEmojiStyle;
}) {
  const d = extractLiveDoc(docJson);
  const mainImg = rewriteMediaForSameOriginCapture(d.mainMediaUrl);
  const coHostImg = rewriteMediaForSameOriginCapture(d.coHostMediaUrl);
  const hasCoHost = Boolean(d.coHostName.trim());

  return (
    <div className="relative flex flex-1 flex-col justify-between overflow-hidden bg-zinc-950 text-white">
      {/* Main or Split Co-Host Video Frame */}
      {hasCoHost ? (
        <div className="absolute inset-0 grid grid-rows-2 gap-0.5 bg-black">
          <div className="relative overflow-hidden bg-gradient-to-br from-slate-800 to-zinc-900">
            {mainImg && (
              <img
                src={mainImg}
                alt=""
                crossOrigin="anonymous"
                className="h-full w-full object-cover"
              />
            )}
            <span className="absolute bottom-2 left-2 rounded bg-black/60 px-2 py-0.5 text-[11px] font-semibold">
              Host · {d.hostName}
            </span>
          </div>
          <div className="relative overflow-hidden bg-gradient-to-br from-indigo-900 to-zinc-900">
            {coHostImg && (
              <img
                src={coHostImg}
                alt=""
                crossOrigin="anonymous"
                className="h-full w-full object-cover"
              />
            )}
            <span className="absolute bottom-2 left-2 rounded bg-black/60 px-2 py-0.5 text-[11px] font-semibold">
              Co-Host · {d.coHostName}
            </span>
          </div>
        </div>
      ) : (
        <div className="absolute inset-0 bg-gradient-to-b from-slate-800 via-zinc-900 to-black">
          {mainImg && (
            <img
              src={mainImg}
              alt=""
              crossOrigin="anonymous"
              className="h-full w-full object-cover"
            />
          )}
        </div>
      )}
      <div className="absolute inset-0 bg-gradient-to-b from-black/55 via-transparent to-black/80" />

      {/* Top Live Bar */}
      <div className="relative z-10 flex items-center justify-between px-3.5 pt-3">
        <div className="flex items-center gap-2 rounded-full bg-black/55 py-1 pl-1 pr-3 backdrop-blur-sm">
          <AvatarCircle src={d.hostAvatarUrl} name={d.hostName} size={32} />
          <div>
            <div className="text-[12px] font-bold leading-none">
              {d.hostName}
            </div>
            <div className="mt-0.5 text-[10px] text-zinc-300">
              {d.likeCount} likes
            </div>
          </div>
          <span className="ml-1 rounded-full bg-[#FE2C55] px-2.5 py-0.5 text-[10.5px] font-bold">
            Follow
          </span>
        </div>

        <div className="flex items-center gap-1.5">
          <span
            className={`rounded-md px-2 py-0.5 text-[10.5px] font-extrabold tracking-wide ${
              skin === "ig_live"
                ? "bg-gradient-to-r from-fuchsia-600 to-rose-500"
                : "bg-[#FE2C55]"
            }`}
          >
            LIVE
          </span>
          <span className="inline-flex items-center gap-1 rounded-md bg-black/55 px-2 py-0.5 text-[11px] font-bold">
            <Eye className="h-3.5 w-3.5" />
            {d.viewerCount}
          </span>
        </div>
      </div>

      {/* Bottom Live Comments + Title */}
      <div className="relative z-10 px-3.5 pb-4">
        {d.titleText && (
          <div className="mb-2 inline-block rounded-lg bg-black/60 px-2.5 py-1 text-[11.5px] font-semibold text-amber-300">
            {d.titleText}
          </div>
        )}
        {d.pinnedComment && (
          <div className="mb-2 flex items-center gap-1.5 rounded-lg bg-white/15 px-2.5 py-1.5 text-[11.5px] backdrop-blur-sm">
            <Pin className="h-3 w-3 shrink-0 text-sky-300" />
            <span className="truncate">{d.pinnedComment}</span>
          </div>
        )}

        <div className="space-y-1.5">
          {d.liveComments.slice(-6).map((c) => (
            <div
              key={c.id}
              style={{ fontSize: scaledFontPx(12, fontScale) }}
              className="max-w-[84%] rounded-xl bg-black/45 px-2.5 py-1 text-[12px] leading-snug backdrop-blur-[2px]"
            >
              <span className="mr-1.5 font-bold text-sky-300">{c.author}</span>
              <span className="text-white/95">
                <ClassicEmojiText text={c.text} emojiStyle={emojiStyle} />
              </span>
            </div>
          ))}
        </div>

        <div className="mt-3 flex items-center gap-2.5">
          <div className="flex-1 rounded-full bg-black/55 px-4 py-2 text-[12.5px] text-white/75">
            Tambahkan komentar...
          </div>
          <div className="flex h-9 w-9 items-center justify-center rounded-full bg-rose-500/90">
            <Heart className="h-4 w-4 fill-white text-white" />
          </div>
          <div className="flex h-9 w-9 items-center justify-center rounded-full bg-black/55">
            <Share2 className="h-4 w-4 text-white" />
          </div>
        </div>
      </div>
    </div>
  );
}

function InboxCanvasBody({
  skin,
  dark,
  docJson,
  fontScale,
  emojiStyle,
}: {
  skin: string;
  dark: boolean;
  docJson: Record<string, any>;
  fontScale: number;
  emojiStyle: ClassicEmojiStyle;
}) {
  const d = extractInboxDoc(docJson);
  const bg = dark ? "bg-black text-white" : "bg-white text-zinc-900";
  const sub = dark ? "text-zinc-400" : "text-zinc-500";
  const border = dark ? "border-zinc-800" : "border-zinc-100";

  if (skin === "x_dm_inbox") {
    const xSub = dark ? "text-[#71767B]" : "text-[#536471]";
    const xBorder = dark ? "border-[#2F3336]" : "border-[#EFF3F4]";
    const xSearchBg = dark
      ? "bg-[#202327] text-[#71767B]"
      : "bg-[#EFF3F4] text-[#536471]";
    return (
      <div className={`relative flex flex-1 flex-col overflow-hidden ${bg}`}>
        <div className="flex items-center justify-between px-4 py-3">
          <div className="flex items-center gap-3">
            <AvatarCircle name={d.ownerHandle} size={30} />
            <span className="text-[18px] font-extrabold tracking-tight">
              Messages
            </span>
          </div>
          <Settings className="h-5 w-5 opacity-85" />
        </div>

        <div className="px-4 pb-3">
          <div
            className={`flex items-center justify-center gap-2 rounded-full px-3.5 py-2 text-[13px] ${xSearchBg}`}
          >
            <Search className="h-4 w-4" />
            <span>{d.searchQuery || "Search Direct Messages"}</span>
          </div>
        </div>

        <div className={`flex-1 divide-y ${xBorder} overflow-hidden`}>
          {d.inboxRows.map((row) => {
            const cleanHandle = row.handle
              ? row.handle.startsWith("@")
                ? row.handle
                : `@${row.handle}`
              : `@${row.name.toLowerCase().replace(/[^a-z0-9_]+/g, "") || "user"}`;
            return (
              <div
                key={row.id}
                className={`flex items-start gap-3 px-4 py-3 ${
                  row.unreadCount > 0
                    ? dark
                      ? "bg-white/[0.03]"
                      : "bg-[#F7F9F9]"
                    : ""
                }`}
              >
                <AvatarCircle src={row.avatarUrl} name={row.name} size={44} />
                <div className="min-w-0 flex-1">
                  <div className="flex items-center justify-between gap-2">
                    <div className="flex min-w-0 items-center gap-1 text-[13.5px]">
                      <span className="truncate font-bold">{row.name}</span>
                      {row.verified ? (
                        <ClassicVerifiedBadge tier="blue" size={13} />
                      ) : null}
                      <span className={`truncate text-[12.5px] ${xSub}`}>
                        {cleanHandle}
                      </span>
                    </div>
                    <span className={`shrink-0 text-[12px] ${xSub}`}>
                      · {row.timeText}
                    </span>
                  </div>
                  <p
                    style={{ fontSize: scaledFontPx(13, fontScale) }}
                    className={`mt-0.5 line-clamp-2 text-[13px] leading-snug ${
                      row.unreadCount > 0
                        ? dark
                          ? "font-medium text-white"
                          : "font-medium text-[#0F1419]"
                        : xSub
                    }`}
                  >
                    <ClassicEmojiText text={row.preview} emojiStyle={emojiStyle} />
                  </p>
                </div>
                {row.unreadCount > 0 ? (
                  <span className="mt-2 h-2.5 w-2.5 shrink-0 rounded-full bg-[#1D9BF0]" />
                ) : null}
              </div>
            );
          })}
        </div>

        <div className="absolute bottom-4 right-4 flex h-12 w-12 items-center justify-center rounded-full bg-[#1D9BF0] text-white shadow-lg">
          <Mail className="h-5 w-5" />
        </div>
      </div>
    );
  }

  if (skin === "ig_inbox") {
    return (
      <div className={`flex flex-1 flex-col overflow-hidden ${bg}`}>
        <div className="flex items-center justify-between px-4 py-3">
          <div className="flex items-center gap-2 text-[17px] font-bold">
            <ChevronLeft className="h-5 w-5" />
            <span>{d.ownerHandle}</span>
          </div>
          <div className="flex items-center gap-3">
            <Video className="h-5 w-5" />
            <SquarePen className="h-5 w-5" />
          </div>
        </div>

        <div className="px-4 pb-3">
          <div
            className={`flex items-center gap-2 rounded-xl px-3 py-2 text-[13px] ${dark ? "bg-zinc-900 text-zinc-400" : "bg-zinc-100 text-zinc-500"}`}
          >
            <Search className="h-4 w-4" />
            <span>{d.searchQuery || "Cari pesan atau username"}</span>
          </div>
        </div>

        <div className="flex items-center justify-between px-4 pb-2 text-[13px] font-bold">
          <span>Messages</span>
          <span className="text-[#0095F6]">
            Requests ({d.unreadTotal || "1"})
          </span>
        </div>

        <div className="flex-1 divide-y divide-transparent overflow-hidden px-4 py-1">
          {d.inboxRows.map((row) => (
            <div key={row.id} className="flex items-center gap-3 py-2.5">
              <AvatarCircle
                src={row.avatarUrl}
                name={row.name}
                size={50}
                ring={row.unreadCount > 0}
              />
              <div className="min-w-0 flex-1">
                <div
                  style={{ fontSize: scaledFontPx(13.5, fontScale) }}
                  className={`truncate text-[13.5px] ${row.unreadCount > 0 ? "font-bold" : "font-medium"}`}
                >
                  {row.name}
                </div>
                <div
                  style={{ fontSize: scaledFontPx(12.5, fontScale) }}
                  className={`truncate text-[12.5px] ${row.unreadCount > 0 ? (dark ? "text-white font-semibold" : "text-zinc-900 font-semibold") : sub}`}
                >
                  <ClassicEmojiText text={row.preview} emojiStyle={emojiStyle} /> ·{" "}
                  {row.timeText}
                </div>
              </div>
              {row.unreadCount > 0 && (
                <span className="h-2.5 w-2.5 rounded-full bg-[#0095F6]" />
              )}
              <Camera className={`h-5 w-5 ${sub}`} />
            </div>
          ))}
        </div>
      </div>
    );
  }

  // Default: imessage_inbox
  return (
    <div className={`flex flex-1 flex-col overflow-hidden ${bg}`}>
      <div className="flex items-center justify-between px-4 pt-3">
        <span className="rounded-full bg-zinc-500/15 px-3 py-1 text-[13px] font-medium text-[#007AFF]">
          Edit
        </span>
        <span className="text-[17px] font-bold">Messages</span>
        <SquarePen className="h-5 w-5 text-[#007AFF]" />
      </div>

      <div className="px-4 py-2.5">
        <div
          className={`flex items-center gap-2 rounded-xl px-3 py-1.5 text-[13px] ${dark ? "bg-zinc-900 text-zinc-400" : "bg-zinc-100 text-zinc-500"}`}
        >
          <Search className="h-4 w-4" />
          <span>{d.searchQuery || "Search"}</span>
        </div>
      </div>

      <div className={`flex-1 divide-y ${border} overflow-hidden`}>
        {d.inboxRows.map((row) => (
          <div key={row.id} className="flex items-center gap-2.5 px-3 py-2.5">
            <div className="flex w-3 justify-center">
              {row.unreadCount > 0 && (
                <span className="h-2.5 w-2.5 rounded-full bg-[#007AFF]" />
              )}
            </div>
            <AvatarCircle src={row.avatarUrl} name={row.name} size={46} />
            <div className="min-w-0 flex-1">
              <div className="flex items-center justify-between gap-2">
                <span className="truncate text-[14.5px] font-bold">
                  {row.name}
                </span>
                <span
                  className={`flex shrink-0 items-center gap-0.5 text-[12px] ${sub}`}
                >
                  {row.timeText}
                  <ChevronRight className="h-3.5 w-3.5" />
                </span>
              </div>
              <p
                style={{ fontSize: scaledFontPx(12.5, fontScale) }}
                className={`line-clamp-2 text-[12.5px] leading-snug ${sub}`}
              >
                <ClassicEmojiText text={row.preview} emojiStyle={emojiStyle} />
              </p>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

function CorpoCanvasBody({
  skin,
  dark,
  docJson,
  fontScale,
  emojiStyle,
}: {
  skin: string;
  dark: boolean;
  docJson: Record<string, any>;
  fontScale: number;
  emojiStyle: ClassicEmojiStyle;
}) {
  const d = extractCorpoDoc(docJson);
  const bg = dark ? "bg-zinc-950 text-zinc-100" : "bg-white text-zinc-900";
  const sub = dark ? "text-zinc-400" : "text-zinc-500";
  const border = dark ? "border-zinc-800" : "border-zinc-200";

  if (skin === "teams_work_chat") {
    return (
      <div className={`flex flex-1 flex-col overflow-hidden ${bg}`}>
        <div className="flex items-center justify-between bg-[#464EB8] px-4 py-3 text-white">
          <div className="flex items-center gap-2.5">
            <Users className="h-5 w-5" />
            <div>
              <div className="text-[14px] font-bold leading-none">
                {d.channelTitle}
              </div>
              <div className="mt-0.5 text-[11px] text-white/80">
                {d.teamName}
              </div>
            </div>
          </div>
          <MoreHorizontal className="h-5 w-5" />
        </div>

        <div
          className={`flex border-b px-4 text-[12.5px] font-semibold ${border}`}
        >
          <div className="border-b-2 border-[#464EB8] py-2 pr-4 text-[#5B62D6]">
            Posts
          </div>
          <div className={`py-2 px-3 ${sub}`}>Files</div>
        </div>

        <div className="flex-1 space-y-3 overflow-hidden p-4">
          {d.emails.map((msg) => (
            <div
              key={msg.id}
              className={`rounded-xl border p-3.5 ${border} ${dark ? "bg-zinc-900" : "bg-slate-50"}`}
            >
              <div className="flex items-center gap-2.5">
                <AvatarCircle name={msg.senderName} size={32} />
                <div className="min-w-0 flex-1">
                  <div className="flex items-center justify-between text-[12.5px]">
                    <span className="font-bold">{msg.senderName}</span>
                    <span className={sub}>{msg.timeText}</span>
                  </div>
                  <div className={`text-[11px] ${sub}`}>{msg.senderEmail}</div>
                </div>
              </div>
              <p
                style={{ fontSize: scaledFontPx(13, fontScale) }}
                className="mt-2 whitespace-pre-line text-[13px] leading-relaxed"
              >
                <ClassicEmojiText text={msg.body} emojiStyle={emojiStyle} />
              </p>
              {msg.attachmentName && (
                <div
                  className={`mt-2 inline-flex items-center gap-1.5 rounded-lg border px-2.5 py-1 text-[11.5px] font-medium ${border}`}
                >
                  <Paperclip className="h-3.5 w-3.5 text-[#5B62D6]" />
                  <span>{msg.attachmentName}</span>
                </div>
              )}
            </div>
          ))}
        </div>
      </div>
    );
  }

  // Default: gmail_thread
  return (
    <div className={`flex flex-1 flex-col overflow-hidden ${bg}`}>
      <div
        className={`flex items-center justify-between border-b px-4 py-2.5 ${border}`}
      >
        <ChevronLeft className="h-5 w-5" />
        <div className={`flex items-center gap-4 ${sub}`}>
          <Archive className="h-4 w-4" />
          <Trash2 className="h-4 w-4" />
          <Mail className="h-4 w-4" />
          <Ellipsis className="h-4 w-4" />
        </div>
      </div>

      <div className="px-4 pt-3.5 pb-2">
        <div className="flex items-start justify-between gap-2">
          <h3
            style={{ fontSize: scaledFontPx(17, fontScale) }}
            className="text-[17px] font-bold leading-snug"
          >
            {d.subject}
          </h3>
          <Star className={`mt-1 h-4 w-4 shrink-0 ${sub}`} />
        </div>
        {d.labelTag && (
          <span
            className={`mt-1.5 inline-block rounded px-2 py-0.5 text-[10.5px] font-semibold ${dark ? "bg-zinc-800 text-zinc-300" : "bg-zinc-100 text-zinc-700"}`}
          >
            {d.labelTag}
          </span>
        )}
      </div>

      <div className={`flex-1 divide-y ${border} overflow-hidden px-4`}>
        {d.emails.map((em) => (
          <div key={em.id} className="py-3">
            <div className="flex items-start gap-2.5">
              <AvatarCircle name={em.senderName} size={36} />
              <div className="min-w-0 flex-1">
                <div className="flex items-center justify-between gap-2">
                  <span className="truncate text-[13.5px] font-bold">
                    {em.senderName}
                  </span>
                  <span className={`shrink-0 text-[11px] ${sub}`}>
                    {em.timeText}
                  </span>
                </div>
                <div className={`truncate text-[11.5px] ${sub}`}>
                  {em.recipientLine} · {em.senderEmail}
                </div>
              </div>
            </div>
            <p
              style={{ fontSize: scaledFontPx(13, fontScale) }}
              className="mt-2.5 whitespace-pre-line text-[13px] leading-relaxed"
            >
              <ClassicEmojiText text={em.body} emojiStyle={emojiStyle} />
            </p>
            {em.attachmentName && (
              <div
                className={`mt-2 inline-flex items-center gap-1.5 rounded-lg border px-2.5 py-1 text-[11.5px] font-medium ${border}`}
              >
                <Paperclip className="h-3.5 w-3.5 text-rose-500" />
                <span>{em.attachmentName}</span>
              </div>
            )}
          </div>
        ))}
      </div>

      <div className={`flex items-center gap-2 border-t px-4 py-3 ${border}`}>
        <div
          className={`flex flex-1 items-center justify-center gap-1.5 rounded-full border py-1.5 text-[12px] font-semibold ${border}`}
        >
          <Reply className="h-3.5 w-3.5" />
          Balas
        </div>
        <div
          className={`flex flex-1 items-center justify-center gap-1.5 rounded-full border py-1.5 text-[12px] font-semibold ${border}`}
        >
          <Share2 className="h-3.5 w-3.5" />
          Teruskan
        </div>
      </div>
    </div>
  );
}

export const ClassicFase6SlideCanvas: React.FC<
  ClassicFase6SlideCanvasProps
> = ({
  mode,
  skin,
  theme = "light",
  aspectRatio,
  watermarkText,
  slideNumber,
  docJson,
  defaultEmojiStyle,
  canvasRef,
  scale = 1,
}) => {
  const inferredMode = (defaultModeForFase6Skin(skin) ||
    mode ||
    "profile") as ClassicFase6Mode;
  const safeSkin = normalizeFase6Skin(skin, inferredMode);
  const dark =
    theme === "dark" ||
    safeSkin === "tiktok_live" ||
    safeSkin === "ig_live" ||
    safeSkin === "bereal_dual" ||
    safeSkin === "story_views" ||
    safeSkin === "wa_status" ||
    safeSkin === "ig_story";
  const ratio: ClassicAspectRatio =
    aspectRatio ||
    (inferredMode === "story" || inferredMode === "live" ? "9:16" : "4:5");
  const dims = getClassicCanvasDimensions(ratio);
  const showStatusBar = docJson?.showStatusBar !== false;
  const fontScale = clampClassicFontScale(docJson?.fontScale);
  const emojiStyle = normalizeClassicEmojiStyle(
    docJson?.emojiStyle ?? defaultEmojiStyle,
  );
  // Disclaimer fiksi Altverse wajib selalu tampil pada setiap slide Fase 6.

  return (
    <div
      style={{
        width: dims.logicalWidth * scale,
        height: dims.logicalHeight * scale,
      }}
      className="relative shrink-0 overflow-hidden"
    >
      <div
        ref={canvasRef}
        style={{
          width: dims.logicalWidth,
          height: dims.logicalHeight,
          transform: `scale(${scale})`,
          transformOrigin: "top left",
          fontFamily: "Inter, ui-sans-serif, system-ui, sans-serif",
        }}
        className={`relative flex flex-col overflow-hidden ${dark ? "bg-black text-white" : "bg-white text-zinc-900"}`}
      >
        {showStatusBar && (
          <ClassicStatusBar
            statusBar={{
              time: docJson?.statusBar?.time || "21:15",
              battery: docJson?.statusBar?.battery ?? 84,
              network: (docJson?.statusBar?.network as any) || "5G",
            }}
            className={
              dark ? "bg-black/80 text-white" : "bg-white/95 text-zinc-900"
            }
          />
        )}

        {inferredMode === "profile" && (
          <ProfileCanvasBody
            skin={safeSkin}
            dark={dark}
            docJson={docJson || {}}
            fontScale={fontScale}
            emojiStyle={emojiStyle}
          />
        )}
        {inferredMode === "story" && (
          <StoryCanvasBody
            skin={safeSkin}
            docJson={docJson || {}}
            fontScale={fontScale}
            emojiStyle={emojiStyle}
          />
        )}
        {inferredMode === "story_notes" && (
          <StoryNotesCanvasBody
            skin={safeSkin}
            dark={dark}
            docJson={docJson || {}}
            fontScale={fontScale}
            emojiStyle={emojiStyle}
          />
        )}
        {inferredMode === "live" && (
          <LiveCanvasBody
            skin={safeSkin}
            docJson={docJson || {}}
            fontScale={fontScale}
            emojiStyle={emojiStyle}
          />
        )}
        {inferredMode === "inbox" && (
          <InboxCanvasBody
            skin={safeSkin}
            dark={dark}
            docJson={docJson || {}}
            fontScale={fontScale}
            emojiStyle={emojiStyle}
          />
        )}
        {inferredMode === "corpo" && (
          <CorpoCanvasBody
            skin={safeSkin}
            dark={dark}
            docJson={docJson || {}}
            fontScale={fontScale}
            emojiStyle={emojiStyle}
          />
        )}

        <ClassicSlideWatermark
          watermarkText={docJson?.watermarkText || watermarkText}
          slideNumber={slideNumber}
          hideWatermark={docJson?.showWatermark === false}
          className={
            dark ? "bg-black/75 text-zinc-400" : "bg-zinc-50/90 text-zinc-500"
          }
        />
      </div>
    </div>
  );
};
