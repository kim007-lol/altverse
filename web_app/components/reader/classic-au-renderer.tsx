"use client";

import React from "react";
import { Heart, Repeat2, MessageCircle, BadgeCheck } from "lucide-react";
import { resolveMediaUrl } from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";

export interface AuCharacter {
  name: string;
  handle?: string;
  avatar?: string;
  avatar_url?: string;
  role?: string;
}

export function ClassicAuRenderer({
  blocks,
  characters = [],
}: {
  blocks: any[];
  characters?: AuCharacter[];
}) {
  const tokens = useThemeStore((s) => s.getTokens());

  const findCharacter = (nameOrHandle?: string): AuCharacter | undefined => {
    if (!nameOrHandle) return undefined;
    const key = nameOrHandle.toLowerCase().trim();
    return characters.find(
      (c) =>
        (c.name || "").toLowerCase().trim() === key ||
        (c.handle || "").toLowerCase().trim() === key
    );
  };

  if (!Array.isArray(blocks) || blocks.length === 0) {
    return (
      <div
        style={{ color: tokens.textSecondary }}
        className="p-8 text-center text-xs"
      >
        Belum ada blok cerita AU pada episode ini.
      </div>
    );
  }

  return (
    <div className="max-w-xl mx-auto space-y-4 py-4 px-2 sm:px-4">
      {blocks.map((raw, idx) => {
        if (!raw || typeof raw !== "object") return null;
        const type = String(raw.type || "chat").toLowerCase();
        const sender = String(
          raw.sender || raw.character || raw.author || "Karakter"
        );
        const charObj = findCharacter(sender);
        const handle =
          raw.handle ||
          charObj?.handle ||
          sender.toLowerCase().replace(/\s+/g, "_");
        const avatar = resolveMediaUrl(
          raw.avatar || raw.avatar_url || charObj?.avatar || charObj?.avatar_url
        );
        const text = String(raw.text || raw.content || raw.message || "");
        const imageUrl = resolveMediaUrl(
          raw.image_url || raw.image || raw.media_url
        );
        const time = String(raw.time || raw.timestamp || "21:04");

        // 1. TWEET / X POST BLOCK
        if (type === "tweet") {
          return (
            <div
              key={idx}
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
              }}
              className="p-4 rounded-2xl border shadow-xs space-y-3"
            >
              <div className="flex items-center gap-2.5">
                {avatar ? (
                  <img
                    src={avatar}
                    alt={sender}
                    className="w-10 h-10 rounded-full object-cover"
                  />
                ) : (
                  <div
                    style={{ backgroundColor: tokens.accent }}
                    className="w-10 h-10 rounded-full flex items-center justify-center text-white font-bold text-sm"
                  >
                    {sender.charAt(0).toUpperCase()}
                  </div>
                )}
                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-1 text-xs font-extrabold">
                    <span className="truncate">{sender}</span>
                    <BadgeCheck className="w-3.5 h-3.5 text-sky-400 shrink-0" />
                  </div>
                  <div
                    style={{ color: tokens.textSecondary }}
                    className="text-[11px] truncate"
                  >
                    @{handle.replace(/^@/, "")}
                  </div>
                </div>
                <span className="text-xs font-black opacity-60">𝕏</span>
              </div>

              {text && (
                <p className="text-sm leading-relaxed whitespace-pre-line">
                  {text}
                </p>
              )}

              {imageUrl && (
                <div className="rounded-xl overflow-hidden border" style={{ borderColor: tokens.border }}>
                  <img
                    src={imageUrl}
                    alt="Tweet media"
                    className="w-full max-h-96 object-cover"
                  />
                </div>
              )}

              <div
                style={{ color: tokens.textSecondary }}
                className="flex items-center justify-between text-[11px] pt-2 border-t"
              >
                <span>{time}</span>
                <div className="flex items-center gap-4">
                  <span className="flex items-center gap-1">
                    <MessageCircle className="w-3.5 h-3.5" />
                    <span>{raw.replies ?? 12}</span>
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
            </div>
          );
        }

        // 2. NARRATIVE BLOCK
        if (type === "narasi" || type === "narrative") {
          return (
            <div
              key={idx}
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="my-5 px-5 py-4 rounded-2xl border text-center italic text-sm leading-relaxed"
            >
              {text}
            </div>
          );
        }

        // 3. STANDALONE IMAGE BLOCK
        if (type === "image") {
          return (
            <div
              key={idx}
              className="rounded-2xl overflow-hidden border my-3"
              style={{ borderColor: tokens.border }}
            >
              {imageUrl && (
                <img
                  src={imageUrl}
                  alt={text || "AU Image"}
                  className="w-full object-contain max-h-[600px]"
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

        // 4. CHAT BUBBLE BLOCK (DEFAULT)
        const isRight =
          Boolean(raw.is_me) ||
          Boolean(raw.is_right) ||
          raw.align === "right" ||
          (characters[0] &&
            sender.toLowerCase() === (characters[0].name || "").toLowerCase());

        return (
          <div
            key={idx}
            className={`flex items-end gap-2.5 ${
              isRight ? "flex-row-reverse" : "flex-row"
            }`}
          >
            {avatar ? (
              <img
                src={avatar}
                alt={sender}
                className="w-8 h-8 rounded-full object-cover shrink-0"
              />
            ) : (
              <div
                style={{
                  backgroundColor: isRight ? tokens.accent : tokens.surfaceAlt,
                  color: isRight ? "#fff" : tokens.textPrimary,
                }}
                className="w-8 h-8 rounded-full flex items-center justify-center font-bold text-xs shrink-0"
              >
                {sender.charAt(0).toUpperCase()}
              </div>
            )}

            <div
              style={{
                backgroundColor: isRight ? tokens.accent : tokens.surface,
                color: isRight ? "#ffffff" : tokens.textPrimary,
                borderColor: isRight ? tokens.accent : tokens.border,
              }}
              className={`max-w-[78%] px-4 py-2.5 rounded-2xl border space-y-1 shadow-xs ${
                isRight ? "rounded-br-xs" : "rounded-bl-xs"
              }`}
            >
              {!isRight && (
                <div
                  style={{ color: tokens.accent }}
                  className="text-[11px] font-extrabold"
                >
                  {sender}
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
              <div className="text-[10px] opacity-70 text-right">{time}</div>
            </div>
          </div>
        );
      })}
    </div>
  );
}

