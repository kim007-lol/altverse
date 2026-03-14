"use client";

import React, { useState } from "react";
import {
  Heart,
  Repeat2,
  MessageCircle,
  BadgeCheck,
  Bookmark,
  Share2,
  Phone,
  Video,
  Mic,
  Volume2,
  Lock,
  Music2,
  Play,
  Sparkles,
  CheckCheck,
  FileText,
  Mail,
  Users,
  Eye,
  Flame,
  Bell,
} from "lucide-react";
import { resolveMediaUrl } from "@/lib/api-client";
import {
  ClassicCharacter,
  resolveClassicCharacter,
} from "@/lib/au-classic-schema";
import { useLanguageStore } from "@/lib/language-store";
import { useThemeStore } from "@/lib/theme-store";

export interface AuCharacter extends ClassicCharacter {
  avatar?: string;
  avatar_url?: string;
  role?: string;
}

function VerifiedIcon({ tier }: { tier?: string }) {
  if (!tier || tier === "none") return null;
  const color =
    tier === "gold"
      ? "text-amber-400"
      : tier === "grey"
      ? "text-slate-400"
      : "text-sky-400";
  return <BadgeCheck className={`w-3.5 h-3.5 shrink-0 ${color}`} />;
}

function HighlightedSocialText({ text }: { text: string }) {
  const parts = text.split(/(\s+)/);
  return (
    <>
      {parts.map((part, idx) => {
        if (/^[@#][a-zA-Z0-9_]+/.test(part)) {
          return (
            <span key={idx} className="text-sky-400 font-semibold">
              {part}
            </span>
          );
        }
        return <React.Fragment key={idx}>{part}</React.Fragment>;
      })}
    </>
  );
}

export function ClassicAuRenderer({
  blocks,
  characters = [],
  activeBlockIndex,
  onSelectBlock,
  showPanelActions = false,
  onCommentPanel,
}: {
  blocks: any[];
  characters?: AuCharacter[];
  activeBlockIndex?: number;
  onSelectBlock?: (index: number) => void;
  showPanelActions?: boolean;
  onCommentPanel?: (panelNumber: number, block: any) => void;
}) {
  const tokens = useThemeStore((s) => s.tokens);
  const locale = useLanguageStore((s) => s.locale);
  const [bookmarkedPanels, setBookmarkedPanels] = useState<Record<number, boolean>>({});
  const [copiedPanel, setCopiedPanel] = useState<number | null>(null);

  const normalizedChars: ClassicCharacter[] = characters.map((c, idx) => ({
    id: c.id || c.name || `char_${idx}`,
    name: c.name || (locale === "id" ? "Karakter" : "Character"),
    fullName: c.fullName || c.name,
    handle: (c.handle || c.name || "user").replace(/^@/, ""),
    avatarUrl: resolveMediaUrl(c.avatarUrl || c.avatar || c.avatar_url),
    avatarColor: c.avatarColor || "#38BDF8",
    verifiedTier: c.verifiedTier || "blue",
    roleColor: c.roleColor || "#38BDF8",
    roleTag: c.roleTag || "",
    isProtagonist: c.isProtagonist ?? idx === 0,
  }));

  if (!Array.isArray(blocks) || blocks.length === 0) {
    return (
      <div
        style={{ color: tokens.textSecondary }}
        className="p-8 text-center text-xs"
      >
        {locale === "id"
          ? "Belum ada panel cerita AU Classic pada episode ini."
          : "No AU Classic story panels in this episode yet."}
      </div>
    );
  }

  const renderAvatar = (charObj: ClassicCharacter, sizeClass = "w-9 h-9 text-xs") => {
    if (charObj.avatarUrl) {
      return (
        <img
          src={charObj.avatarUrl}
          alt={charObj.name}
          className={`${sizeClass} rounded-full object-cover shrink-0`}
        />
      );
    }
    return (
      <div
        style={{ backgroundColor: charObj.avatarColor || tokens.accent }}
        className={`${sizeClass} rounded-full flex items-center justify-center text-white font-extrabold shrink-0`}
      >
        {(charObj.name || "K").charAt(0).toUpperCase()}
      </div>
    );
  };

  const renderTopNotificationBanner = (banner: any) => {
    if (!banner || !banner.enabled) return null;
    const senderChar = resolveClassicCharacter(
      normalizedChars,
      banner.senderId || banner.senderName
    );
    const appLabel =
      banner.app === "whatsapp"
        ? "WHATSAPP"
        : banner.app === "instagram"
        ? "INSTAGRAM"
        : banner.app === "x"
        ? "X"
        : "MESSAGES";

    return (
      <div className="mb-3 mx-1 px-3.5 py-2.5 rounded-2xl bg-slate-900/85 backdrop-blur-md border border-white/15 text-white shadow-lg flex items-center gap-3">
        {renderAvatar(senderChar, "w-8 h-8 text-xs")}
        <div className="min-w-0 flex-1">
          <div className="flex items-center justify-between text-[10px] text-slate-300 font-bold">
            <span className="inline-flex items-center gap-1">
              <Bell className="w-3 h-3 text-sky-400" />
              {banner.title || senderChar.name} · {appLabel}
            </span>
            <span>{banner.time || (locale === "id" ? "sekarang" : "now")}</span>
          </div>
          <p className="text-xs font-medium text-white truncate mt-0.5">
            {banner.body ||
              (locale === "id" ? "Pesan baru masuk..." : "New message...")}
          </p>
        </div>
      </div>
    );
  };

  return (
    <div className="max-w-xl mx-auto space-y-5 py-4 px-2 sm:px-4">
      {blocks.map((raw, idx) => {
        if (!raw || typeof raw !== "object") return null;
        const skin = String(
          raw.skin || raw.appStyle || raw.socialType || raw.style || raw.callStyle || raw.type || "chat"
        ).toLowerCase();
        const type = String(raw.type || "chat").toLowerCase();
        const category = String(raw.category || "").toLowerCase();
        const overrides = raw.participantNameOverrides || {};

        const senderRaw = String(
          raw.characterId || raw.sender || raw.character || raw.authorName || raw.author || raw.contactName || "Karakter"
        );
        const charObj = resolveClassicCharacter(normalizedChars, senderRaw, overrides);
        const handle = (raw.handle || charObj.handle || "user").replace(/^@/, "");
        const text = String(raw.text || raw.body || raw.content || raw.message || "");
        const imageUrl = resolveMediaUrl(
          raw.image_url ||
            raw.imageUrl ||
            raw.image_path ||
            raw.imagePath ||
            raw.image ||
            raw.media_url ||
            raw.mediaUrl ||
            raw.url ||
            raw.path ||
            raw.photo
        );
        const time = String(raw.time || raw.timestamp || "21:04");
        const visualEffect: string = raw.visualEffect || "none";
        const effectClass =
          visualEffect === "flashback_sepia"
            ? "sepia-[.55] contrast-95 brightness-95"
            : visualEffect === "film_grain"
            ? "contrast-110 saturate-75"
            : visualEffect === "cold_blue"
            ? "hue-rotate-15 saturate-90"
            : "";

        const isSelected = activeBlockIndex === idx;

        const renderPanelBody = () => {
          // ─── A. LOCKSCREEN iOS TERBARU + MUSIC PLAYER + STACKED NOTIFICATIONS ───
          if (skin === "ios_lockscreen" || category === "lockscreen") {
            const notifications: any[] = Array.isArray(raw.notifications)
              ? raw.notifications
              : [
                  {
                    sender: charObj.name,
                    app: "iMessage",
                    text: text || "Aku udah di depan rumah kamu ya.",
                    time: "Baru saja",
                  },
                ];
            return (
              <div className="rounded-3xl overflow-hidden border border-white/15 bg-gradient-to-b from-slate-900 via-indigo-950 to-slate-950 text-white p-5 space-y-5 shadow-xl">
                {renderTopNotificationBanner(raw.notificationBanner)}
                <div className="text-center pt-3 space-y-1">
                  <div className="inline-flex items-center gap-1 text-[11px] text-white/70 font-semibold">
                    <Lock className="w-3 h-3" />
                    <span>{raw.lockDate || "Sabtu, 9 November"}</span>
                  </div>
                  <div className="text-5xl font-extrabold tracking-tight">
                    {time || "09:41"}
                  </div>
                </div>

                {/* Lockscreen Music Player */}
                {raw.songTitle && (
                  <div className="p-3.5 rounded-2xl bg-white/10 backdrop-blur-md border border-white/15 flex items-center gap-3">
                    <div className="w-11 h-11 rounded-xl bg-sky-500/30 flex items-center justify-center shrink-0">
                      <Music2 className="w-5 h-5 text-sky-300" />
                    </div>
                    <div className="min-w-0 flex-1">
                      <div className="text-xs font-extrabold truncate">
                        {raw.songTitle}
                      </div>
                      <div className="text-[11px] text-white/70 truncate">
                        {raw.songArtist || charObj.name}
                      </div>
                      <div className="w-full h-1 bg-white/20 rounded-full mt-1.5 overflow-hidden">
                        <div className="w-2/3 h-full bg-white rounded-full" />
                      </div>
                    </div>
                    <Play className="w-4 h-4 text-white shrink-0" />
                  </div>
                )}

                {/* Stacked Glass Notifications */}
                <div className="space-y-2.5">
                  {notifications.map((n, nIdx) => {
                    const nChar = resolveClassicCharacter(
                      normalizedChars,
                      n.sender || charObj.name,
                      overrides
                    );
                    return (
                      <div
                        key={nIdx}
                        className="p-3.5 rounded-2xl bg-white/12 backdrop-blur-md border border-white/15 flex items-start gap-3"
                      >
                        {renderAvatar(nChar, "w-9 h-9 text-xs")}
                        <div className="min-w-0 flex-1">
                          <div className="flex items-center justify-between text-[11px]">
                            <span className="font-extrabold">{nChar.name}</span>
                            <span className="text-white/60">{n.time || "sekarang"}</span>
                          </div>
                          <p className="text-xs text-white/90 leading-snug mt-0.5">
                            {n.text}
                          </p>
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            );
          }

          // ─── B. CALLS (iOS AUDIO / FACETIME / GROUP CALL / DISCORD VC) ───
          if (type === "call" || category === "call") {
            const isDiscordCall = skin === "discord_call";
            const isGroupCall = skin === "group_facetime";
            const callParticipants: ClassicCharacter[] = isGroupCall
              ? normalizedChars.slice(0, 4)
              : [charObj];

            return (
              <div
                className={`rounded-3xl overflow-hidden border p-6 text-white space-y-5 shadow-xl ${
                  isDiscordCall
                    ? "bg-[#1E1F22] border-white/10"
                    : "bg-gradient-to-b from-slate-800 via-slate-900 to-black border-white/15"
                }`}
              >
                {renderTopNotificationBanner(raw.notificationBanner)}
                {isGroupCall || isDiscordCall ? (
                  <div className="space-y-3">
                    <div className="flex items-center justify-between text-xs text-white/70 font-bold">
                      <span>
                        {isDiscordCall ? "Discord Voice · #lounge" : "Group FaceTime"}
                      </span>
                      <span>{raw.callDuration || "12:08"}</span>
                    </div>
                    <div className="grid grid-cols-2 gap-2.5">
                      {callParticipants.map((p, pIdx) => (
                        <div
                          key={pIdx}
                          className={`p-4 rounded-2xl bg-white/5 flex flex-col items-center gap-2 border ${
                            pIdx === 0 ? "border-emerald-400" : "border-white/10"
                          }`}
                        >
                          {renderAvatar(p, "w-12 h-12 text-sm")}
                          <span className="text-xs font-bold">{p.name}</span>
                        </div>
                      ))}
                    </div>
                  </div>
                ) : (
                  <div className="text-center space-y-2 py-4">
                    <div className="flex justify-center">
                      {renderAvatar(charObj, "w-20 h-20 text-2xl")}
                    </div>
                    <div className="text-xl font-extrabold pt-2">{charObj.name}</div>
                    <div className="text-xs text-emerald-400 font-semibold">
                      {raw.callStatus || "Terhubung"} · {raw.callDuration || "04:12"}
                    </div>
                    {text && (
                      <p className="text-xs text-white/80 italic pt-2 max-w-xs mx-auto">
                        &ldquo;{text}&rdquo;
                      </p>
                    )}
                  </div>
                )}

                <div className="flex items-center justify-center gap-5 pt-2">
                  <div className="w-11 h-11 rounded-full bg-white/15 flex items-center justify-center">
                    <Mic className="w-4 h-4" />
                  </div>
                  <div className="w-11 h-11 rounded-full bg-white/15 flex items-center justify-center">
                    <Video className="w-4 h-4" />
                  </div>
                  <div className="w-11 h-11 rounded-full bg-white/15 flex items-center justify-center">
                    <Volume2 className="w-4 h-4" />
                  </div>
                  <div className="w-11 h-11 rounded-full bg-rose-500 flex items-center justify-center">
                    <Phone className="w-4 h-4 rotate-135" />
                  </div>
                </div>
              </div>
            );
          }

          // ─── C. STORIES, BEREAL, STORY NOTES & LIVE STREAM ───
          if (
            category === "story" ||
            category === "story_notes" ||
            category === "live" ||
            ["ig_story", "bereal_dual", "story_views", "ig_note", "ig_note_reply", "tiktok_live", "ig_live"].includes(skin)
          ) {
            if (skin === "ig_note" || skin === "ig_note_reply") {
              return (
                <div
                  style={{ backgroundColor: tokens.surface, borderColor: tokens.border }}
                  className="p-5 rounded-3xl border space-y-4 text-center"
                >
                  {renderTopNotificationBanner(raw.notificationBanner)}
                  <div className="inline-block max-w-xs px-4 py-2.5 rounded-2xl bg-sky-500/15 border border-sky-400/30 text-xs font-semibold">
                    <div>{text || "lagi pengen kopi susu..."}</div>
                    {raw.songTitle && (
                      <div className="text-[10px] text-sky-400 mt-1 flex items-center justify-center gap-1">
                        <Music2 className="w-3 h-3" />
                        <span>{raw.songTitle}</span>
                      </div>
                    )}
                  </div>
                  <div className="flex flex-col items-center gap-1.5">
                    {renderAvatar(charObj, "w-14 h-14 text-base")}
                    <span className="text-xs font-extrabold">{charObj.name}</span>
                    <span style={{ color: tokens.textSecondary }} className="text-[10px]">
                      Instagram Note · {time}
                    </span>
                  </div>
                </div>
              );
            }

            const isLive = skin === "tiktok_live" || skin === "ig_live";
            return (
              <div className="rounded-3xl overflow-hidden border border-white/15 bg-slate-950 text-white relative min-h-[380px] flex flex-col justify-between p-4">
                {imageUrl && (
                  <img
                    src={imageUrl}
                    alt="Story/Live background"
                    className="absolute inset-0 w-full h-full object-cover opacity-80"
                  />
                )}
                <div className="relative z-10 space-y-2">
                  {renderTopNotificationBanner(raw.notificationBanner)}
                  <div className="flex items-center justify-between">
                    <div className="flex items-center gap-2">
                      {renderAvatar(charObj, "w-8 h-8 text-xs")}
                      <div>
                        <div className="text-xs font-extrabold flex items-center gap-1">
                          <span>{charObj.name}</span>
                          <VerifiedIcon tier={charObj.verifiedTier} />
                        </div>
                        <div className="text-[10px] text-white/75">{time}</div>
                      </div>
                    </div>
                    {isLive ? (
                      <div className="flex items-center gap-1.5">
                        <span className="px-2 py-0.5 rounded-md bg-rose-600 text-[10px] font-black uppercase">
                          LIVE
                        </span>
                        <span className="px-2 py-0.5 rounded-md bg-black/50 text-[10px] font-bold flex items-center gap-1">
                          <Eye className="w-3 h-3" />
                          {raw.likes || "2.4K"}
                        </span>
                      </div>
                    ) : (
                      <span className="px-2.5 py-0.5 rounded-full bg-emerald-500 text-[10px] font-extrabold">
                        ★ Close Friends
                      </span>
                    )}
                  </div>
                </div>

                <div className="relative z-10 space-y-2.5 pt-24">
                  {raw.songTitle && (
                    <div className="inline-flex items-center gap-2 px-3 py-1.5 rounded-xl bg-black/60 backdrop-blur-md border border-white/15 text-xs">
                      <Music2 className="w-3.5 h-3.5 text-sky-400" />
                      <span className="font-bold">{raw.songTitle}</span>
                    </div>
                  )}
                  {text && (
                    <div className="p-3 rounded-2xl bg-black/55 backdrop-blur-md text-sm font-semibold">
                      {text}
                    </div>
                  )}
                </div>
              </div>
            );
          }

          // ─── D. SOCIAL PROFILES (X / IG / TIKTOK PROFILE) ───
          if (category === "profile" || ["x_profile", "ig_profile", "tiktok_profile"].includes(skin)) {
            return (
              <div
                style={{ backgroundColor: tokens.surface, borderColor: tokens.border }}
                className="p-5 rounded-3xl border space-y-4"
              >
                {renderTopNotificationBanner(raw.notificationBanner)}
                <div className="flex items-center gap-3.5">
                  {renderAvatar(charObj, "w-16 h-16 text-xl")}
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-1 text-base font-extrabold">
                      <span>{charObj.name}</span>
                      <VerifiedIcon tier={charObj.verifiedTier} />
                    </div>
                    <div style={{ color: tokens.textSecondary }} className="text-xs">
                      @{handle}
                    </div>
                    <div className="flex items-center gap-4 text-xs font-bold mt-2">
                      <span>{raw.retweets || "142"} Following</span>
                      <span>{raw.likes || "18.5K"} Followers</span>
                    </div>
                  </div>
                  <span className="px-3.5 py-1.5 rounded-full bg-sky-500 text-white text-xs font-extrabold">
                    Following
                  </span>
                </div>
                {text && <p className="text-xs leading-relaxed whitespace-pre-line">{text}</p>}
              </div>
            );
          }

          // ─── E. CORPO (GMAIL THREAD & TEAMS WORK CHAT) ───
          if (category === "corpo" || skin === "gmail_thread") {
            return (
              <div
                style={{ backgroundColor: tokens.surface, borderColor: tokens.border }}
                className="p-5 rounded-2xl border space-y-3"
              >
                {renderTopNotificationBanner(raw.notificationBanner)}
                <div className="flex items-center justify-between border-b pb-2.5" style={{ borderColor: tokens.border }}>
                  <div className="flex items-center gap-2">
                    <Mail className="w-4 h-4 text-rose-500" />
                    <span className="text-xs font-extrabold">
                      {raw.subject || "Re: Jadwal Meeting Proyek"}
                    </span>
                  </div>
                  <span style={{ color: tokens.textSecondary }} className="text-[11px]">
                    {time}
                  </span>
                </div>
                <div className="flex items-center gap-2.5">
                  {renderAvatar(charObj, "w-8 h-8 text-xs")}
                  <div className="text-xs">
                    <div className="font-bold">{charObj.name}</div>
                    <div style={{ color: tokens.textSecondary }} className="text-[10px]">
                      &lt;{handle}@company.co.id&gt;
                    </div>
                  </div>
                </div>
                <p className="text-xs sm:text-sm leading-relaxed whitespace-pre-line">{text}</p>
              </div>
            );
          }

          // ─── F. SOCIAL POST BLOCK (X / TWITTER, INSTAGRAM, FACEBOOK, TIKTOK) ───
          if (type === "tweet" || category === "post") {
            const quotePost = raw.quotePost;
            const threadReplies: any[] = Array.isArray(raw.threadReplies)
              ? raw.threadReplies
              : [];
            const repliesOnly = Boolean(raw.repliesOnly);

            return (
              <div
                style={{
                  backgroundColor: tokens.surface,
                  borderColor: tokens.border,
                }}
                className="p-4 rounded-2xl border shadow-xs space-y-3"
              >
                {renderTopNotificationBanner(raw.notificationBanner)}

                {!repliesOnly && (
                  <>
                    <div className="flex items-center gap-2.5">
                      {renderAvatar(charObj, "w-10 h-10 text-sm")}
                      <div className="min-w-0 flex-1">
                        <div className="flex items-center gap-1 text-xs font-extrabold">
                          <span className="truncate">{charObj.name}</span>
                          <VerifiedIcon tier={charObj.verifiedTier} />
                        </div>
                        <div
                          style={{ color: tokens.textSecondary }}
                          className="text-[11px] truncate"
                        >
                          @{handle}
                        </div>
                      </div>
                      <span className="text-xs font-black opacity-70">
                        {skin === "instagram" ? "IG" : skin === "facebook" ? "FB" : "𝕏"}
                      </span>
                    </div>

                    {text && (
                      <p className="text-sm leading-relaxed whitespace-pre-line">
                        <HighlightedSocialText text={text} />
                      </p>
                    )}

                    {imageUrl && (
                      <div
                        className="rounded-xl overflow-hidden border"
                        style={{ borderColor: tokens.border }}
                      >
                        <img
                          src={imageUrl}
                          alt="Post media"
                          className="w-full max-h-96 object-cover"
                        />
                      </div>
                    )}

                    {/* Quote Post / Retweet Card */}
                    {quotePost && quotePost.enabled && (
                      <div
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="p-3 rounded-xl border space-y-1.5"
                      >
                        <div className="flex items-center gap-1.5 text-xs font-bold">
                          <span>{quotePost.authorName || " Karakter"}</span>
                          <span style={{ color: tokens.textSecondary }} className="text-[11px]">
                            @{(quotePost.handle || "user").replace(/^@/, "")}
                          </span>
                        </div>
                        <p className="text-xs leading-relaxed whitespace-pre-line">
                          <HighlightedSocialText text={quotePost.body || ""} />
                        </p>
                      </div>
                    )}

                    <div
                      style={{
                        color: tokens.textSecondary,
                        borderColor: tokens.border,
                      }}
                      className="flex items-center justify-between text-[11px] pt-2 border-t"
                    >
                      <span>{time}</span>
                      <div className="flex items-center gap-4">
                        <span className="flex items-center gap-1">
                          <MessageCircle className="w-3.5 h-3.5" />
                          <span>{raw.comments ?? raw.replies ?? 12}</span>
                        </span>
                        <span className="flex items-center gap-1 text-emerald-400">
                          <Repeat2 className="w-3.5 h-3.5" />
                          <span>{raw.retweets ?? 48}</span>
                        </span>
                        <span className="flex items-center gap-1 text-rose-500">
                          <Heart className="w-3.5 h-3.5" />
                          <span>{raw.likes ?? 320}</span>
                        </span>
                      </div>
                    </div>
                  </>
                )}

                {/* Threaded Replies / Komentar Netizen */}
                {threadReplies.length > 0 && (
                  <div
                    className="space-y-2.5 pt-2 border-t"
                    style={{ borderColor: tokens.border }}
                  >
                    {threadReplies.map((rep, rIdx) => {
                      const repChar = resolveClassicCharacter(
                        normalizedChars,
                        rep.authorId || rep.authorName,
                        overrides
                      );
                      return (
                        <div key={rIdx} className="flex items-start gap-2.5 pl-1">
                          <div className="flex flex-col items-center">
                            {renderAvatar(repChar, "w-7 h-7 text-[10px]")}
                            {rIdx < threadReplies.length - 1 && (
                              <div
                                className="w-0.5 h-5 mt-1"
                                style={{ backgroundColor: tokens.border }}
                              />
                            )}
                          </div>
                          <div className="min-w-0 flex-1 text-xs space-y-0.5">
                            <div className="flex items-center gap-1">
                              <span className="font-extrabold">{repChar.name}</span>
                              <VerifiedIcon tier={repChar.verifiedTier} />
                              <span
                                style={{ color: tokens.textSecondary }}
                                className="text-[10px]"
                              >
                                @{rep.handle || repChar.handle} · {rep.time || "2m"}
                              </span>
                            </div>
                            <p className="leading-snug whitespace-pre-line">
                              <HighlightedSocialText text={rep.text || ""} />
                            </p>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                )}
              </div>
            );
          }

          // ─── G. NARRATION / PAPER BLOCK (8 PAPER STYLES + STABILO HIGHLIGHT) ───
          if (type === "narasi" || type === "narrative" || category === "narration") {
            const paperStyle =
              skin === "sticky_yellow"
                ? { bg: "#FEF08A", fg: "#1E293B", border: "#FACC15" }
                : skin === "paper" || skin === "kraft_paper"
                ? { bg: "#F5E6C8", fg: "#2C1E14", border: "#D6C29F" }
                : skin === "ruled_paper" || skin === "light" || skin === "crumpled_paper"
                ? { bg: "#FFFFFF", fg: "#0F172A", border: "#CBD5E1" }
                : { bg: tokens.surfaceAlt, fg: tokens.textPrimary, border: tokens.border };

            const highlightColor =
              raw.highlightColor === "yellow"
                ? "bg-yellow-300/60 px-1 rounded"
                : raw.highlightColor === "pink"
                ? "bg-pink-300/60 px-1 rounded"
                : raw.highlightColor === "green"
                ? "bg-emerald-300/60 px-1 rounded"
                : raw.highlightColor === "blue"
                ? "bg-sky-300/60 px-1 rounded"
                : "";

            return (
              <div
                style={{
                  backgroundColor: paperStyle.bg,
                  color: paperStyle.fg,
                  borderColor: paperStyle.border,
                }}
                className={`my-2 px-5 py-4 rounded-2xl border leading-relaxed text-sm space-y-2 ${
                  raw.textAlign === "left"
                    ? "text-left"
                    : raw.textAlign === "right"
                    ? "text-right"
                    : "text-center italic"
                }`}
              >
                {renderTopNotificationBanner(raw.notificationBanner)}
                {raw.sceneHeader && (
                  <div className="text-[10px] font-black uppercase tracking-widest opacity-60">
                    {raw.sceneHeader}
                  </div>
                )}
                <p className="whitespace-pre-line">
                  <span className={highlightColor}>{text}</span>
                </p>
                {imageUrl && (
                  <img
                    src={imageUrl}
                    alt="Narration illustration"
                    className="rounded-xl max-h-72 mx-auto object-cover mt-2"
                  />
                )}
              </div>
            );
          }

          // ─── H. STANDALONE IMAGE BLOCK ───
          if (type === "image") {
            return (
              <div
                className="rounded-2xl overflow-hidden border my-2"
                style={{ borderColor: tokens.border }}
              >
                {renderTopNotificationBanner(raw.notificationBanner)}
                {imageUrl && (
                  <img
                    src={imageUrl}
                    alt={text || "AU Image"}
                    className="w-full object-contain max-h-[650px]"
                  />
                )}
                {text && (
                  <div
                    style={{
                      backgroundColor: tokens.surface,
                      color: tokens.textSecondary,
                    }}
                    className="p-2.5 text-center text-xs"
                  >
                    {text}
                  </div>
                )}
              </div>
            );
          }

          // ─── I. CHAT PANEL (MULTI-MESSAGE PANEL OR SINGLE BUBBLE) ───
          const isGlass = skin === "imessage_glass";
          const isDiscord = skin === "discord";
          const isWhatsApp = skin === "whatsapp";
          const isTikTokDm = skin === "tiktok_dm";
          const isMultiMessagePanel = Array.isArray(raw.messages) && raw.messages.length > 0;

          if (isMultiMessagePanel) {
            const headerChar = resolveClassicCharacter(
              normalizedChars,
              raw.contactName || raw.sender || normalizedChars[1]?.name || "Minji",
              overrides
            );
            return (
              <div
                className={`rounded-3xl overflow-hidden border p-4 space-y-3 shadow-md ${
                  isGlass
                    ? "bg-gradient-to-br from-slate-900/90 via-indigo-950/85 to-slate-900/90 backdrop-blur-xl border-white/20 text-white"
                    : isDiscord
                    ? "bg-[#313338] border-white/10 text-white"
                    : isWhatsApp
                    ? "bg-[#0B141A] border-emerald-500/20 text-white"
                    : ""
                }`}
                style={
                  !isGlass && !isDiscord && !isWhatsApp
                    ? { backgroundColor: tokens.surface, borderColor: tokens.border }
                    : undefined
                }
              >
                {renderTopNotificationBanner(raw.notificationBanner)}

                {/* Header Chat Modern iOS / Platform */}
                <div className="flex items-center justify-between pb-2.5 border-b border-white/10">
                  <div className="flex items-center gap-2.5">
                    {renderAvatar(headerChar, "w-9 h-9 text-xs")}
                    <div>
                      <div className="text-xs font-extrabold flex items-center gap-1.5">
                        <span>{raw.isGroup ? raw.groupName || "Grup Chat" : headerChar.name}</span>
                        {isTikTokDm && (
                          <span className="inline-flex items-center gap-0.5 text-[10px] text-orange-400 font-black">
                            <Flame className="w-3 h-3 fill-orange-400" />
                            {raw.streakCount || 14}
                          </span>
                        )}
                      </div>
                      <div className="text-[10px] opacity-70">
                        {isDiscord
                          ? "#general-chat"
                          : raw.contactStatus || "Online"}
                      </div>
                    </div>
                  </div>
                  <span className="text-[10px] font-extrabold px-2 py-0.5 rounded-full bg-white/10">
                    {isGlass
                      ? "iOS 26 Glass"
                      : isWhatsApp
                      ? "WhatsApp"
                      : isDiscord
                      ? "Discord"
                      : skin.toUpperCase()}
                  </span>
                </div>

                {/* Daftar Bubble Pesan */}
                <div className="space-y-2.5">
                  {raw.messages.map((m: any, mIdx: number) => {
                    const msgChar = resolveClassicCharacter(
                      normalizedChars,
                      m.senderId || m.sender,
                      overrides
                    );
                    const isRight = Boolean(m.isMe ?? m.is_right);
                    return (
                      <React.Fragment key={mIdx}>
                        {m.timeSeparatorBefore && (
                          <div className="text-center py-1">
                            <span className="px-2.5 py-0.5 rounded-full bg-white/10 text-[10px] opacity-75">
                              {m.timeSeparatorBefore}
                            </span>
                          </div>
                        )}
                        {m.eventLabel && (
                          <div className="text-center py-1">
                            <span className="px-3 py-1 rounded-xl bg-white/5 border border-white/10 text-[10px] opacity-80">
                              {m.eventLabel}
                            </span>
                          </div>
                        )}
                        <div
                          className={`flex items-end gap-2 ${
                            isRight ? "flex-row-reverse" : "flex-row"
                          }`}
                        >
                          {!isRight && renderAvatar(msgChar, "w-7 h-7 text-[10px]")}
                          <div
                            className={`max-w-[78%] px-3.5 py-2 rounded-2xl space-y-1 relative ${
                              isGlass
                                ? isRight
                                  ? "bg-sky-500/45 backdrop-blur-md border border-sky-300/35 text-white"
                                  : "bg-white/15 backdrop-blur-md border border-white/20 text-white"
                                : isWhatsApp
                                ? isRight
                                  ? "bg-[#005C4B] text-white"
                                  : "bg-[#202C33] text-white"
                                : isRight
                                ? "bg-sky-500 text-white"
                                : "bg-slate-800 text-white"
                            }`}
                          >
                            {!isRight && (raw.isGroup || isDiscord) && (
                              <div className="flex items-center gap-1.5 text-[10px] font-extrabold">
                                <span style={{ color: msgChar.roleColor || "#38BDF8" }}>
                                  {msgChar.name}
                                </span>
                                {isDiscord && msgChar.roleTag && (
                                  <span className="px-1.5 py-0.2 rounded bg-white/15 text-[9px]">
                                    {msgChar.roleTag}
                                  </span>
                                )}
                              </div>
                            )}
                            {m.replyToText && (
                              <div className="px-2 py-1 rounded-lg bg-black/25 border-l-2 border-sky-300 text-[10px] opacity-85">
                                <div className="font-bold">{m.replyToSender || "Balasan"}</div>
                                <div className="truncate">{m.replyToText}</div>
                              </div>
                            )}
                            {m.isUnsent ? (
                              <p className="text-xs italic opacity-70">
                                {msgChar.name} menarik kembali pesan
                              </p>
                            ) : (
                              <>
                                {m.voiceDuration && (
                                  <div className="flex items-center gap-2 py-1">
                                    <Play className="w-3.5 h-3.5 fill-current" />
                                    <div className="w-24 h-1.5 bg-white/30 rounded-full overflow-hidden">
                                      <div className="w-1/2 h-full bg-white rounded-full" />
                                    </div>
                                    <span className="text-[10px] font-bold">
                                      {m.voiceDuration}
                                    </span>
                                  </div>
                                )}
                                {m.fileName && (
                                  <div className="flex items-center gap-2 p-2 rounded-xl bg-black/20 text-xs">
                                    <FileText className="w-4 h-4 shrink-0" />
                                    <div className="min-w-0 flex-1">
                                      <div className="font-bold truncate">{m.fileName}</div>
                                      <div className="text-[10px] opacity-70">
                                        {m.fileSize || "PDF · 1.8 MB"}
                                      </div>
                                    </div>
                                  </div>
                                )}
                                {m.text && (
                                  <p className="text-xs sm:text-sm leading-relaxed whitespace-pre-line">
                                    {m.text}
                                  </p>
                                )}
                              </>
                            )}
                            <div className="flex items-center justify-end gap-1 text-[10px] opacity-75">
                              {m.isEdited && <span>Diedit ·</span>}
                              <span>{m.time || "20:15"}</span>
                              {isRight && <CheckCheck className="w-3 h-3 text-sky-300" />}
                            </div>
                            {m.reaction && (
                              <span className="absolute -bottom-2 right-2 px-1.5 py-0.5 rounded-full bg-slate-900 border border-white/20 text-[11px] shadow">
                                {m.reaction}
                              </span>
                            )}
                          </div>
                        </div>
                      </React.Fragment>
                    );
                  })}

                  {/* Typing Indicator */}
                  {raw.isTyping && (
                    <div className="text-[11px] italic opacity-75 pl-2">
                      {headerChar.name} sedang mengetik...
                    </div>
                  )}

                  {/* Unsent Draft Text in Composer */}
                  {raw.unsentDraft && (
                    <div className="mt-2 px-3 py-2 rounded-2xl bg-white/10 border border-white/15 text-xs flex items-center justify-between">
                      <span className="opacity-85 truncate">{raw.unsentDraft}</span>
                      <span className="text-[10px] font-bold text-sky-400 ml-2">
                        Draft belum dikirim
                      </span>
                    </div>
                  )}
                </div>
              </div>
            );
          }

          // Single Chat Bubble (Legacy & Quick Chat Block)
          const isRight =
            Boolean(raw.is_me) ||
            Boolean(raw.is_right) ||
            raw.align === "right" ||
            (normalizedChars[0] &&
              charObj.name.toLowerCase() === normalizedChars[0].name.toLowerCase());

          return (
            <div className="space-y-1.5">
              {renderTopNotificationBanner(raw.notificationBanner)}
              {raw.timeSeparatorBefore && (
                <div className="text-center py-1">
                  <span
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      color: tokens.textSecondary,
                    }}
                    className="px-2.5 py-0.5 rounded-full text-[10px] font-bold"
                  >
                    {raw.timeSeparatorBefore}
                  </span>
                </div>
              )}
              <div
                className={`flex items-end gap-2.5 ${
                  isRight ? "flex-row-reverse" : "flex-row"
                }`}
              >
                {renderAvatar(charObj, "w-8 h-8 text-xs")}

                <div
                  style={
                    isGlass
                      ? undefined
                      : {
                          backgroundColor: isRight ? tokens.accent : tokens.surface,
                          color: isRight ? "#ffffff" : tokens.textPrimary,
                          borderColor: isRight ? tokens.accent : tokens.border,
                        }
                  }
                  className={`max-w-[78%] px-4 py-2.5 rounded-2xl border space-y-1 shadow-xs relative ${
                    isGlass
                      ? isRight
                        ? "bg-sky-500/35 backdrop-blur-md border-sky-400/40 text-sky-950 dark:text-white"
                        : "bg-white/20 backdrop-blur-md border-white/30"
                      : ""
                  } ${isRight ? "rounded-br-xs" : "rounded-bl-xs"}`}
                >
                  {!isRight && (
                    <div
                      style={{ color: charObj.roleColor || tokens.accent }}
                      className="text-[11px] font-extrabold flex items-center gap-1"
                    >
                      <span>{charObj.name}</span>
                      {charObj.roleTag && (
                        <span className="px-1.5 py-0.2 rounded bg-sky-500/15 text-[9px]">
                          {charObj.roleTag}
                        </span>
                      )}
                    </div>
                  )}
                  {raw.replyToText && (
                    <div className="px-2.5 py-1 rounded-lg bg-black/15 border-l-2 border-current text-[11px] opacity-85">
                      <div className="font-bold">{raw.replyToSender || "Balasan"}</div>
                      <div className="truncate">{raw.replyToText}</div>
                    </div>
                  )}
                  {text && (
                    <p className="text-xs sm:text-sm leading-relaxed whitespace-pre-line">
                      {text}
                    </p>
                  )}
                  {imageUrl && (
                    <img
                      src={imageUrl}
                      alt="Chat attachment"
                      className="rounded-xl max-h-64 object-cover mt-1"
                    />
                  )}
                  <div className="flex items-center justify-end gap-1 text-[10px] opacity-75">
                    {raw.isEdited && <span>Diedit ·</span>}
                    <span>{time}</span>
                  </div>
                  {raw.reaction && (
                    <span
                      style={{
                        backgroundColor: tokens.surface,
                        borderColor: tokens.border,
                        color: tokens.textPrimary,
                      }}
                      className="absolute -bottom-2.5 right-2 px-1.5 py-0.5 rounded-full border text-[11px] shadow-xs"
                    >
                      {raw.reaction}
                    </span>
                  )}
                </div>
              </div>
            </div>
          );
        };

        return (
          <div
            key={raw.id || idx}
            id={`au-panel-${idx + 1}`}
            onClick={onSelectBlock ? () => onSelectBlock(idx) : undefined}
            className={`relative transition-all ${effectClass} ${
              onSelectBlock ? "cursor-pointer" : ""
            } ${
              isSelected
                ? "ring-2 ring-sky-500 rounded-3xl p-1"
                : ""
            }`}
          >
            {renderPanelBody()}

            {/* Watermark Penulis & Penanda Fiksi Altverse */}
            <div className="pt-1 pr-2 text-right select-none pointer-events-none space-y-0.5">
              {raw.watermark?.enabled && raw.watermark?.text && (
                <div className="text-[10px] opacity-55 font-semibold leading-tight">
                  {raw.watermark.text}
                </div>
              )}
              <div className="text-[9.5px] opacity-40 font-medium tracking-wide leading-tight">
                Altverse · Cerita Fiksi
              </div>
            </div>

            {/* Per-Panel Action Bar (Reader Mode) */}
            {showPanelActions && (
              <div
                style={{
                  borderColor: tokens.border,
                  color: tokens.textSecondary,
                }}
                className="mt-1.5 px-2 py-1 flex items-center justify-between text-[11px]"
              >
                <span className="font-bold opacity-75">Panel #{idx + 1}</span>
                <div className="flex items-center gap-3">
                  {onCommentPanel && (
                    <button
                      type="button"
                      onClick={(e) => {
                        e.stopPropagation();
                        onCommentPanel(idx + 1, raw);
                      }}
                      className="inline-flex items-center gap-1 hover:opacity-100 opacity-80 cursor-pointer font-semibold"
                    >
                      <MessageCircle className="w-3.5 h-3.5" />
                      <span>Komentari #{idx + 1}</span>
                    </button>
                  )}
                  <button
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      setBookmarkedPanels((prev) => ({
                        ...prev,
                        [idx]: !prev[idx],
                      }));
                    }}
                    style={{
                      color: bookmarkedPanels[idx]
                        ? tokens.accent
                        : tokens.textSecondary,
                    }}
                    className="inline-flex items-center gap-1 cursor-pointer font-semibold"
                  >
                    <Bookmark className="w-3.5 h-3.5" />
                    <span>{bookmarkedPanels[idx] ? "Tersimpan" : "Simpan"}</span>
                  </button>
                  <button
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      if (typeof window !== "undefined") {
                        const url = `${window.location.origin}${window.location.pathname}#au-panel-${idx + 1}`;
                        navigator.clipboard?.writeText(url);
                        setCopiedPanel(idx);
                        setTimeout(() => setCopiedPanel(null), 1500);
                      }
                    }}
                    className="inline-flex items-center gap-1 cursor-pointer font-semibold"
                  >
                    <Share2 className="w-3.5 h-3.5" />
                    <span>{copiedPanel === idx ? "Disalin!" : "Bagikan"}</span>
                  </button>
                </div>
              </div>
            )}
          </div>
        );
      })}
    </div>
  );
}
