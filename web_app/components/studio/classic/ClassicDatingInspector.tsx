"use client";

import React, { useState } from "react";
import { Trash2, Upload } from "lucide-react";
import { apiUploadMedia } from "@/lib/api-client";
import { rewriteMediaForSameOriginCapture } from "@/lib/classic-render-engine";
import {
  extractBumbleMatchDoc,
  extractBumbleSwipeDoc,
  normalizeDatingSkin,
  type ClassicSwipeState,
} from "@/lib/classic-dating-logic";
import type {
  ClassicCastMember,
  ClassicPanelDocJson,
  ClassicPanelRecord,
} from "@/lib/classic-studio-logic";
import { useLanguageStore } from "@/lib/language-store";

export interface ClassicDatingInspectorProps {
  panel: ClassicPanelRecord;
  cast: ClassicCastMember[];
  onPatchDoc: (patch: Partial<ClassicPanelDocJson>) => void;
  onChangeSkin: (nextSkin: string) => void;
}

export const ClassicDatingInspector: React.FC<ClassicDatingInspectorProps> = ({
  panel,
  cast,
  onPatchDoc,
  onChangeSkin,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);
  const [uploadingField, setUploadingField] = useState<string | null>(null);

  const skin = normalizeDatingSkin(panel.skin);
  const doc = panel.doc_json || {};

  const uploadPhoto = async (fieldKey: string, file?: File) => {
    if (!file) return;
    setUploadingField(fieldKey);
    try {
      const res = await apiUploadMedia(file, "page");
      const rawUrl = res?.data?.path || res?.data?.url || res?.data?.public_url;
      if (rawUrl) {
        const safe = rewriteMediaForSameOriginCapture(rawUrl);
        if (safe) {
          onPatchDoc({ [fieldKey]: safe } as Partial<ClassicPanelDocJson>);
        }
      }
    } finally {
      setUploadingField(null);
    }
  };

  return (
    <div className="space-y-4 rounded-2xl border border-white/10 bg-[#141720] p-4 text-xs text-slate-200">
      {/* Skin Switcher */}
      <div className="space-y-1.5">
        <label className="block font-semibold text-slate-200">
          {tr("Bumble Slide Type", "Tipe Slide Bumble")}
        </label>
        <div
          role="tablist"
          aria-label={tr("Bumble slide type", "Tipe slide Bumble")}
          className="grid grid-cols-2 gap-1.5 rounded-xl border border-white/10 bg-[#0D0F14] p-1"
        >
          {(
            [
              { id: "bumble_swipe", label: tr("Swipe Card", "Kartu Swipe") },
              { id: "bumble_match", label: tr("It's a Match", "It's a Match") },
            ] as const
          ).map((item) => {
            const active = skin === item.id;
            return (
              <button
                key={item.id}
                type="button"
                role="tab"
                aria-selected={active}
                onClick={() => onChangeSkin(item.id)}
                className={`min-h-[44px] rounded-lg px-3 text-xs font-semibold transition ${
                  active
                    ? "bg-amber-600 text-white shadow-sm"
                    : "text-slate-300 hover:bg-white/5 hover:text-white"
                }`}
              >
                {item.label}
              </button>
            );
          })}
        </div>
      </div>

      {skin === "bumble_swipe" ? (
        (() => {
          const d = extractBumbleSwipeDoc(doc);
          return (
            <div className="space-y-3">
              {cast.length > 0 ? (
                <div className="space-y-1">
                  <label className="block text-[11px] font-medium text-slate-400">
                    {tr("Fill from Series Cast", "Isi dari Cast Seri")}
                  </label>
                  <select
                    value={d.characterKey}
                    onChange={(e) => {
                      const found = cast.find(
                        (c) => c.char_key === e.target.value,
                      );
                      if (!found) return;
                      onPatchDoc({
                        characterKey: found.char_key,
                        name: found.display_name,
                        cardPhotoUrl: found.avatar_url || d.cardPhotoUrl,
                        verified: found.verified_tier !== "none",
                      } as Partial<ClassicPanelDocJson>);
                    }}
                    className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                  >
                    <option value="">
                      {tr("Choose character...", "Pilih tokoh...")}
                    </option>
                    {cast.map((c) => (
                      <option key={c.char_key} value={c.char_key}>
                        {c.display_name}
                      </option>
                    ))}
                  </select>
                </div>
              ) : null}

              <div className="grid grid-cols-3 gap-2">
                <div className="col-span-2 space-y-1">
                  <label className="block text-[11px] font-medium text-slate-400">
                    {tr("Name", "Nama")}
                  </label>
                  <input
                    type="text"
                    value={d.name}
                    onChange={(e) => onPatchDoc({ name: e.target.value })}
                    placeholder="Kai"
                    className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                  />
                </div>
                <div className="space-y-1">
                  <label className="block text-[11px] font-medium text-slate-400">
                    {tr("Age", "Usia")}
                  </label>
                  <input
                    type="text"
                    value={d.age}
                    onChange={(e) => onPatchDoc({ age: e.target.value })}
                    placeholder="24"
                    className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                  />
                </div>
              </div>

              <label className="flex min-h-[44px] items-center justify-between rounded-xl border border-white/10 bg-[#1A1E2A] px-3">
                <span className="font-medium text-slate-200">
                  {tr("Photo Verified Badge", "Centang Verifikasi Foto")}
                </span>
                <input
                  type="checkbox"
                  checked={d.verified}
                  onChange={(e) => onPatchDoc({ verified: e.target.checked })}
                  className="h-4 w-4 accent-amber-500"
                />
              </label>

              {/* Card Photo Upload */}
              <div className="flex flex-wrap items-center gap-2">
                <label className="inline-flex min-h-[44px] cursor-pointer items-center gap-1.5 rounded-xl border border-white/15 bg-[#1A1E2A] px-3 text-xs font-semibold text-slate-100 hover:bg-white/10">
                  <Upload className="h-3.5 w-3.5 text-amber-400" />
                  <span>
                    {uploadingField === "cardPhotoUrl"
                      ? tr("Uploading...", "Mengunggah...")
                      : d.cardPhotoUrl
                        ? tr("Replace Card Photo", "Ganti Foto Kartu")
                        : tr("Upload Card Photo", "Unggah Foto Kartu")}
                  </span>
                  <input
                    type="file"
                    accept="image/*"
                    className="hidden"
                    onChange={(e) => {
                      void uploadPhoto("cardPhotoUrl", e.target.files?.[0]);
                      e.target.value = "";
                    }}
                  />
                </label>
                {d.cardPhotoUrl ? (
                  <button
                    type="button"
                    onClick={() => onPatchDoc({ cardPhotoUrl: "" })}
                    className="inline-flex min-h-[44px] items-center gap-1 rounded-xl border border-rose-500/35 bg-rose-500/10 px-3 text-xs font-semibold text-rose-300 hover:bg-rose-500/20"
                  >
                    <Trash2 className="h-3.5 w-3.5" />
                    {tr("Clear", "Hapus")}
                  </button>
                ) : null}
              </div>

              {/* Photo Count & Active Photo Index */}
              <div className="grid grid-cols-2 gap-2">
                <div className="space-y-1">
                  <label className="block text-[11px] font-medium text-slate-400">
                    {tr("Total Photos (1-6)", "Jumlah Foto (1-6)")}
                  </label>
                  <select
                    value={d.photoCount}
                    onChange={(e) => {
                      const nextCount = Number(e.target.value);
                      onPatchDoc({
                        photoCount: nextCount,
                        activePhotoIndex: Math.min(
                          d.activePhotoIndex,
                          nextCount,
                        ),
                      });
                    }}
                    className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                  >
                    {[1, 2, 3, 4, 5, 6].map((n) => (
                      <option key={n} value={n}>
                        {n}
                      </option>
                    ))}
                  </select>
                </div>
                <div className="space-y-1">
                  <label className="block text-[11px] font-medium text-slate-400">
                    {tr("Active Photo", "Foto Aktif")}
                  </label>
                  <select
                    value={d.activePhotoIndex}
                    onChange={(e) =>
                      onPatchDoc({ activePhotoIndex: Number(e.target.value) })
                    }
                    className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                  >
                    {Array.from({ length: d.photoCount }, (_, i) => i + 1).map(
                      (idx) => (
                        <option key={idx} value={idx}>
                          #{idx}
                        </option>
                      ),
                    )}
                  </select>
                </div>
              </div>

              {/* Swipe State */}
              <div className="space-y-1.5">
                <span className="block text-[11px] font-medium text-slate-400">
                  {tr("Swipe State", "Aksi Swipe")}
                </span>
                <div className="grid grid-cols-3 gap-1.5 rounded-xl border border-white/10 bg-[#0D0F14] p-1">
                  {(
                    [
                      { id: "none", label: tr("Neutral", "Normal") },
                      { id: "left", label: tr("Left (X)", "Kiri (X)") },
                      { id: "right", label: tr("Right (Like)", "Kanan (Suka)") },
                    ] as { id: ClassicSwipeState; label: string }[]
                  ).map((st) => (
                    <button
                      key={st.id}
                      type="button"
                      onClick={() => onPatchDoc({ swipeState: st.id })}
                      className={`min-h-[44px] rounded-lg px-2 text-[11px] font-semibold transition ${
                        d.swipeState === st.id
                          ? "bg-amber-600 text-white shadow-sm"
                          : "text-slate-300 hover:bg-white/5 hover:text-white"
                      }`}
                    >
                      {st.label}
                    </button>
                  ))}
                </div>
              </div>

              {/* Details: Job, School, Distance, Bio */}
              <div className="space-y-2">
                <input
                  type="text"
                  value={d.job}
                  onChange={(e) => onPatchDoc({ job: e.target.value })}
                  placeholder={tr("Job title", "Pekerjaan")}
                  className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                />
                <div className="grid grid-cols-2 gap-2">
                  <input
                    type="text"
                    value={d.school}
                    onChange={(e) => onPatchDoc({ school: e.target.value })}
                    placeholder={tr("School / Campus", "Kampus")}
                    className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                  />
                  <input
                    type="text"
                    value={d.distance}
                    onChange={(e) => onPatchDoc({ distance: e.target.value })}
                    placeholder={tr("3 km away", "3 km darimu")}
                    className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                  />
                </div>
                <textarea
                  rows={3}
                  value={d.bio}
                  onChange={(e) => onPatchDoc({ bio: e.target.value })}
                  placeholder={tr("Short bio...", "Bio singkat...")}
                  className="w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 py-2 text-xs text-white outline-none focus:border-amber-500"
                />
              </div>
            </div>
          );
        })()
      ) : (
        (() => {
          const d = extractBumbleMatchDoc(doc);
          return (
            <div className="space-y-3">
              {/* Two Cast Pickers */}
              <div className="grid grid-cols-2 gap-2">
                <div className="space-y-1.5 rounded-xl border border-white/10 bg-[#1A1E2A] p-2.5">
                  <span className="block text-[11px] font-semibold text-amber-300">
                    {tr("Person 1", "Tokoh 1")}
                  </span>
                  {cast.length > 0 ? (
                    <select
                      value={d.matchCharacterKey}
                      onChange={(e) => {
                        const found = cast.find(
                          (c) => c.char_key === e.target.value,
                        );
                        if (!found) return;
                        onPatchDoc({
                          matchCharacterKey: found.char_key,
                          matchName: found.display_name,
                          matchAvatarUrl: found.avatar_url || d.matchAvatarUrl,
                        } as Partial<ClassicPanelDocJson>);
                      }}
                      className="min-h-[40px] w-full rounded-lg border border-white/15 bg-[#0D0F14] px-2 text-xs text-white"
                    >
                      <option value="">{tr("Pick cast", "Pilih cast")}</option>
                      {cast.map((c) => (
                        <option key={c.char_key} value={c.char_key}>
                          {c.display_name}
                        </option>
                      ))}
                    </select>
                  ) : null}
                  <input
                    type="text"
                    value={d.matchName}
                    onChange={(e) => onPatchDoc({ matchName: e.target.value })}
                    placeholder={tr("Name 1", "Nama 1")}
                    className="min-h-[40px] w-full rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 text-xs text-white"
                  />
                  <label className="inline-flex min-h-[40px] w-full cursor-pointer items-center justify-center gap-1.5 rounded-lg border border-white/15 bg-[#0D0F14] px-2 text-[11px] font-semibold text-slate-200 hover:bg-white/10">
                    <Upload className="h-3 w-3 text-amber-400" />
                    {uploadingField === "matchAvatarUrl"
                      ? tr("Uploading...", "Mengunggah...")
                      : tr("Avatar 1", "Foto 1")}
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) => {
                        void uploadPhoto("matchAvatarUrl", e.target.files?.[0]);
                        e.target.value = "";
                      }}
                    />
                  </label>
                </div>

                <div className="space-y-1.5 rounded-xl border border-white/10 bg-[#1A1E2A] p-2.5">
                  <span className="block text-[11px] font-semibold text-amber-300">
                    {tr("Person 2", "Tokoh 2")}
                  </span>
                  {cast.length > 0 ? (
                    <select
                      value={d.secondCharacterKey}
                      onChange={(e) => {
                        const found = cast.find(
                          (c) => c.char_key === e.target.value,
                        );
                        if (!found) return;
                        onPatchDoc({
                          secondCharacterKey: found.char_key,
                          secondName: found.display_name,
                          secondAvatarUrl:
                            found.avatar_url || d.secondAvatarUrl,
                        } as Partial<ClassicPanelDocJson>);
                      }}
                      className="min-h-[40px] w-full rounded-lg border border-white/15 bg-[#0D0F14] px-2 text-xs text-white"
                    >
                      <option value="">{tr("Pick cast", "Pilih cast")}</option>
                      {cast.map((c) => (
                        <option key={c.char_key} value={c.char_key}>
                          {c.display_name}
                        </option>
                      ))}
                    </select>
                  ) : null}
                  <input
                    type="text"
                    value={d.secondName}
                    onChange={(e) => onPatchDoc({ secondName: e.target.value })}
                    placeholder={tr("Name 2", "Nama 2")}
                    className="min-h-[40px] w-full rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 text-xs text-white"
                  />
                  <label className="inline-flex min-h-[40px] w-full cursor-pointer items-center justify-center gap-1.5 rounded-lg border border-white/15 bg-[#0D0F14] px-2 text-[11px] font-semibold text-slate-200 hover:bg-white/10">
                    <Upload className="h-3 w-3 text-amber-400" />
                    {uploadingField === "secondAvatarUrl"
                      ? tr("Uploading...", "Mengunggah...")
                      : tr("Avatar 2", "Foto 2")}
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) => {
                        void uploadPhoto(
                          "secondAvatarUrl",
                          e.target.files?.[0],
                        );
                        e.target.value = "";
                      }}
                    />
                  </label>
                </div>
              </div>

              <input
                type="text"
                value={d.headline}
                onChange={(e) => onPatchDoc({ headline: e.target.value })}
                placeholder="It's a Match!"
                className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
              />
              <textarea
                rows={2}
                value={d.subtitle}
                onChange={(e) => onPatchDoc({ subtitle: e.target.value })}
                placeholder={tr("Match subtitle...", "Subjudul match...")}
                className="w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 py-2 text-xs text-white outline-none focus:border-amber-500"
              />
              <div className="grid grid-cols-2 gap-2">
                <input
                  type="text"
                  value={d.ctaText}
                  onChange={(e) => onPatchDoc({ ctaText: e.target.value })}
                  placeholder={tr("CTA text", "Teks tombol")}
                  className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                />
                <input
                  type="text"
                  value={d.expiryText}
                  onChange={(e) => onPatchDoc({ expiryText: e.target.value })}
                  placeholder={tr("24h left", "24 jam tersisa")}
                  className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
                />
              </div>
            </div>
          );
        })()
      )}
    </div>
  );
};
