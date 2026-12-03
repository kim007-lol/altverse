"use client";

import React, { useState } from "react";
import { Plus, Trash2, Upload } from "lucide-react";
import { apiUploadMedia } from "@/lib/api-client";
import {
  makeClassicUid,
  type ClassicCastMember,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "@/lib/classic-studio-logic";
import {
  CLASSIC_FASE6_LIMITS,
  CLASSIC_FASE6_SKINS,
  CLASSIC_STORY_BG_PRESETS,
  defaultModeForFase6Skin,
  extractCorpoDoc,
  extractInboxDoc,
  extractLiveDoc,
  extractProfileDoc,
  extractStoryDoc,
  extractStoryNotesDoc,
  normalizeFase6Skin,
  sanitizeFase6MediaUrl,
  type ClassicFase6Mode,
} from "@/lib/classic-fase6-logic";
import { useLanguageStore } from "@/lib/language-store";

export interface ClassicFase6InspectorProps {
  panel: ClassicPanelRecord;
  cast: ClassicCastMember[];
  onPatchDoc: (patch: Partial<ClassicPanelDocJson>) => void;
  onChangeSkin?: (nextSkin: string) => void;
}

export const ClassicFase6Inspector: React.FC<ClassicFase6InspectorProps> = ({
  panel,
  cast,
  onPatchDoc,
  onChangeSkin,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);
  const [uploadingKey, setUploadingKey] = useState<string | null>(null);
  const mode = (defaultModeForFase6Skin(panel.skin) ||
    panel.mode ||
    "profile") as ClassicFase6Mode;
  const skin = normalizeFase6Skin(panel.skin, mode);
  const skinsForMode = CLASSIC_FASE6_SKINS.filter((s) => s.mode === mode);
  const doc = panel.doc_json || {};

  const uploadFieldImage = async (fieldKey: string, file?: File) => {
    if (!file) return;
    setUploadingKey(fieldKey);
    try {
      const res = await apiUploadMedia(file, "page");
      const uploadedUrl = res?.data?.url || res?.data?.public_url;
      if (uploadedUrl) {
        onPatchDoc({ [fieldKey]: sanitizeFase6MediaUrl(uploadedUrl) } as any);
      }
    } finally {
      setUploadingKey(null);
    }
  };

  const applyCastToPrimary = (charKey: string) => {
    const found = cast.find((c) => c.char_key === charKey);
    if (!found) return;
    const handle = `@${(found.handle || found.char_key).replace(/^@/, "")}`;
    const avatar = sanitizeFase6MediaUrl(found.avatar_url);
    if (mode === "profile" || mode === "story") {
      onPatchDoc({
        characterKey: found.char_key,
        displayName: found.display_name,
        handle,
        avatarUrl: avatar,
        verifiedTier: found.verified_tier || "none",
      } as any);
    } else if (mode === "live") {
      onPatchDoc({
        hostName: found.display_name,
        hostHandle: handle,
        hostAvatarUrl: avatar,
      } as any);
    } else if (mode === "story_notes") {
      onPatchDoc({
        targetName: found.display_name,
        targetAvatarUrl: avatar,
        headerHandle: handle.replace(/^@/, ""),
      } as any);
    }
  };

  return (
    <div className="space-y-4 text-xs">
      {/* Skin selector */}
      {mode === "story" ? (
        <div className="space-y-2">
          <label className="block font-semibold text-slate-200">
            {tr("Story Platform", "Platform Story")}
          </label>
          <div
            role="tablist"
            aria-label={tr("Story platform", "Platform story")}
            className="grid grid-cols-2 gap-1.5 rounded-xl border border-white/10 bg-[#0D0F14] p-1"
          >
            {(
              [
                { id: "ig_story", label: tr("Instagram Story", "Story Instagram") },
                { id: "wa_status", label: tr("WhatsApp Status", "Status WhatsApp") },
              ] as const
            ).map((opt) => {
              const active = skin === opt.id;
              return (
                <button
                  key={opt.id}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  onClick={() => onChangeSkin?.(opt.id)}
                  className={`min-h-[44px] rounded-lg px-2.5 text-center text-xs font-semibold transition ${
                    active
                      ? "bg-amber-600 text-white shadow-sm"
                      : "text-slate-300 hover:bg-white/5 hover:text-white"
                  }`}
                >
                  {opt.label}
                </button>
              );
            })}
          </div>
          <div className="grid grid-cols-2 gap-1.5">
            {skinsForMode
              .filter((s) => s.id !== "ig_story" && s.id !== "wa_status")
              .map((s) => (
                <button
                  key={s.id}
                  type="button"
                  onClick={() => onChangeSkin?.(s.id)}
                  className={`min-h-[44px] rounded-lg border px-2.5 py-2 text-left text-[11px] font-medium transition ${
                    skin === s.id
                      ? "border-amber-500/80 bg-amber-500/15 text-amber-200"
                      : "border-white/10 bg-[#1A1E2A] text-slate-300 hover:bg-white/5 hover:text-white"
                  }`}
                >
                  {s.label}
                </button>
              ))}
          </div>
        </div>
      ) : (
        <div className="space-y-1.5">
          <label className="block font-semibold text-slate-200">
            Skin {mode.replace("_", " ").toUpperCase()}
          </label>
          <div className="grid grid-cols-1 gap-1.5">
            {skinsForMode.map((s) => (
              <button
                key={s.id}
                type="button"
                onClick={() => onChangeSkin?.(s.id)}
                className={`min-h-[44px] rounded-lg border px-2.5 py-2 text-left font-medium transition ${
                  skin === s.id
                    ? "border-amber-500/80 bg-amber-500/15 text-amber-200"
                    : "border-white/10 bg-[#1A1E2A] text-slate-300 hover:bg-white/5 hover:text-white"
                }`}
              >
                {s.label}
              </button>
            ))}
          </div>
        </div>
      )}

      {/* Live Cast quick fill */}
      {cast.length > 0 &&
        (mode === "profile" ||
          mode === "story" ||
          mode === "live" ||
          mode === "story_notes") && (
          <div className="space-y-1">
            <label className="block font-semibold text-zinc-700 dark:text-zinc-300">
              Isi dari Cast Seri
            </label>
            <select
              className="w-full rounded-lg border border-zinc-200 bg-white px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
              defaultValue=""
              onChange={(e) => {
                if (e.target.value) applyCastToPrimary(e.target.value);
              }}
            >
              <option value="">Pilih tokoh...</option>
              {cast.map((c) => (
                <option key={c.char_key} value={c.char_key}>
                  {c.display_name} (@
                  {(c.handle || c.char_key).replace(/^@/, "")})
                </option>
              ))}
            </select>
          </div>
        )}

      {mode === "profile" &&
        (() => {
          const d = extractProfileDoc(doc);
          return (
            <div className="space-y-2.5">
              <input
                type="text"
                value={d.displayName}
                onChange={(e) =>
                  onPatchDoc({ displayName: e.target.value } as any)
                }
                placeholder="Nama Tampilan"
                className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
              />
              <input
                type="text"
                value={d.handle}
                onChange={(e) => onPatchDoc({ handle: e.target.value } as any)}
                placeholder="@handle"
                className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
              />
              <textarea
                rows={2}
                value={d.bio}
                onChange={(e) => onPatchDoc({ bio: e.target.value } as any)}
                placeholder="Bio profil"
                className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
              />
              <div className="grid grid-cols-3 gap-1.5">
                <input
                  type="text"
                  value={d.followingCount}
                  onChange={(e) =>
                    onPatchDoc({ followingCount: e.target.value } as any)
                  }
                  placeholder="Following"
                  className="rounded-lg border border-zinc-200 px-2 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
                />
                <input
                  type="text"
                  value={d.followersCount}
                  onChange={(e) =>
                    onPatchDoc({ followersCount: e.target.value } as any)
                  }
                  placeholder="Followers"
                  className="rounded-lg border border-zinc-200 px-2 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
                />
                <input
                  type="text"
                  value={d.postsOrLikesCount}
                  onChange={(e) =>
                    onPatchDoc({ postsOrLikesCount: e.target.value } as any)
                  }
                  placeholder="Posts/Likes"
                  className="rounded-lg border border-zinc-200 px-2 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
                />
              </div>
              {skin === "x_profile" && (
                <>
                  <textarea
                    rows={2}
                    value={d.pinnedText}
                    onChange={(e) =>
                      onPatchDoc({ pinnedText: e.target.value } as any)
                    }
                    placeholder="Isi Pinned Tweet..."
                    className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
                  />
                  <label className="inline-flex cursor-pointer items-center gap-1.5 rounded-lg border border-zinc-300 px-2.5 py-1.5 font-medium hover:bg-zinc-50 dark:border-zinc-700 dark:hover:bg-zinc-900">
                    <Upload className="h-3.5 w-3.5" />
                    <span>
                      {uploadingKey === "bannerUrl"
                        ? "Mengunggah..."
                        : "Upload Banner X"}
                    </span>
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) =>
                        uploadFieldImage("bannerUrl", e.target.files?.[0])
                      }
                    />
                  </label>
                </>
              )}
            </div>
          );
        })()}

      {mode === "story" &&
        (() => {
          const d = extractStoryDoc(doc);
          const isWaStatus = skin === "wa_status";
          return (
            <div className="space-y-3">
              <div className="grid grid-cols-2 gap-2">
                <input
                  type="text"
                  value={d.displayName}
                  onChange={(e) =>
                    onPatchDoc({
                      displayName: e.target.value,
                      authorName: e.target.value,
                    } as any)
                  }
                  placeholder={tr("Account name", "Nama akun")}
                  className="min-h-[44px] w-full rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 py-1.5 text-white outline-none focus:border-amber-500"
                />
                <input
                  type="text"
                  value={d.timeText}
                  onChange={(e) =>
                    onPatchDoc({
                      timeText: e.target.value,
                      timeAgo: e.target.value,
                    } as any)
                  }
                  placeholder={
                    isWaStatus
                      ? tr("Today, 23:12", "Hari ini, 23:12")
                      : tr("14m", "14m")
                  }
                  className="min-h-[44px] w-full rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 py-1.5 text-white outline-none focus:border-amber-500"
                />
              </div>

              <textarea
                rows={3}
                value={d.caption}
                onChange={(e) =>
                  onPatchDoc({
                    caption: e.target.value,
                    text: e.target.value,
                  } as any)
                }
                placeholder={
                  isWaStatus
                    ? tr("WhatsApp Status text or photo caption...", "Teks Status WhatsApp atau caption foto...")
                    : tr("Story caption...", "Caption Story...")
                }
                className="w-full rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 py-2 text-white outline-none focus:border-amber-500"
              />

              {/* Background Gradient Presets (6 swatches) */}
              <div className="space-y-1.5">
                <span className="block text-[11px] font-semibold text-slate-300">
                  {tr("Background Preset", "Latar Gradien")}
                </span>
                <div className="grid grid-cols-3 gap-1.5">
                  {CLASSIC_STORY_BG_PRESETS.map((preset) => {
                    const active = d.bgPreset === preset.id;
                    return (
                      <button
                        key={preset.id}
                        type="button"
                        onClick={() => onPatchDoc({ bgPreset: preset.id } as any)}
                        className={`flex min-h-[44px] items-center gap-2 rounded-lg border px-2.5 text-left text-[11px] font-semibold transition ${
                          active
                            ? "border-amber-400 bg-amber-500/20 text-amber-100"
                            : "border-white/10 bg-[#1A1E2A] text-slate-300 hover:bg-white/10"
                        }`}
                      >
                        <span
                          className="h-4 w-4 shrink-0 rounded-full border border-white/25"
                          style={{ background: preset.gradient }}
                        />
                        <span className="truncate">
                          {isId ? preset.label : preset.labelEn}
                        </span>
                      </button>
                    );
                  })}
                </div>
              </div>

              {!isWaStatus && (
                <div className="grid grid-cols-2 gap-1.5">
                  <input
                    type="text"
                    value={d.musicTitle}
                    onChange={(e) =>
                      onPatchDoc({ musicTitle: e.target.value } as any)
                    }
                    placeholder={tr("Song title", "Judul Lagu")}
                    className="min-h-[44px] rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 py-1.5 text-white outline-none focus:border-amber-500"
                  />
                  <input
                    type="text"
                    value={d.musicArtist}
                    onChange={(e) =>
                      onPatchDoc({ musicArtist: e.target.value } as any)
                    }
                    placeholder={tr("Artist", "Penyanyi")}
                    className="min-h-[44px] rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 py-1.5 text-white outline-none focus:border-amber-500"
                  />
                </div>
              )}

              <div className="flex flex-wrap items-center gap-2">
                <label className="inline-flex min-h-[44px] cursor-pointer items-center gap-1.5 rounded-lg border border-white/15 bg-[#1A1E2A] px-3 py-1.5 font-medium text-slate-200 hover:bg-white/10">
                  <Upload className="h-3.5 w-3.5 text-amber-400" />
                  <span>
                    {uploadingKey === "mediaUrl"
                      ? tr("Uploading...", "Mengunggah...")
                      : d.mediaUrl
                        ? tr("Replace Photo", "Ganti Foto")
                        : tr("Upload Photo", "Foto Utama")}
                  </span>
                  <input
                    type="file"
                    accept="image/*"
                    className="hidden"
                    onChange={(e) =>
                      uploadFieldImage("mediaUrl", e.target.files?.[0])
                    }
                  />
                </label>
                {d.mediaUrl && (
                  <button
                    type="button"
                    onClick={() => onPatchDoc({ mediaUrl: "" } as any)}
                    className="inline-flex min-h-[44px] items-center gap-1 rounded-lg border border-rose-500/35 bg-rose-500/10 px-3 text-[11px] font-semibold text-rose-300 hover:bg-rose-500/20"
                  >
                    <Trash2 className="h-3.5 w-3.5" />
                    {tr("Use Gradient Only", "Hapus Foto")}
                  </button>
                )}
                {skin === "bereal_dual" && (
                  <label className="inline-flex min-h-[44px] cursor-pointer items-center gap-1.5 rounded-lg border border-white/15 bg-[#1A1E2A] px-3 py-1.5 font-medium text-slate-200 hover:bg-white/10">
                    <Upload className="h-3.5 w-3.5 text-amber-400" />
                    <span>
                      {uploadingKey === "frontCameraUrl"
                        ? tr("Uploading...", "Mengunggah...")
                        : tr("Selfie PiP Photo", "Foto Selfie PiP")}
                    </span>
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) =>
                        uploadFieldImage("frontCameraUrl", e.target.files?.[0])
                      }
                    />
                  </label>
                )}
              </div>
            </div>
          );
        })()}

      {mode === "story_notes" &&
        (() => {
          const d = extractStoryNotesDoc(doc);
          return (
            <div className="space-y-2.5">
              <input
                type="text"
                value={d.headerHandle}
                onChange={(e) =>
                  onPatchDoc({ headerHandle: e.target.value } as any)
                }
                placeholder="Username pemilik"
                className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
              />
              {skin === "ig_note_reply" && (
                <>
                  <input
                    type="text"
                    value={d.targetNote}
                    onChange={(e) =>
                      onPatchDoc({ targetNote: e.target.value } as any)
                    }
                    placeholder="Isi Note yang dibalas"
                    className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
                  />
                  <input
                    type="text"
                    value={d.replyText}
                    onChange={(e) =>
                      onPatchDoc({ replyText: e.target.value } as any)
                    }
                    placeholder="Balasan Note"
                    className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
                  />
                </>
              )}
              <div className="space-y-1.5">
                <div className="flex items-center justify-between">
                  <span className="font-semibold">
                    Daftar Notes ({d.notes.length}/
                    {CLASSIC_FASE6_LIMITS.maxNotes})
                  </span>
                  {d.notes.length < CLASSIC_FASE6_LIMITS.maxNotes && (
                    <button
                      type="button"
                      onClick={() =>
                        onPatchDoc({
                          notes: [
                            ...d.notes,
                            {
                              id: makeClassicUid("nt"),
                              name: "Tokoh Baru",
                              note: "Butuh libur.",
                              avatarUrl: "",
                            },
                          ],
                        } as any)
                      }
                      className="inline-flex min-h-[36px] items-center gap-1 rounded-lg bg-amber-600 px-2.5 py-1 text-[11px] font-semibold text-white hover:bg-amber-500"
                    >
                      <Plus className="h-3 w-3" /> Tambah
                    </button>
                  )}
                </div>
                {d.notes.map((n, idx) => (
                  <div key={n.id} className="flex items-center gap-1.5">
                    <input
                      type="text"
                      value={n.name}
                      onChange={(e) => {
                        const next = [...d.notes];
                        next[idx] = { ...n, name: e.target.value };
                        onPatchDoc({ notes: next } as any);
                      }}
                      className="w-24 rounded border border-zinc-200 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-900"
                    />
                    <input
                      type="text"
                      value={n.note}
                      onChange={(e) => {
                        const next = [...d.notes];
                        next[idx] = { ...n, note: e.target.value };
                        onPatchDoc({ notes: next } as any);
                      }}
                      className="flex-1 rounded border border-zinc-200 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-900"
                    />
                    <button
                      type="button"
                      onClick={() =>
                        onPatchDoc({
                          notes: d.notes.filter((_, i) => i !== idx),
                        } as any)
                      }
                      className="text-rose-500"
                    >
                      <Trash2 className="h-3.5 w-3.5" />
                    </button>
                  </div>
                ))}
              </div>
            </div>
          );
        })()}

      {mode === "live" &&
        (() => {
          const d = extractLiveDoc(doc);
          return (
            <div className="space-y-2.5">
              <div className="grid grid-cols-2 gap-1.5">
                <input
                  type="text"
                  value={d.hostName}
                  onChange={(e) =>
                    onPatchDoc({ hostName: e.target.value } as any)
                  }
                  placeholder="Nama Host"
                  className="rounded-lg border border-zinc-200 px-2 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
                />
                <input
                  type="text"
                  value={d.viewerCount}
                  onChange={(e) =>
                    onPatchDoc({ viewerCount: e.target.value } as any)
                  }
                  placeholder="Penonton (cth 4.8K)"
                  className="rounded-lg border border-zinc-200 px-2 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
                />
              </div>
              <input
                type="text"
                value={d.coHostName}
                onChange={(e) =>
                  onPatchDoc({ coHostName: e.target.value } as any)
                }
                placeholder="Nama Co-Host (kosongkan jika solo)"
                className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
              />
              <input
                type="text"
                value={d.titleText}
                onChange={(e) =>
                  onPatchDoc({ titleText: e.target.value } as any)
                }
                placeholder="Judul Live"
                className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
              />
              <label className="inline-flex cursor-pointer items-center gap-1.5 rounded-lg border border-zinc-300 px-2.5 py-1.5 font-medium dark:border-zinc-700">
                <Upload className="h-3.5 w-3.5" />
                <span>
                  {uploadingKey === "mainMediaUrl"
                    ? "Mengunggah..."
                    : "Foto Background Live"}
                </span>
                <input
                  type="file"
                  accept="image/*"
                  className="hidden"
                  onChange={(e) =>
                    uploadFieldImage("mainMediaUrl", e.target.files?.[0])
                  }
                />
              </label>
              <div className="space-y-1.5">
                <div className="flex items-center justify-between">
                  <span className="font-semibold">
                    Komentar Live ({d.liveComments.length}/
                    {CLASSIC_FASE6_LIMITS.maxLiveComments})
                  </span>
                  {d.liveComments.length <
                    CLASSIC_FASE6_LIMITS.maxLiveComments && (
                    <button
                      type="button"
                      onClick={() =>
                        onPatchDoc({
                          liveComments: [
                            ...d.liveComments,
                            {
                              id: makeClassicUid("lc"),
                              author: "pembaca.au",
                              text: "Baru gabung nih!",
                            },
                          ],
                        } as any)
                      }
                      className="inline-flex min-h-[36px] items-center gap-1 rounded-lg bg-amber-600 px-2.5 py-1 text-[11px] font-semibold text-white hover:bg-amber-500"
                    >
                      <Plus className="h-3 w-3" /> Komentar
                    </button>
                  )}
                </div>
                {d.liveComments.map((c, idx) => (
                  <div key={c.id} className="flex items-center gap-1.5">
                    <input
                      type="text"
                      value={c.author}
                      onChange={(e) => {
                        const next = [...d.liveComments];
                        next[idx] = { ...c, author: e.target.value };
                        onPatchDoc({ liveComments: next } as any);
                      }}
                      className="w-24 rounded border border-zinc-200 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-900"
                    />
                    <input
                      type="text"
                      value={c.text}
                      onChange={(e) => {
                        const next = [...d.liveComments];
                        next[idx] = { ...c, text: e.target.value };
                        onPatchDoc({ liveComments: next } as any);
                      }}
                      className="flex-1 rounded border border-zinc-200 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-900"
                    />
                    <button
                      type="button"
                      onClick={() =>
                        onPatchDoc({
                          liveComments: d.liveComments.filter(
                            (_, i) => i !== idx,
                          ),
                        } as any)
                      }
                      className="text-rose-500"
                    >
                      <Trash2 className="h-3.5 w-3.5" />
                    </button>
                  </div>
                ))}
              </div>
            </div>
          );
        })()}

      {mode === "inbox" &&
        (() => {
          const d = extractInboxDoc(doc);
          return (
            <div className="space-y-2.5">
              <input
                type="text"
                value={d.ownerHandle}
                onChange={(e) =>
                  onPatchDoc({ ownerHandle: e.target.value } as any)
                }
                placeholder="Handle akun pemilik inbox"
                className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
              />
              <div className="flex items-center justify-between">
                <span className="font-semibold">
                  Baris Pesan ({d.inboxRows.length}/
                  {CLASSIC_FASE6_LIMITS.maxInboxRows})
                </span>
                {d.inboxRows.length < CLASSIC_FASE6_LIMITS.maxInboxRows && (
                  <button
                    type="button"
                    onClick={() =>
                      onPatchDoc({
                        inboxRows: [
                          ...d.inboxRows,
                          {
                            id: makeClassicUid("ib"),
                            name: "Kontak Baru",
                            handle: "@kontak",
                            avatarUrl: "",
                            preview: "Kamu masih di kantor?",
                            timeText: "Baru saja",
                            unreadCount: 1,
                          },
                        ],
                      } as any)
                    }
                    className="inline-flex min-h-[36px] items-center gap-1 rounded-lg bg-amber-600 px-2.5 py-1 text-[11px] font-semibold text-white hover:bg-amber-500"
                  >
                    <Plus className="h-3 w-3" /> Baris
                  </button>
                )}
              </div>
              {d.inboxRows.map((row, idx) => (
                <div
                  key={row.id}
                  className="space-y-1.5 rounded-lg border border-zinc-200 p-2 dark:border-zinc-800"
                >
                  <div className="flex items-center gap-1.5">
                    <input
                      type="text"
                      value={row.name}
                      onChange={(e) => {
                        const next = [...d.inboxRows];
                        next[idx] = { ...row, name: e.target.value };
                        onPatchDoc({ inboxRows: next } as any);
                      }}
                      className="flex-1 rounded border border-zinc-200 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-900"
                    />
                    <input
                      type="text"
                      value={row.timeText}
                      onChange={(e) => {
                        const next = [...d.inboxRows];
                        next[idx] = { ...row, timeText: e.target.value };
                        onPatchDoc({ inboxRows: next } as any);
                      }}
                      className="w-16 rounded border border-zinc-200 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-900"
                    />
                    <button
                      type="button"
                      onClick={() =>
                        onPatchDoc({
                          inboxRows: d.inboxRows.filter((_, i) => i !== idx),
                        } as any)
                      }
                      className="text-rose-500"
                    >
                      <Trash2 className="h-3.5 w-3.5" />
                    </button>
                  </div>
                  <input
                    type="text"
                    value={row.preview}
                    onChange={(e) => {
                      const next = [...d.inboxRows];
                      next[idx] = { ...row, preview: e.target.value };
                      onPatchDoc({ inboxRows: next } as any);
                    }}
                    placeholder="Cuplikan pesan"
                    className="w-full rounded border border-zinc-200 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-900"
                  />
                </div>
              ))}
            </div>
          );
        })()}

      {mode === "corpo" &&
        (() => {
          const d = extractCorpoDoc(doc);
          return (
            <div className="space-y-2.5">
              <input
                type="text"
                value={skin === "teams_work_chat" ? d.channelTitle : d.subject}
                onChange={(e) =>
                  onPatchDoc(
                    skin === "teams_work_chat"
                      ? ({ channelTitle: e.target.value } as any)
                      : ({ subject: e.target.value } as any),
                  )
                }
                placeholder={
                  skin === "teams_work_chat" ? "# nama-channel" : "Subjek Email"
                }
                className="w-full rounded-lg border border-zinc-200 px-2.5 py-1.5 dark:border-zinc-700 dark:bg-zinc-900"
              />
              <div className="flex items-center justify-between">
                <span className="font-semibold">
                  Pesan Thread ({d.emails.length}/
                  {CLASSIC_FASE6_LIMITS.maxEmails})
                </span>
                {d.emails.length < CLASSIC_FASE6_LIMITS.maxEmails && (
                  <button
                    type="button"
                    onClick={() =>
                      onPatchDoc({
                        emails: [
                          ...d.emails,
                          {
                            id: makeClassicUid("em"),
                            senderName: "Rekan Kerja",
                            senderEmail: "rekan@niskala-fiktif.id",
                            recipientLine: "kepada saya",
                            timeText: "10:05",
                            body: "Mohon cek dokumen revisi terbaru.",
                          },
                        ],
                      } as any)
                    }
                    className="inline-flex min-h-[36px] items-center gap-1 rounded-lg bg-amber-600 px-2.5 py-1 text-[11px] font-semibold text-white hover:bg-amber-500"
                  >
                    <Plus className="h-3 w-3" /> Pesan
                  </button>
                )}
              </div>
              {d.emails.map((em, idx) => (
                <div
                  key={em.id}
                  className="space-y-1.5 rounded-lg border border-zinc-200 p-2 dark:border-zinc-800"
                >
                  <div className="flex items-center gap-1.5">
                    <input
                      type="text"
                      value={em.senderName}
                      onChange={(e) => {
                        const next = [...d.emails];
                        next[idx] = { ...em, senderName: e.target.value };
                        onPatchDoc({ emails: next } as any);
                      }}
                      className="flex-1 rounded border border-zinc-200 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-900"
                    />
                    <button
                      type="button"
                      onClick={() =>
                        onPatchDoc({
                          emails: d.emails.filter((_, i) => i !== idx),
                        } as any)
                      }
                      className="text-rose-500"
                    >
                      <Trash2 className="h-3.5 w-3.5" />
                    </button>
                  </div>
                  <textarea
                    rows={2}
                    value={em.body}
                    onChange={(e) => {
                      const next = [...d.emails];
                      next[idx] = { ...em, body: e.target.value };
                      onPatchDoc({ emails: next } as any);
                    }}
                    className="w-full rounded border border-zinc-200 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-900"
                  />
                </div>
              ))}
            </div>
          );
        })()}
    </div>
  );
};
