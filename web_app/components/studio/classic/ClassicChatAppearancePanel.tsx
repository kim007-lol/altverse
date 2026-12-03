"use client";

import React from "react";
import { Crown, Lock, Upload } from "lucide-react";
import {
  CHAT_BUBBLE_COLOR_PRESETS,
  CHAT_WALLPAPER_OPTIONS,
  sanitizeHexColor,
  type ClassicAutoSplitCarryOver,
} from "@/lib/classic-autosplit";
import type { ClassicAspectRatio } from "@/lib/classic-render-engine";
import {
  normalizeClassicEmojiStyle,
  type ClassicEmojiStyle,
} from "@/lib/classic-emoji";
import { useLanguageStore } from "@/lib/language-store";
import {
  STATUS_BAR_PRESETS,
  type ClassicChatHeaderStyle,
  type ClassicChatWallpaperPreset,
  type ClassicPanelRecord,
} from "@/lib/classic-studio-logic";

export interface ClassicChatAppearancePanelProps {
  panel: ClassicPanelRecord;
  aspectRatio: ClassicAspectRatio;
  isAuthorPro: boolean;
  watermarkText: string;
  autoSplitEnabled: boolean;
  carryOverMode: ClassicAutoSplitCarryOver;
  defaultWaWallpaperUrl?: string;
  defaultEmojiStyle?: ClassicEmojiStyle;
  onChangeSkin: (skin: string) => void;
  onChangeTheme: (theme: "light" | "dark") => void;
  onChangeAspectRatio: (ratio: ClassicAspectRatio) => void;
  onPatchDoc: (patch: Record<string, unknown>) => void;
  onChangeEmojiStyle?: (style: ClassicEmojiStyle) => void;
  onChangeWatermarkText: (text: string) => void;
  onToggleAutoSplit: (enabled: boolean) => void;
  onChangeCarryOver: (mode: ClassicAutoSplitCarryOver) => void;
  onUploadWallpaper: (file: File) => Promise<void> | void;
  onUploadDefaultWaWallpaper?: (file: File) => Promise<void> | void;
  onClearDefaultWaWallpaper?: () => void;
}

const PRIMARY_CHAT_APPS = [
  { id: "whatsapp", label: "WhatsApp" },
  { id: "imessage_glass", label: "iMessage" },
  { id: "ig_dm", label: "DM IG" },
] as const;

const OTHER_CHAT_APPS = [
  { id: "bumble_chat", label: "Bumble" },
  { id: "x_dm", label: "X DM" },
  { id: "line", label: "LINE" },
  { id: "telegram", label: "Telegram" },
  { id: "messenger", label: "Messenger" },
  { id: "tiktok_dm", label: "TikTok DM" },
  { id: "discord", label: "Discord" },
  { id: "kakao", label: "KakaoTalk" },
] as const;

const WALLPAPER_LABEL_EN: Record<string, string> = {
  default_wa: "Default WA",
  solid: "Solid",
  gradient: "Gradient",
  sunset: "Sunset",
  custom: "Own photo",
};

const BUBBLE_COLOR_LABEL_EN: Record<string, string> = {
  hijau: "Green",
  abu: "Gray",
  putih: "White",
  biru: "Blue",
  langit: "Sky",
  navy: "Navy",
  ungu: "Purple",
  lavender: "Lavender",
  pink: "Pink",
  magenta: "Magenta",
  merah: "Red",
  oranye: "Orange",
  senja: "Sunset",
  kuning: "Yellow",
  mint: "Mint",
  tosca: "Teal",
  coklat: "Brown",
  hitam: "Black",
};

export const ClassicChatAppearancePanel: React.FC<
  ClassicChatAppearancePanelProps
> = ({
  panel,
  aspectRatio,
  isAuthorPro,
  watermarkText,
  autoSplitEnabled,
  carryOverMode,
  defaultWaWallpaperUrl = "",
  defaultEmojiStyle = "native",
  onChangeSkin,
  onChangeTheme,
  onChangeAspectRatio,
  onPatchDoc,
  onChangeEmojiStyle,
  onChangeWatermarkText,
  onToggleAutoSplit,
  onChangeCarryOver,
  onUploadWallpaper,
  onUploadDefaultWaWallpaper,
  onClearDefaultWaWallpaper,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);
  const isChat = panel.mode === "chat";
  const currentHeader: ClassicChatHeaderStyle =
    panel.doc_json.headerStyle === "classic" ||
    panel.doc_json.headerStyle === "glass"
      ? panel.doc_json.headerStyle
      : panel.skin === "imessage_glass" || panel.skin === "whatsapp"
        ? "glass"
        : "classic";
  const currentWallpaper: ClassicChatWallpaperPreset =
    panel.doc_json.wallpaperPreset === "default_wa" ||
    panel.doc_json.wallpaperPreset === "solid" ||
    panel.doc_json.wallpaperPreset === "gradient" ||
    panel.doc_json.wallpaperPreset === "sunset" ||
    panel.doc_json.wallpaperPreset === "custom"
      ? panel.doc_json.wallpaperPreset
      : panel.doc_json.wallpaperUrl
        ? "custom"
        : panel.skin === "whatsapp"
          ? "default_wa"
          : "solid";
  const currentBubbleHex = sanitizeHexColor(panel.doc_json.meBubbleColor);
  const currentEmojiStyle = normalizeClassicEmojiStyle(
    panel.doc_json.emojiStyle ?? defaultEmojiStyle,
  );
  const hideWatermark = panel.doc_json.showWatermark === false;

  return (
    <div className="space-y-4 rounded-2xl border border-white/10 bg-[#141720] p-4">
      <h3 className="text-base font-bold text-white">
        {isId ? (
          <>Tampilan {isChat ? "Chat" : "Slide"}</>
        ) : (
          <>{isChat ? "Chat" : "Slide"} Appearance</>
        )}
      </h3>

      {isChat ? (
        <>
          {/* Aplikasi */}
          <div className="space-y-1.5">
            <span className="text-[11px] font-medium text-slate-400">
              {tr("App", "Aplikasi")}
            </span>
            <div className="inline-flex flex-wrap rounded-xl border border-white/10 bg-black/35 p-1">
              {PRIMARY_CHAT_APPS.map((app) => {
                const active =
                  panel.skin === app.id ||
                  (app.id === "imessage_glass" && panel.skin === "imessage");
                return (
                  <button
                    key={app.id}
                    type="button"
                    onClick={() => onChangeSkin(app.id)}
                    className={`rounded-lg px-3 py-1.5 text-xs font-semibold transition ${
                      active
                        ? "bg-white text-slate-950 shadow-sm"
                        : "text-slate-300 hover:text-white"
                    }`}
                  >
                    {app.label}
                  </button>
                );
              })}
            </div>
            <div className="flex flex-wrap gap-1.5 pt-1">
              {OTHER_CHAT_APPS.map((app) => (
                <button
                  key={app.id}
                  type="button"
                  onClick={() => onChangeSkin(app.id)}
                  className={`rounded-full border px-2.5 py-0.5 text-[11px] font-medium transition ${
                    panel.skin === app.id
                      ? "border-amber-400 bg-amber-500/20 text-amber-100"
                      : "border-white/10 bg-black/25 text-slate-400 hover:text-white"
                  }`}
                >
                  {app.label}
                </button>
              ))}
            </div>
          </div>

          {/* Mode Terang / Gelap */}
          <div className="space-y-1.5">
            <span className="text-[11px] font-medium text-slate-400">Mode</span>
            <div className="inline-flex rounded-xl border border-white/10 bg-black/35 p-1">
              {(
                [
                  { id: "light", label: tr("Light", "Terang") },
                  { id: "dark", label: tr("Dark", "Gelap") },
                ] as const
              ).map((m) => (
                <button
                  key={m.id}
                  type="button"
                  onClick={() => onChangeTheme(m.id)}
                  className={`rounded-lg px-4 py-1.5 text-xs font-semibold transition ${
                    panel.theme === m.id
                      ? "bg-white text-slate-950 shadow-sm"
                      : "text-slate-300 hover:text-white"
                  }`}
                >
                  {m.label}
                </button>
              ))}
            </div>
          </div>

          {/* Gaya header */}
          <div className="space-y-1.5">
            <span className="text-[11px] font-medium text-slate-400">
              {tr("Header style", "Gaya header")}
            </span>
            <div className="inline-flex rounded-xl border border-white/10 bg-black/35 p-1">
              {(
                [
                  { id: "glass", label: tr("iOS 26 (glass)", "iOS 26 (kaca)") },
                  { id: "classic", label: tr("Classic", "Klasik") },
                ] as const
              ).map((h) => (
                <button
                  key={h.id}
                  type="button"
                  onClick={() => onPatchDoc({ headerStyle: h.id })}
                  className={`rounded-lg px-3.5 py-1.5 text-xs font-semibold transition ${
                    currentHeader === h.id
                      ? "bg-white text-slate-950 shadow-sm"
                      : "text-slate-300 hover:text-white"
                  }`}
                >
                  {h.label}
                </button>
              ))}
            </div>
          </div>

          {/* Wallpaper */}
          <div className="space-y-1.5">
            <span className="text-[11px] font-medium text-slate-400">
              Wallpaper
            </span>
            <div className="flex flex-wrap gap-1.5 rounded-xl border border-white/10 bg-black/30 p-1.5">
              {CHAT_WALLPAPER_OPTIONS.map((wp) => {
                const label = isId ? wp.label : WALLPAPER_LABEL_EN[wp.id] || wp.label;
                if (wp.id === "custom") {
                  return (
                    <label
                      key={wp.id}
                      className={`inline-flex cursor-pointer items-center gap-1 rounded-lg px-3 py-1.5 text-xs font-semibold transition ${
                        currentWallpaper === "custom"
                          ? "bg-white text-slate-950 shadow-sm"
                          : "text-slate-300 hover:text-white"
                      }`}
                    >
                      <Upload className="h-3 w-3" />
                      {label}
                      <input
                        type="file"
                        accept="image/*"
                        className="hidden"
                        onChange={(e) => {
                          const f = e.target.files?.[0];
                          e.target.value = "";
                          if (f) void onUploadWallpaper(f);
                        }}
                      />
                    </label>
                  );
                }
                return (
                  <button
                    key={wp.id}
                    type="button"
                    onClick={() =>
                      onPatchDoc({ wallpaperPreset: wp.id, wallpaperUrl: "" })
                    }
                    className={`rounded-lg px-3 py-1.5 text-xs font-semibold transition ${
                      currentWallpaper === wp.id
                        ? "bg-white text-slate-950 shadow-sm"
                        : "text-slate-300 hover:text-white"
                    }`}
                  >
                    {label}
                  </button>
                );
              })}
            </div>
            {panel.skin === "whatsapp" && onUploadDefaultWaWallpaper ? (
              <div className="mt-2 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-white/10 bg-[#0D0F14] px-3 py-2 text-[11px]">
                <span className="text-slate-300">
                  {defaultWaWallpaperUrl
                    ? tr(
                        "Default WA wallpaper is active for all WA slides.",
                        "Wallpaper bawaan WA aktif untuk semua slide WA.",
                      )
                    : tr(
                        "Set a default wallpaper for all WhatsApp slides:",
                        "Pasang wallpaper bawaan untuk semua slide WA:",
                      )}
                </span>
                <div className="flex items-center gap-1.5">
                  <label className="inline-flex min-h-[36px] cursor-pointer items-center gap-1 rounded-lg border border-amber-500/40 bg-amber-500/15 px-2.5 text-[11px] font-semibold text-amber-200 hover:bg-amber-500/25">
                    <Upload className="h-3 w-3" />
                    {defaultWaWallpaperUrl
                      ? tr("Replace", "Ganti")
                      : tr("Upload Default WA", "Unggah Bawaan WA")}
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) => {
                        const f = e.target.files?.[0];
                        e.target.value = "";
                        if (f) void onUploadDefaultWaWallpaper(f);
                      }}
                    />
                  </label>
                  {defaultWaWallpaperUrl && onClearDefaultWaWallpaper ? (
                    <button
                      type="button"
                      onClick={onClearDefaultWaWallpaper}
                      className="min-h-[36px] rounded-lg border border-rose-500/35 bg-rose-500/10 px-2.5 text-[11px] font-semibold text-rose-300 hover:bg-rose-500/20"
                    >
                      {tr("Clear", "Hapus")}
                    </button>
                  ) : null}
                </div>
              </div>
            ) : null}
          </div>

          {/* Warna bubble aku */}
          <div className="space-y-2">
            <div className="flex items-center justify-between">
              <span className="text-[11px] font-medium text-slate-400">
                {tr("My bubble color", "Warna bubble aku")}
              </span>
              {currentBubbleHex ? (
                <button
                  type="button"
                  onClick={() => onPatchDoc({ meBubbleColor: "" })}
                  className="text-[11px] text-amber-300 hover:underline"
                >
                  {tr("Reset default", "Reset bawaan")}
                </button>
              ) : null}
            </div>
            <div className="flex flex-wrap gap-1.5">
              {CHAT_BUBBLE_COLOR_PRESETS.map((preset) => {
                const active =
                  currentBubbleHex?.toUpperCase() === preset.hex.toUpperCase();
                return (
                  <button
                    key={preset.id}
                    type="button"
                    onClick={() => onPatchDoc({ meBubbleColor: preset.hex })}
                    className={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11px] font-semibold transition ${
                      active
                        ? "border-amber-400 bg-amber-600 text-white"
                        : "border-white/10 bg-white/[0.05] text-slate-200 hover:bg-white/10"
                    }`}
                  >
                    <span
                      style={{ backgroundColor: preset.swatchBg }}
                      className="h-3.5 w-3.5 rounded-full border border-black/15"
                    />
                    {isId ? preset.label : BUBBLE_COLOR_LABEL_EN[preset.id] || preset.label}
                  </button>
                );
              })}
            </div>
            <label className="inline-flex items-center gap-2 pt-1 text-[11px] text-slate-300">
              {tr("Custom color:", "Warna sendiri:")}
              <input
                type="color"
                value={currentBubbleHex || "#D9FDD3"}
                onChange={(e) => onPatchDoc({ meBubbleColor: e.target.value })}
                className="h-7 w-10 cursor-pointer rounded-lg border border-white/15 bg-transparent"
              />
            </label>
          </div>
        </>
      ) : (
        <div className="space-y-1.5">
          <span className="text-[11px] font-medium text-slate-400">Mode</span>
          <div className="inline-flex rounded-xl border border-white/10 bg-black/35 p-1">
            {(
              [
                { id: "light", label: tr("Light", "Terang") },
                { id: "dark", label: tr("Dark", "Gelap") },
              ] as const
            ).map((m) => (
              <button
                key={m.id}
                type="button"
                onClick={() => onChangeTheme(m.id)}
                className={`rounded-lg px-4 py-1.5 text-xs font-semibold transition ${
                  panel.theme === m.id
                    ? "bg-white text-slate-950 shadow-sm"
                    : "text-slate-300 hover:text-white"
                }`}
              >
                {m.label}
              </button>
            ))}
          </div>
        </div>
      )}

      {/* Gaya Emoji (Bawaan Perangkat vs Gaya iOS) */}
      <div className="space-y-1.5 border-t border-white/10 pt-3">
        <span className="text-[11px] font-medium text-slate-400">
          {tr("Emoji Style", "Gaya Emoji")}
        </span>
        <div className="inline-flex rounded-xl border border-white/10 bg-[#0D0F14] p-1">
          {(
            [
              { id: "native", label: tr("Device Default", "Bawaan Perangkat") },
              { id: "ios", label: tr("iOS Style", "Gaya iOS") },
            ] as { id: ClassicEmojiStyle; label: string }[]
          ).map((opt) => (
            <button
              key={opt.id}
              type="button"
              onClick={() => {
                if (onChangeEmojiStyle) {
                  onChangeEmojiStyle(opt.id);
                } else {
                  onPatchDoc({ emojiStyle: opt.id });
                }
              }}
              className={`min-h-[38px] rounded-lg px-3.5 py-1.5 text-xs font-semibold transition ${
                currentEmojiStyle === opt.id
                  ? "bg-amber-600 text-white shadow-sm"
                  : "text-slate-300 hover:text-white"
              }`}
            >
              {opt.label}
            </button>
          ))}
        </div>
      </div>

      {/* Rasio Slide & Status Bar */}
      <div className="grid grid-cols-1 gap-3 border-t border-white/10 pt-3 sm:grid-cols-2">
        <div className="space-y-1.5">
          <span className="text-[11px] font-medium text-slate-400">
            {tr("Episode Aspect Ratio", "Rasio Episode")}
          </span>
          <div className="flex flex-wrap gap-1.5">
            {(["4:5", "9:16", "3:4", "1:1"] as ClassicAspectRatio[]).map(
              (r) => (
                <button
                  key={r}
                  type="button"
                  onClick={() => onChangeAspectRatio(r)}
                  className={`rounded-lg border px-2.5 py-1 text-xs font-semibold ${
                    aspectRatio === r
                      ? "border-amber-400 bg-amber-500/20 text-amber-100"
                      : "border-white/10 bg-black/30 text-slate-300"
                  }`}
                >
                  {r}
                </button>
              ),
            )}
          </div>
        </div>

        <div className="space-y-1.5">
          <span className="text-[11px] font-medium text-slate-400">
            {tr("Status Bar Preset", "Preset Status Bar")}
          </span>
          <div className="flex flex-wrap gap-1.5">
            {(
              [
                ["pagi_0941", "09:41"],
                ["malam_2115", "21:15"],
                ["tengah_malam_2359", "23:59"],
                ["lowbat_07", tr("Low 7%", "Lowbat 7%")],
              ] as const
            ).map(([key, label]) => (
              <button
                key={key}
                type="button"
                onClick={() =>
                  onPatchDoc({ statusBar: { ...STATUS_BAR_PRESETS[key] } })
                }
                className="rounded-lg border border-white/10 bg-black/30 px-2.5 py-1 text-[11px] text-slate-200 hover:bg-white/10"
              >
                {label}
              </button>
            ))}
          </div>
        </div>
      </div>

      {/* Auto-Split & Carry-Over */}
      <div className="space-y-2 border-t border-white/10 pt-3">
        <label className="flex items-center justify-between gap-2 text-xs text-slate-200">
          <span className="font-semibold">
            {tr("Auto-Split when chat / narration exceeds 1 slide", "Auto-Split saat chat / narasi melebihi 1 slide")}
          </span>
          <input
            type="checkbox"
            checked={autoSplitEnabled}
            onChange={(e) => onToggleAutoSplit(e.target.checked)}
            className="h-4 w-4 accent-amber-500"
          />
        </label>
        {autoSplitEnabled ? (
          <div className="space-y-1">
            <span className="text-[11px] text-slate-400">
              {tr("Context at top of continuation chat slide:", "Konteks di atas slide lanjutan chat:")}
            </span>
            <div className="flex flex-wrap gap-1.5">
              {(
                [
                  { id: "repeat_last", label: tr("Repeat 1-2 bubbles", "Ulang 1-2 bubble") },
                  { id: "divider", label: tr("Thin divider", "Pemisah tipis") },
                  { id: "none", label: tr("No repeat", "Tanpa ulang") },
                ] as const
              ).map((opt) => (
                <button
                  key={opt.id}
                  type="button"
                  onClick={() => onChangeCarryOver(opt.id)}
                  className={`rounded-lg border px-2.5 py-1 text-[11px] font-medium transition ${
                    carryOverMode === opt.id
                      ? "border-amber-400 bg-amber-500/20 text-amber-100"
                      : "border-white/10 bg-black/30 text-slate-300 hover:bg-white/10"
                  }`}
                >
                  {opt.label}
                </button>
              ))}
            </div>
          </div>
        ) : null}
      </div>

      {/* Author Pro Watermark Control */}
      <div className="space-y-2 border-t border-white/10 pt-3">
        <div className="flex items-center justify-between gap-2">
          <span className="inline-flex items-center gap-1.5 text-xs font-semibold text-slate-200">
            <Crown className="h-3.5 w-3.5 text-amber-400" />
            {tr("Slide Watermark", "Watermark Slide")}
          </span>
          {isAuthorPro ? (
            <label className="inline-flex items-center gap-1.5 text-[11px] font-semibold text-amber-200">
              <input
                type="checkbox"
                checked={hideWatermark}
                onChange={(e) =>
                  onPatchDoc({ showWatermark: !e.target.checked })
                }
                className="h-3.5 w-3.5 accent-amber-500"
              />
              {tr("Hide watermark (Pro)", "Sembunyikan watermark (Pro)")}
            </label>
          ) : (
            <span className="inline-flex items-center gap-1 rounded-full border border-amber-400/35 bg-amber-500/10 px-2 py-0.5 text-[10px] font-semibold text-amber-200">
              <Lock className="h-2.5 w-2.5" />
              {tr("Author Pro: No WM", "Author Pro: Tanpa WM")}
            </span>
          )}
        </div>
        {!hideWatermark ? (
          <input
            value={watermarkText}
            onChange={(e) => onChangeWatermarkText(e.target.value)}
            placeholder={tr("AltVerse · Fiction Story", "Altverse · Cerita Fiksi")}
            className="w-full rounded-xl border border-white/10 bg-black/35 px-3 py-1.5 text-xs text-white outline-none focus:border-amber-400"
          />
        ) : (
          <p className="text-[11px] text-emerald-300">
            {tr("Watermark is hidden for this slide (Author Pro benefit active).", "Watermark disembunyikan untuk slide ini (benefit Author Pro aktif).")}
          </p>
        )}
      </div>
    </div>
  );
};
