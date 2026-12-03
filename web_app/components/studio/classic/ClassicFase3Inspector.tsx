"use client";

import React, { useEffect, useRef, useState } from "react";
import { ArrowDown, ArrowUp, ImagePlus, Plus, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { apiUploadMedia } from "@/lib/api-client";
import { autoSplitNarrationText } from "@/lib/classic-autosplit";
import {
  CLASSIC_LIMITS,
  rewriteMediaForSameOriginCapture,
} from "@/lib/classic-render-engine";
import {
  makeClassicUid,
  type ClassicCastMember,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "@/lib/classic-studio-logic";
import {
  CLASSIC_WALLPAPER_PRESETS,
  extractCallDoc,
  extractLockscreenDoc,
  extractNarrationDoc,
  reorderLockscreenNotification,
  upsertLockscreenNotification,
  type ClassicLockscreenNotif,
} from "@/lib/classic-fase3-logic";

export interface ClassicFase3InspectorProps {
  panel: ClassicPanelRecord;
  cast: ClassicCastMember[];
  onPatchDoc: (patch: Partial<ClassicPanelDocJson>) => void;
  autoSplitEnabled?: boolean;
  onAutoSplitNarration?: (
    pages: string[],
    cursorPageIndex: number,
    cursorOffsetInPage: number,
  ) => void;
  pendingCursorOffset?: number | null;
  onClearPendingCursor?: () => void;
}

export const ClassicFase3Inspector: React.FC<ClassicFase3InspectorProps> = ({
  panel,
  cast,
  onPatchDoc,
  autoSplitEnabled = true,
  onAutoSplitNarration,
  pendingCursorOffset,
  onClearPendingCursor,
}) => {
  const narrationRef = useRef<HTMLTextAreaElement | null>(null);
  const splitTimerRef = useRef<number | null>(null);
  const lastCursorRef = useRef<number>(0);

  useEffect(() => {
    return () => {
      if (splitTimerRef.current) window.clearTimeout(splitTimerRef.current);
    };
  }, []);

  useEffect(() => {
    if (
      panel.mode === "narration" &&
      typeof pendingCursorOffset === "number" &&
      narrationRef.current
    ) {
      const el = narrationRef.current;
      const pos = Math.max(0, Math.min(el.value.length, pendingCursorOffset));
      el.focus();
      el.setSelectionRange(pos, pos);
      onClearPendingCursor?.();
    }
  }, [panel.client_uid, panel.mode, pendingCursorOffset, onClearPendingCursor]);
  const [notifSenderId, setNotifSenderId] = useState(
    cast[0]?.char_key || "c_lead",
  );
  const resolvedNotifSenderId = cast.some((c) => c.char_key === notifSenderId)
    ? notifSenderId
    : cast[0]?.char_key || "c_lead";
  const [notifApp, setNotifApp] =
    useState<ClassicLockscreenNotif["app"]>("imessage");
  const [notifText, setNotifText] = useState("");
  const [notifTime, setNotifTime] = useState("Baru saja");

  const handleUploadImageField = async (
    file: File | undefined,
    field: "backgroundImage" | "wallpaperUrl" | "photoAppend",
  ) => {
    if (!file) return;
    const res = await apiUploadMedia(file, "page");
    if (!res.success || !res.data?.url) {
      toast.error(res.message || "Gagal mengunggah gambar.");
      return;
    }
    const safe = rewriteMediaForSameOriginCapture(res.data.url);
    if (!safe) return;
    if (field === "photoAppend") {
      const nar = extractNarrationDoc(panel.doc_json);
      if (nar.photos.length >= CLASSIC_LIMITS.maxPhotosPerPanel) {
        toast.error("Maksimal 6 foto.");
        return;
      }
      onPatchDoc({ photos: [...nar.photos, safe] });
    } else {
      onPatchDoc({ [field]: safe });
    }
  };

  if (panel.mode === "narration") {
    const nar = extractNarrationDoc(panel.doc_json);
    return (
      <section className="space-y-3 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
        <span className="text-xs font-semibold text-slate-300">
          Kartu Narasi & Kertas ({panel.skin})
        </span>
        <input
          value={nar.sceneHeader}
          onChange={(e) => onPatchDoc({ sceneHeader: e.target.value })}
          placeholder="Header adegan (mis. BAGIAN 04 · STASIUN)"
          className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-1.5 text-xs text-white"
        />
        <textarea
          ref={narrationRef}
          rows={6}
          value={nar.text}
          onChange={(e) => {
            const val = e.target.value;
            lastCursorRef.current = e.target.selectionStart ?? val.length;
            onPatchDoc({ paragraphs: val });
            if (splitTimerRef.current) {
              window.clearTimeout(splitTimerRef.current);
              splitTimerRef.current = null;
            }
            if (autoSplitEnabled && onAutoSplitNarration) {
              splitTimerRef.current = window.setTimeout(() => {
                const res = autoSplitNarrationText(val, {
                  aspectRatio: panel.aspect_ratio,
                  cursorOffset: lastCursorRef.current,
                });
                if (res.pages.length > 1) {
                  onAutoSplitNarration(
                    res.pages,
                    res.cursorPageIndex,
                    res.cursorOffsetInPage,
                  );
                }
              }, 1500);
            }
          }}
          placeholder="Tulis narasi POV atau catatan kertas... (otomatis lanjut ke slide berikutnya bila panjang)"
          className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-xs text-white"
        />
        <div className="grid grid-cols-3 gap-2">
          <select
            value={nar.fontStyle}
            onChange={(e) => onPatchDoc({ fontStyle: e.target.value })}
            className="rounded-xl border border-white/10 bg-[#151822] px-2 py-1.5 text-xs text-white"
          >
            <option value="sans">Font Sans</option>
            <option value="serif">Novel Serif</option>
            <option value="mono">Typewriter</option>
          </select>
          <select
            value={nar.fontSizeTier}
            onChange={(e) => onPatchDoc({ fontSize: e.target.value })}
            className="rounded-xl border border-white/10 bg-[#151822] px-2 py-1.5 text-xs text-white"
          >
            <option value="sm">Ukuran S</option>
            <option value="md">Ukuran M</option>
            <option value="lg">Ukuran L</option>
            <option value="xl">Ukuran XL</option>
          </select>
          <select
            value={nar.textAlign}
            onChange={(e) => onPatchDoc({ textAlign: e.target.value })}
            className="rounded-xl border border-white/10 bg-[#151822] px-2 py-1.5 text-xs text-white"
          >
            <option value="left">Rata Kiri</option>
            <option value="center">Tengah</option>
            <option value="right">Rata Kanan</option>
          </select>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <select
            value={nar.highlightColor}
            onChange={(e) => onPatchDoc({ highlightColor: e.target.value })}
            className="rounded-xl border border-white/10 bg-[#151822] px-2.5 py-1.5 text-xs text-white"
          >
            <option value="none">Tanpa Stabilo</option>
            <option value="yellow">Stabilo Kuning</option>
            <option value="pink">Stabilo Pink</option>
            <option value="green">Stabilo Hijau</option>
            <option value="blue">Stabilo Biru</option>
          </select>
          <label className="flex items-center gap-1 text-xs text-slate-300">
            <input
              type="checkbox"
              checked={nar.bold}
              onChange={(e) => onPatchDoc({ bold: e.target.checked })}
            />
            Bold
          </label>
          <label className="flex items-center gap-1 text-xs text-slate-300">
            <input
              type="checkbox"
              checked={nar.italic}
              onChange={(e) => onPatchDoc({ italic: e.target.checked })}
            />
            Italic
          </label>
          <label className="ml-auto inline-flex cursor-pointer items-center gap-1 rounded-xl border border-white/10 px-2.5 py-1.5 text-xs hover:bg-white/5">
            <ImagePlus className="h-3.5 w-3.5" />
            {panel.skin === "creative_bg" ? "Background" : "Foto"}
            <input
              type="file"
              accept="image/*"
              className="hidden"
              onChange={(e) =>
                handleUploadImageField(
                  e.target.files?.[0],
                  panel.skin === "creative_bg"
                    ? "backgroundImage"
                    : "photoAppend",
                )
              }
            />
          </label>
        </div>
      </section>
    );
  }

  if (panel.mode === "lockscreen") {
    const lock = extractLockscreenDoc(panel.doc_json);
    return (
      <div className="space-y-4">
        <section className="space-y-3 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
          <span className="text-xs font-semibold text-slate-300">
            Lockscreen iOS & Music Player
          </span>
          <div className="grid grid-cols-2 gap-2">
            <input
              value={lock.lockTime}
              onChange={(e) => onPatchDoc({ lockTime: e.target.value })}
              placeholder="09:41"
              className="rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
            />
            <input
              value={lock.lockDate}
              onChange={(e) => onPatchDoc({ lockDate: e.target.value })}
              placeholder="Sabtu, 9 November"
              className="rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
            />
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <select
              value={lock.wallpaperPreset}
              onChange={(e) => onPatchDoc({ wallpaperPreset: e.target.value })}
              className="flex-1 rounded-xl border border-white/10 bg-[#151822] px-2.5 py-1.5 text-xs text-white"
            >
              {Object.keys(CLASSIC_WALLPAPER_PRESETS).map((k) => (
                <option key={k} value={k}>
                  Wallpaper: {k}
                </option>
              ))}
            </select>
            <label className="inline-flex cursor-pointer items-center gap-1 rounded-xl border border-white/10 px-2.5 py-1.5 text-xs hover:bg-white/5">
              <ImagePlus className="h-3.5 w-3.5" /> Foto Wallpaper
              <input
                type="file"
                accept="image/*"
                className="hidden"
                onChange={(e) =>
                  handleUploadImageField(e.target.files?.[0], "wallpaperUrl")
                }
              />
            </label>
          </div>
          <div className="flex items-center gap-4 text-xs text-slate-300">
            <label className="flex items-center gap-1.5">
              <input
                type="checkbox"
                checked={lock.showDynamicIsland}
                onChange={(e) =>
                  onPatchDoc({ showDynamicIsland: e.target.checked })
                }
              />
              Dynamic Island
            </label>
            <label className="flex items-center gap-1.5">
              <input
                type="checkbox"
                checked={lock.musicPlayer.enabled}
                onChange={(e) =>
                  onPatchDoc({
                    musicPlayer: {
                      ...lock.musicPlayer,
                      enabled: e.target.checked,
                    },
                  })
                }
              />
              Widget Lagu
            </label>
          </div>
          {lock.musicPlayer.enabled ? (
            <div className="grid grid-cols-2 gap-2">
              <input
                value={lock.musicPlayer.title}
                onChange={(e) =>
                  onPatchDoc({
                    musicPlayer: { ...lock.musicPlayer, title: e.target.value },
                  })
                }
                placeholder="Judul Lagu"
                className="rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
              />
              <input
                value={lock.musicPlayer.artist}
                onChange={(e) =>
                  onPatchDoc({
                    musicPlayer: {
                      ...lock.musicPlayer,
                      artist: e.target.value,
                    },
                  })
                }
                placeholder="Nama Artis"
                className="rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
              />
            </div>
          ) : null}
        </section>

        <section className="space-y-2.5 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
          <span className="text-xs font-semibold text-slate-300">
            Tumpukan Notifikasi ({lock.notifications.length}/8)
          </span>
          {lock.notifications.map((n, idx) => (
            <div
              key={n.id}
              className="flex items-center justify-between gap-2 rounded-xl border border-white/10 bg-black/25 px-2.5 py-1.5 text-xs"
            >
              <span className="truncate text-slate-200">
                [{n.app}] {n.text}
              </span>
              <div className="flex items-center gap-1">
                <button
                  type="button"
                  onClick={() =>
                    onPatchDoc({
                      notifications: reorderLockscreenNotification(
                        panel.doc_json,
                        idx,
                        Math.max(0, idx - 1),
                      ).notifications,
                    })
                  }
                  className="rounded p-1 hover:bg-white/10"
                >
                  <ArrowUp className="h-3 w-3" />
                </button>
                <button
                  type="button"
                  onClick={() =>
                    onPatchDoc({
                      notifications: reorderLockscreenNotification(
                        panel.doc_json,
                        idx,
                        Math.min(lock.notifications.length - 1, idx + 1),
                      ).notifications,
                    })
                  }
                  className="rounded p-1 hover:bg-white/10"
                >
                  <ArrowDown className="h-3 w-3" />
                </button>
                <button
                  type="button"
                  onClick={() =>
                    onPatchDoc({
                      notifications: lock.notifications.filter(
                        (x) => x.id !== n.id,
                      ),
                    })
                  }
                  className="rounded p-1 text-rose-400 hover:bg-rose-500/20"
                >
                  <Trash2 className="h-3 w-3" />
                </button>
              </div>
            </div>
          ))}
          <form
            onSubmit={(e) => {
              e.preventDefault();
              if (!notifText.trim()) return;
              const next = upsertLockscreenNotification(panel.doc_json, {
                id: makeClassicUid("notif"),
                app: notifApp,
                senderId: resolvedNotifSenderId,
                text: notifText.trim(),
                time: notifTime.trim() || "Baru saja",
              });
              onPatchDoc({ notifications: next.notifications });
              setNotifText("");
            }}
            className="space-y-2 pt-1"
          >
            <div className="grid grid-cols-3 gap-2">
              <select
                value={notifApp}
                onChange={(e) =>
                  setNotifApp(e.target.value as ClassicLockscreenNotif["app"])
                }
                className="rounded-xl border border-white/10 bg-[#151822] px-2 py-1.5 text-xs text-white"
              >
                <option value="imessage">iMessage</option>
                <option value="whatsapp">WhatsApp</option>
                <option value="instagram">Instagram</option>
                <option value="x">X</option>
                <option value="tiktok">TikTok</option>
              </select>
              <select
                value={resolvedNotifSenderId}
                onChange={(e) => setNotifSenderId(e.target.value)}
                className="rounded-xl border border-white/10 bg-[#151822] px-2 py-1.5 text-xs text-white"
              >
                {cast.map((c) => (
                  <option key={c.char_key} value={c.char_key}>
                    {c.display_name}
                  </option>
                ))}
              </select>
              <input
                value={notifTime}
                onChange={(e) => setNotifTime(e.target.value)}
                placeholder="Baru saja"
                className="rounded-xl border border-white/10 bg-black/30 px-2 py-1.5 text-xs text-white"
              />
            </div>
            <div className="flex gap-2">
              <input
                value={notifText}
                onChange={(e) => setNotifText(e.target.value)}
                placeholder="Isi notifikasi..."
                className="flex-1 rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
              />
              <button
                type="submit"
                className="inline-flex items-center gap-1 rounded-xl bg-indigo-500 px-3 py-1.5 text-xs font-semibold text-white"
              >
                <Plus className="h-3.5 w-3.5" /> Tambah
              </button>
            </div>
          </form>
        </section>
      </div>
    );
  }

  // Call Mode Inspector
  const call = extractCallDoc(panel.doc_json);
  return (
    <section className="space-y-3 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
      <span className="text-xs font-semibold text-slate-300">
        Layar Panggilan ({panel.skin})
      </span>
      <div className="grid grid-cols-2 gap-2">
        <input
          value={call.callStatus}
          onChange={(e) => onPatchDoc({ callStatus: e.target.value })}
          placeholder="Memanggil... / Terhubung"
          className="rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
        />
        <input
          value={call.callDuration}
          onChange={(e) => onPatchDoc({ callDuration: e.target.value })}
          placeholder="04:12"
          className="rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
        />
      </div>
      {panel.skin === "discord_call" ? (
        <input
          value={call.channelName}
          onChange={(e) => onPatchDoc({ channelName: e.target.value })}
          placeholder="#voice-lounge"
          className="w-full rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
        />
      ) : null}
      <input
        value={call.caption}
        onChange={(e) => onPatchDoc({ caption: e.target.value })}
        placeholder="Dialog bisikan panggilan (opsional)..."
        className="w-full rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
      />
      <div className="space-y-1.5">
        <span className="text-[11px] text-slate-400">
          Peserta Panggilan (maks. 6 tokoh Cast):
        </span>
        <div className="flex flex-wrap gap-1.5">
          {cast.map((c) => {
            const active = call.participantKeys.includes(c.char_key);
            return (
              <button
                key={c.char_key}
                type="button"
                onClick={() => {
                  const nextKeys = active
                    ? call.participantKeys.filter((k) => k !== c.char_key)
                    : [...call.participantKeys, c.char_key].slice(0, 6);
                  onPatchDoc({
                    participantKeys: nextKeys,
                    contactId: nextKeys[0] || c.char_key,
                  });
                }}
                className={`rounded-full px-2.5 py-1 text-[11px] font-medium ${
                  active
                    ? "bg-emerald-500/25 border border-emerald-400 text-emerald-200"
                    : "border border-white/10 bg-black/30 text-slate-300"
                }`}
              >
                {c.display_name}
              </button>
            );
          })}
        </div>
      </div>
    </section>
  );
};
