"use client";

import React from "react";
import {
  BarChart2,
  Bookmark,
  Globe,
  Heart,
  MapPin,
  MessageCircle,
  MoreHorizontal,
  Music2,
  Play,
  Repeat2,
  Send,
  Share2,
  ThumbsUp,
} from "lucide-react";
import {
  CLASSIC_FONT_FAMILY,
  CLASSIC_SAFE_INSET,
  getClassicCanvasDimensions,
  rewriteMediaForSameOriginCapture,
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
  CLASSIC_POST_PALETTES,
  extractPostDoc,
  normalizePostSkin,
  type ClassicPostPalette,
} from "@/lib/classic-post-logic";
import {
  normalizeClassicEmojiStyle,
  type ClassicEmojiStyle,
} from "@/lib/classic-emoji";
import {
  ClassicAvatar,
  ClassicSlideWatermark,
  ClassicStatusBar,
  ClassicVerifiedBadge,
  HighlightedSocialText,
  ScaledSlideWrapper,
} from "./classic-canvas-chrome";
import { ClassicEmojiText } from "./ClassicEmojiText";

export interface ClassicPostSlideCanvasProps {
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

function PostMediaGrid({
  photos,
  borderColor,
  isInstagram = false,
  carouselIndex = 0,
}: {
  photos: string[];
  borderColor: string;
  isInstagram?: boolean;
  carouselIndex?: number;
}) {
  if (photos.length === 0) {
    if (!isInstagram) return null;
    return (
      <div
        style={{ borderColor }}
        className="relative flex h-[270px] w-full items-center justify-center rounded-xl border bg-gradient-to-br from-rose-500/15 via-fuchsia-500/10 to-indigo-500/20 text-xs font-medium opacity-75"
      >
        Media Feed Instagram (Unggah foto dari editor kanan)
      </div>
    );
  }

  if (isInstagram) {
    const activePhoto = photos[Math.min(carouselIndex, photos.length - 1)];
    return (
      <div className="relative w-full overflow-hidden rounded-lg">
        <img
          src={activePhoto}
          alt="IG Post"
          className="h-[268px] w-full object-cover"
        />
        {photos.length > 1 ? (
          <>
            <span className="absolute right-3 top-3 rounded-full bg-black/70 px-2.5 py-0.5 text-[11px] font-semibold text-white">
              {carouselIndex + 1}/{photos.length}
            </span>
            <div className="mt-2 flex items-center justify-center gap-1">
              {photos.map((_, idx) => (
                <span
                  key={idx}
                  className={`h-1.5 rounded-full transition-all ${
                    idx === carouselIndex
                      ? "w-3 bg-[#E1306C]"
                      : "w-1.5 bg-current opacity-30"
                  }`}
                />
              ))}
            </div>
          </>
        ) : null}
      </div>
    );
  }

  const gridCols = photos.length === 1 ? "grid-cols-1" : "grid-cols-2";
  return (
    <div
      style={{ borderColor }}
      className={`mt-2.5 grid ${gridCols} gap-1 overflow-hidden rounded-2xl border`}
    >
      {photos.slice(0, 4).map((src, idx) => (
        <img
          key={idx}
          src={src}
          alt={`Media ${idx + 1}`}
          className={`${
            photos.length === 1 ? "max-h-[210px]" : "h-[115px]"
          } w-full object-cover`}
        />
      ))}
    </div>
  );
}

function QuoteCard({
  palette,
  author,
  body,
  time,
  emojiStyle,
}: {
  palette: ClassicPostPalette;
  author: ClassicCastMember;
  body: string;
  time?: string;
  emojiStyle: ClassicEmojiStyle;
}) {
  return (
    <div
      style={{ borderColor: palette.border, backgroundColor: palette.cardBg }}
      className="mt-2.5 rounded-2xl border p-3"
    >
      <div className="flex items-center gap-1.5 text-[12.5px]">
        <ClassicAvatar participant={author} size={20} />
        <span className="font-bold truncate">{author.display_name}</span>
        <ClassicVerifiedBadge tier={author.verified_tier} size={13} />
        <span
          style={{ color: palette.subText }}
          className="truncate text-[11.5px]"
        >
          @{author.handle || author.char_key} · {time || "18m"}
        </span>
      </div>
      <p className="mt-1.5 whitespace-pre-line text-[13.5px] leading-[18.5px]">
        <HighlightedSocialText
          text={body}
          accentColor={palette.accent}
          emojiStyle={emojiStyle}
        />
      </p>
    </div>
  );
}

export const ClassicPostSlideCanvas: React.FC<ClassicPostSlideCanvasProps> = ({
  skin,
  theme = "light",
  aspectRatio = "4:5",
  watermarkText,
  slideNumber,
  cast,
  docJson,
  defaultEmojiStyle,
  canvasRef,
  scale = 1,
}) => {
  const skinKey = normalizePostSkin(skin);
  const dark = skinKey === "tiktok_post" ? true : theme === "dark";
  const palette = CLASSIC_POST_PALETTES[skinKey][dark ? "dark" : "light"];
  const dims = getClassicCanvasDimensions(aspectRatio);
  const statusBar = docJson.statusBar ?? STATUS_BAR_PRESETS.malam_2115;
  const overrides = docJson.participantNameOverrides;
  const post = extractPostDoc(docJson);
  const author = resolvePanelParticipant(cast, post.contactId, overrides);
  const quoteAuthor = post.quotePost
    ? resolvePanelParticipant(cast, post.quotePost.authorId, overrides)
    : null;
  const finalWatermark = String(docJson.watermarkText ?? watermarkText ?? "");
  const fontScale = clampClassicFontScale(docJson.fontScale);
  const emojiStyle = normalizeClassicEmojiStyle(
    docJson.emojiStyle ?? defaultEmojiStyle,
  );
  const scaledPx = (basePx: number): string | undefined =>
    fontScale === 1 ? undefined : `${Math.round(basePx * fontScale * 100) / 100}px`;

  const renderTikTok = () => (
    <div
      style={{
        backgroundColor: palette.bg,
        color: palette.text,
      }}
      className="relative flex flex-1 flex-col justify-between overflow-hidden rounded-2xl"
    >
      {post.photos[0] ? (
        <img
          src={post.photos[0]}
          alt="TikTok frame"
          className="absolute inset-0 h-full w-full object-cover opacity-80"
        />
      ) : (
        <div
          className="absolute inset-0"
          style={{
            background:
              "radial-gradient(circle at 30% 25%, rgba(254,44,85,0.28), transparent 55%), linear-gradient(160deg, #18181B 0%, #09090B 100%)",
          }}
        />
      )}
      <div className="relative z-10 flex items-center justify-between px-4 pt-3 text-[12px] font-semibold text-white/85">
        <span>Mengikuti</span>
        <span className="border-b-2 border-white pb-0.5 text-white">
          Untuk Anda
        </span>
        <Play className="h-4 w-4 opacity-80" />
      </div>

      {/* Center Comment / Story overlay if replies exist */}
      {post.replies.length > 0 ? (
        <div className="relative z-10 mx-4 my-auto max-w-[330px] space-y-1.5 rounded-2xl bg-black/55 p-3 backdrop-blur-md">
          {post.replies.slice(0, 3).map((rep) => {
            const repAuthor = resolvePanelParticipant(
              cast,
              rep.authorId,
              overrides,
            );
            return (
              <div key={rep.id} className="flex items-start gap-2 text-[12px]">
                <ClassicAvatar participant={repAuthor} size={22} />
                <div className="min-w-0 flex-1">
                  <span className="font-semibold text-white/90">
                    {repAuthor.display_name}
                  </span>{" "}
                  <span className="text-white/80">
                    <ClassicEmojiText text={rep.text} emojiStyle={emojiStyle} />
                  </span>
                </div>
              </div>
            );
          })}
        </div>
      ) : null}

      <div className="relative z-10 flex items-end justify-between bg-gradient-to-t from-black/90 via-black/45 to-transparent px-4 pb-4 pt-12">
        <div className="max-w-[360px] space-y-1.5 pr-4">
          <div className="flex items-center gap-1.5 text-[15px] font-bold text-white">
            <span>@{author.handle || author.display_name.toLowerCase()}</span>
            <ClassicVerifiedBadge tier={author.verified_tier} size={14} />
          </div>
          {post.text ? (
            <p
              style={{
                fontSize: scaledPx(14),
                lineHeight: scaledPx(19),
              }}
              className="whitespace-pre-line text-[14px] leading-[19px] text-white/95"
            >
              <HighlightedSocialText
                text={post.text}
                accentColor="#25F4EE"
                emojiStyle={emojiStyle}
              />
            </p>
          ) : null}
          {post.musicTitle ? (
            <div className="flex items-center gap-1.5 pt-1 text-[12px] font-medium text-white/90">
              <Music2 className="h-3.5 w-3.5 text-[#25F4EE]" />
              <span className="truncate">{post.musicTitle}</span>
            </div>
          ) : null}
        </div>

        <div className="flex flex-col items-center gap-3 text-[11px] font-semibold text-white">
          <div className="relative mb-1">
            <ClassicAvatar participant={author} size={40} />
            <span className="absolute -bottom-1.5 left-1/2 -translate-x-1/2 rounded-full bg-[#FE2C55] px-1.5 text-[10px] font-bold leading-4 text-white">
              +
            </span>
          </div>
          <div className="flex flex-col items-center">
            <Heart className="h-6 w-6 fill-[#FE2C55] text-[#FE2C55]" />
            <span>{post.metrics.likes}</span>
          </div>
          <div className="flex flex-col items-center">
            <MessageCircle className="h-6 w-6 text-white" />
            <span>{post.metrics.comments}</span>
          </div>
          <div className="flex flex-col items-center">
            <Bookmark className="h-6 w-6 text-white" />
            <span>{post.metrics.bookmarks}</span>
          </div>
          <div className="flex flex-col items-center">
            <Share2 className="h-6 w-6 text-white" />
            <span>{post.metrics.reposts}</span>
          </div>
        </div>
      </div>
    </div>
  );

  const renderInstagram = () => (
    <div className="flex flex-1 flex-col justify-start overflow-hidden pt-1">
      <div className="flex items-center justify-between py-2">
        <div className="flex items-center gap-2.5 min-w-0">
          <ClassicAvatar participant={author} size={34} ringGradient />
          <div className="min-w-0">
            <div className="flex items-center gap-1 text-[13.5px] font-bold leading-4">
              <span className="truncate">
                {author.handle || author.display_name}
              </span>
              <ClassicVerifiedBadge tier={author.verified_tier} size={13} />
            </div>
            {post.location ? (
              <p
                style={{ color: palette.subText }}
                className="flex items-center gap-0.5 truncate text-[11px]"
              >
                <MapPin className="h-2.5 w-2.5" />
                {post.location}
              </p>
            ) : null}
          </div>
        </div>
        <MoreHorizontal className="h-4 w-4 opacity-70" />
      </div>

      <PostMediaGrid
        photos={post.photos}
        borderColor={palette.border}
        isInstagram
        carouselIndex={post.carouselIndex}
      />

      <div className="mt-2.5 flex items-center justify-between">
        <div className="flex items-center gap-4">
          <Heart className="h-5 w-5 fill-[#E1306C] text-[#E1306C]" />
          <MessageCircle className="h-5 w-5" />
          <Send className="h-5 w-5" />
        </div>
        <Bookmark className="h-5 w-5" />
      </div>

      <p className="mt-1.5 text-[12.5px] font-bold">
        {post.likedByText || `Disukai oleh ${post.metrics.likes} orang`}
      </p>

      {post.text ? (
        <p className="mt-1 whitespace-pre-line text-[13.5px] leading-[18.5px]">
          <span className="mr-1.5 font-bold">
            {author.handle || author.display_name}
          </span>
          <HighlightedSocialText
            text={post.text}
            accentColor={palette.accent}
            emojiStyle={emojiStyle}
          />
        </p>
      ) : null}

      {post.replies.length > 0 ? (
        <div
          className="mt-2 space-y-1 border-t pt-1.5"
          style={{ borderColor: palette.border }}
        >
          {post.replies.slice(0, 3).map((rep) => {
            const repAuthor = resolvePanelParticipant(
              cast,
              rep.authorId,
              overrides,
            );
            return (
              <p key={rep.id} className="truncate text-[12px]">
                <span className="mr-1 font-bold">
                  {repAuthor.handle || repAuthor.display_name}
                </span>
                <HighlightedSocialText
                  text={rep.text}
                  accentColor={palette.accent}
                  emojiStyle={emojiStyle}
                />
              </p>
            );
          })}
        </div>
      ) : null}
    </div>
  );

  const renderFacebook = () => (
    <div className="flex flex-1 flex-col justify-start overflow-hidden pt-2">
      <div
        style={{ backgroundColor: palette.cardBg, borderColor: palette.border }}
        className="rounded-2xl border p-3.5 shadow-sm"
      >
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <ClassicAvatar participant={author} size={40} />
            <div>
              <div className="flex items-center gap-1 text-[14.5px] font-bold">
                <span>{author.display_name}</span>
                <ClassicVerifiedBadge tier={author.verified_tier} size={14} />
              </div>
              <div
                style={{ color: palette.subText }}
                className="flex items-center gap-1 text-[11.5px]"
              >
                <span>
                  {post.date ? `${post.time} · ${post.date}` : post.time}
                </span>
                <span>·</span>
                <Globe className="h-3 w-3" />
              </div>
            </div>
          </div>
          <MoreHorizontal className="h-4 w-4 opacity-70" />
        </div>

        {post.text ? (
          <p
            style={{
              fontSize: scaledPx(15),
              lineHeight: scaledPx(20.5),
            }}
            className="mt-2.5 whitespace-pre-line text-[15px] leading-[20.5px]"
          >
            <HighlightedSocialText
              text={post.text}
              accentColor={palette.accent}
              emojiStyle={emojiStyle}
            />
          </p>
        ) : null}

        <PostMediaGrid photos={post.photos} borderColor={palette.border} />

        {quoteAuthor && post.quotePost ? (
          <QuoteCard
            palette={palette}
            author={quoteAuthor}
            body={post.quotePost.body}
            time={post.quotePost.time}
            emojiStyle={emojiStyle}
          />
        ) : null}

        <div
          style={{ color: palette.subText, borderColor: palette.border }}
          className="mt-3 flex items-center justify-between border-y py-2 text-[11.5px]"
        >
          <span className="flex items-center gap-1 font-medium">
            <span className="inline-flex h-4 w-4 items-center justify-center rounded-full bg-[#1877F2] text-white">
              <ThumbsUp className="h-2.5 w-2.5" />
            </span>
            {post.metrics.likes}
          </span>
          <span>
            {post.metrics.comments} Komentar · {post.metrics.reposts} Dibagikan
          </span>
        </div>

        {post.replies.slice(0, 3).map((rep) => {
          const repAuthor = resolvePanelParticipant(
            cast,
            rep.authorId,
            overrides,
          );
          return (
            <div key={rep.id} className="mt-2.5 flex items-start gap-2">
              <ClassicAvatar participant={repAuthor} size={28} />
              <div
                style={{
                  backgroundColor: dark ? "#3A3B3C" : "#F0F2F5",
                }}
                className="max-w-[390px] rounded-2xl px-3 py-1.5 text-[12.5px]"
              >
                <span className="font-bold">{repAuthor.display_name}</span>
                <p className="leading-[17px]">
                  <HighlightedSocialText
                    text={rep.text}
                    accentColor={palette.accent}
                    emojiStyle={emojiStyle}
                  />
                </p>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );

  const renderTwitterOrThreads = () => {
    const isThreads = skinKey === "threads_post";
    const hasThread = post.replies.length > 0;
    return (
      <div className="flex flex-1 flex-col justify-start overflow-hidden pt-2">
        {!post.repliesOnly ? (
          <div className="flex items-stretch gap-3">
            <div className="flex flex-col items-center">
              <ClassicAvatar participant={author} size={40} />
              {hasThread ? (
                <div
                  style={{ backgroundColor: palette.border }}
                  className="mt-1.5 w-[2px] flex-1 rounded-full"
                />
              ) : null}
            </div>
            <div className="min-w-0 flex-1 pb-2">
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <div className="flex items-center gap-1 text-[15px] font-bold leading-5">
                    <span className="truncate">{author.display_name}</span>
                    <ClassicVerifiedBadge
                      tier={author.verified_tier}
                      size={14}
                    />
                  </div>
                  <p
                    style={{ color: palette.subText }}
                    className="truncate text-[12.5px]"
                  >
                    @{author.handle || author.char_key} ·{" "}
                    {post.date ? `${post.time} · ${post.date}` : post.time}
                  </p>
                </div>
                <span className="text-[14px] font-black opacity-75">
                  {isThreads ? "@" : "𝕏"}
                </span>
              </div>

              {post.text ? (
                <p
                  style={{
                    fontSize: scaledPx(15.5),
                    lineHeight: scaledPx(21.5),
                  }}
                  className="mt-2 whitespace-pre-line text-[15.5px] leading-[21.5px]"
                >
                  <HighlightedSocialText
                    text={post.text}
                    accentColor={palette.accent}
                    emojiStyle={emojiStyle}
                  />
                </p>
              ) : null}

              <PostMediaGrid
                photos={post.photos}
                borderColor={palette.border}
              />

              {quoteAuthor && post.quotePost ? (
                <QuoteCard
                  palette={palette}
                  author={quoteAuthor}
                  body={post.quotePost.body}
                  time={post.quotePost.time}
                  emojiStyle={emojiStyle}
                />
              ) : null}

              <div
                style={{ color: palette.subText, borderColor: palette.border }}
                className="mt-3 flex items-center justify-between border-t pt-2.5 text-[12px]"
              >
                <span className="inline-flex items-center gap-1">
                  <MessageCircle className="h-3.5 w-3.5" />
                  {post.metrics.comments}
                </span>
                <span className="inline-flex items-center gap-1">
                  <Repeat2 className="h-3.5 w-3.5" />
                  {post.metrics.reposts}
                </span>
                <span className="inline-flex items-center gap-1">
                  <Heart className="h-3.5 w-3.5" />
                  {post.metrics.likes}
                </span>
                {!isThreads ? (
                  <span className="inline-flex items-center gap-1">
                    <BarChart2 className="h-3.5 w-3.5" />
                    {post.metrics.views}
                  </span>
                ) : (
                  <Send className="h-3.5 w-3.5" />
                )}
                <Bookmark className="h-3.5 w-3.5" />
              </div>
            </div>
          </div>
        ) : null}

        {/* Stacked Thread Replies with vertical spine */}
        {post.replies.slice(0, 4).map((rep, idx) => {
          const repAuthor = resolvePanelParticipant(
            cast,
            rep.authorId,
            overrides,
          );
          const isLast = idx === Math.min(3, post.replies.length - 1);
          return (
            <div key={rep.id} className="mt-1 flex items-stretch gap-3">
              <div className="flex flex-col items-center">
                <ClassicAvatar participant={repAuthor} size={34} />
                {!isLast ? (
                  <div
                    style={{ backgroundColor: palette.border }}
                    className="mt-1 w-[2px] flex-1 rounded-full"
                  />
                ) : null}
              </div>
              <div className="min-w-0 flex-1 pb-2.5">
                <div className="flex items-center gap-1 text-[13.5px]">
                  <span className="font-bold truncate">
                    {repAuthor.display_name}
                  </span>
                  <ClassicVerifiedBadge
                    tier={repAuthor.verified_tier}
                    size={13}
                  />
                  <span
                    style={{ color: palette.subText }}
                    className="truncate text-[12px]"
                  >
                    @{repAuthor.handle || repAuthor.char_key} ·{" "}
                    {rep.time || "2m"}
                  </span>
                </div>
                <p className="mt-0.5 whitespace-pre-line text-[14px] leading-[19px]">
                  <HighlightedSocialText
                    text={rep.text}
                    accentColor={palette.accent}
                    emojiStyle={emojiStyle}
                  />
                </p>
              </div>
            </div>
          );
        })}
      </div>
    );
  };

  const renderXHome = () => {
    const items =
      post.feedPosts.length > 0
        ? post.feedPosts
        : [
            {
              id: "fallback_1",
              authorId: post.contactId,
              text:
                post.text ||
                "Baru turun dari lobi dan langsung hujan deras. Ada yang masih di gedung?",
              time: post.time || "4m",
              likes: post.metrics.likes,
              reposts: post.metrics.reposts,
              comments: post.metrics.comments,
              views: post.metrics.views,
            },
          ];

    return (
      <div className="flex flex-1 flex-col overflow-hidden">
        {/* X Home Top App Bar */}
        <div className="flex items-center justify-between py-2">
          <ClassicAvatar participant={author} size={28} />
          <span className="text-[19px] font-black leading-none">𝕏</span>
          <div className="w-7" />
        </div>

        {/* For you / Following Tabs */}
        <div
          style={{ borderColor: palette.border }}
          className="grid grid-cols-2 border-b text-center text-[13px] font-bold"
        >
          <div className="flex justify-center py-2">
            <span
              style={{
                borderBottomColor:
                  post.tab === "for_you" ? palette.accent : "transparent",
                color: post.tab === "for_you" ? palette.text : palette.subText,
              }}
              className="border-b-[3px] pb-1.5"
            >
              For you
            </span>
          </div>
          <div className="flex justify-center py-2">
            <span
              style={{
                borderBottomColor:
                  post.tab === "following" ? palette.accent : "transparent",
                color:
                  post.tab === "following" ? palette.text : palette.subText,
              }}
              className="border-b-[3px] pb-1.5"
            >
              Following
            </span>
          </div>
        </div>

        {/* Multi-post timeline feed */}
        <div
          style={{ borderColor: palette.border }}
          className="flex-1 divide-y overflow-hidden"
        >
          {items.slice(0, 6).map((fp) => {
            const fpAuthor = resolvePanelParticipant(
              cast,
              fp.authorId,
              overrides,
            );
            const displayName = fp.authorName || fpAuthor.display_name;
            const handle = (
              fp.handle ||
              fpAuthor.handle ||
              fpAuthor.char_key
            ).replace(/^@/, "");
            const safeImg = rewriteMediaForSameOriginCapture(fp.imageUrl);
            return (
              <article
                key={fp.id}
                style={{ borderColor: palette.border }}
                className="flex items-start gap-2.5 py-2.5"
              >
                <ClassicAvatar participant={fpAuthor} size={36} />
                <div className="min-w-0 flex-1">
                  <div className="flex items-center justify-between gap-1">
                    <div className="flex min-w-0 items-center gap-1 text-[13px]">
                      <span className="truncate font-bold">{displayName}</span>
                      <ClassicVerifiedBadge
                        tier={fpAuthor.verified_tier}
                        size={13}
                      />
                      <span
                        style={{ color: palette.subText }}
                        className="truncate text-[12px]"
                      >
                        @{handle} · {fp.time}
                      </span>
                    </div>
                    <MoreHorizontal
                      style={{ color: palette.subText }}
                      className="h-3.5 w-3.5 shrink-0 opacity-70"
                    />
                  </div>

                  {fp.text ? (
                    <p
                      style={{
                        fontSize: scaledPx(13.5),
                        lineHeight: scaledPx(18.5),
                      }}
                      className="mt-1 whitespace-pre-line text-[13.5px] leading-[18.5px]"
                    >
                      <HighlightedSocialText
                        text={fp.text}
                        accentColor={palette.accent}
                        emojiStyle={emojiStyle}
                      />
                    </p>
                  ) : null}

                  {safeImg ? (
                    <div
                      style={{ borderColor: palette.border }}
                      className="mt-2 overflow-hidden rounded-xl border"
                    >
                      <img
                        src={safeImg}
                        alt={displayName}
                        crossOrigin="anonymous"
                        className="h-[110px] w-full object-cover"
                      />
                    </div>
                  ) : null}

                  <div
                    style={{ color: palette.subText }}
                    className="mt-2 flex items-center justify-between pr-4 text-[11px]"
                  >
                    <span className="inline-flex items-center gap-1">
                      <MessageCircle className="h-3.5 w-3.5" />
                      {fp.comments}
                    </span>
                    <span className="inline-flex items-center gap-1">
                      <Repeat2 className="h-3.5 w-3.5" />
                      {fp.reposts}
                    </span>
                    <span className="inline-flex items-center gap-1">
                      <Heart className="h-3.5 w-3.5" />
                      {fp.likes}
                    </span>
                    <span className="inline-flex items-center gap-1">
                      <BarChart2 className="h-3.5 w-3.5" />
                      {fp.views}
                    </span>
                  </div>
                </div>
              </article>
            );
          })}
        </div>
      </div>
    );
  };

  const rootNode = (
    <div
      ref={canvasRef}
      style={{
        width: `${dims.logicalWidth}px`,
        height: `${dims.logicalHeight}px`,
        fontFamily: CLASSIC_FONT_FAMILY,
        backgroundColor: palette.bg,
        color: palette.text,
      }}
      className="relative flex flex-col justify-between overflow-hidden select-none"
    >
      <div style={{ padding: `16px ${CLASSIC_SAFE_INSET}px 0` }}>
        <ClassicStatusBar statusBar={statusBar} className="mb-2" />
      </div>

      <div
        style={{ padding: `0 ${CLASSIC_SAFE_INSET}px` }}
        className="flex flex-1 flex-col overflow-hidden"
      >
        {skinKey === "x_home"
          ? renderXHome()
          : skinKey === "tiktok_post"
            ? renderTikTok()
            : skinKey === "instagram"
              ? renderInstagram()
              : skinKey === "facebook"
                ? renderFacebook()
                : renderTwitterOrThreads()}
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
