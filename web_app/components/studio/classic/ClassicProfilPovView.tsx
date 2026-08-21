"use client";

import React, { useEffect, useState } from "react";
import {
  Check,
  CheckCircle2,
  Crown,
  Image as ImageIcon,
  Plus,
  RefreshCw,
  Save,
  Trash2,
  Upload,
  UserCheck,
  Users,
  X,
} from "lucide-react";
import { resolveMediaUrl } from "@/lib/api-client";
import { useLanguageStore } from "@/lib/language-store";
import type {
  ClassicCastMember,
  ClassicCharacterGender,
  ClassicCharacterTheme,
} from "@/lib/classic-studio-logic";
import { makeClassicUid } from "@/lib/classic-studio-logic";

export interface ClassicProfilPovViewProps {
  characters: ClassicCastMember[];
  chatSlideCount?: number;
  onSyncAllChatsToPov?: (
    povCharKey: string,
    primaryPartnerKey?: string,
  ) => { changedCount: number; povName: string } | void;
  defaultWaWallpaperUrl?: string;
  onChangeDefaultWaWallpaper?: (url: string) => void;
  onUploadDefaultWaWallpaper?: (file: File) => Promise<string | null>;
  onSaveCharacter: (char: ClassicCastMember, isNew: boolean) => Promise<void>;
  onDeleteCharacter: (charKey: string) => Promise<void>;
  onUploadAvatar: (file: File) => Promise<string | null>;
  onOpenCastImport?: () => void;
}

const GENDER_OPTIONS: { id: ClassicCharacterGender; label: string; labelEn: string }[] = [
  { id: "female", label: "Cewek", labelEn: "Female" },
  { id: "male", label: "Cowok", labelEn: "Male" },
  { id: "unspecified", label: "Bebas", labelEn: "Any" },
];

const THEME_OPTIONS: { id: ClassicCharacterTheme; label: string; labelEn: string }[] = [
  { id: "auto", label: "Otomatis", labelEn: "Auto" },
  { id: "light", label: "Terang", labelEn: "Light" },
  { id: "dark", label: "Gelap", labelEn: "Dark" },
];

const AVATAR_COLORS = [
  "#EA580C",
  "#E11D48",
  "#2563EB",
  "#059669",
  "#7C3AED",
  "#0891B2",
  "#CA8A04",
  "#475569",
];

export const ClassicProfilPovView: React.FC<ClassicProfilPovViewProps> = ({
  characters,
  chatSlideCount = 0,
  onSyncAllChatsToPov,
  defaultWaWallpaperUrl = "",
  onChangeDefaultWaWallpaper,
  onUploadDefaultWaWallpaper,
  onSaveCharacter,
  onDeleteCharacter,
  onUploadAvatar,
  onOpenCastImport,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);
  const [selectedKey, setSelectedKey] = useState<string>(
    characters[0]?.char_key || "__new__",
  );
  const [povSyncKey, setPovSyncKey] = useState<string>(
    () =>
      characters.find((c) => c.is_protagonist)?.char_key ||
      characters[0]?.char_key ||
      "",
  );
  const [partnerSyncKey, setPartnerSyncKey] = useState<string>("");
  const [povSyncFeedback, setPovSyncFeedback] = useState<string | null>(null);
  const [uploadingWaWp, setUploadingWaWp] = useState(false);
  const [displayName, setDisplayName] = useState("");
  const [handle, setHandle] = useState("");
  const [fullName, setFullName] = useState("");
  const [avatarUrl, setAvatarUrl] = useState("");
  const [avatarColor, setAvatarColor] = useState("#EA580C");
  const [gender, setGender] = useState<ClassicCharacterGender>("unspecified");
  const [defaultTheme, setDefaultTheme] =
    useState<ClassicCharacterTheme>("auto");
  const [isProtagonist, setIsProtagonist] = useState(false);
  const [contactAliases, setContactAliases] = useState<Record<string, string>>(
    {},
  );
  const [saving, setSaving] = useState(false);
  const [uploading, setUploading] = useState(false);

  const selectedChar = characters.find((c) => c.char_key === selectedKey);
  const isNew = !selectedChar;

  useEffect(() => {
    if (selectedChar) {
      setDisplayName(selectedChar.display_name || "");
      setHandle(selectedChar.handle || "");
      setFullName(selectedChar.full_name || "");
      setAvatarUrl(selectedChar.avatar_url || "");
      setAvatarColor(selectedChar.avatar_color || "#EA580C");
      setGender(selectedChar.gender || "unspecified");
      setDefaultTheme(selectedChar.default_theme || "auto");
      setIsProtagonist(Boolean(selectedChar.is_protagonist));
      setContactAliases({ ...(selectedChar.contact_aliases || {}) });
    } else if (selectedKey !== "__new__" && characters.length > 0) {
      setSelectedKey(characters[0].char_key);
    }
  }, [selectedChar, selectedKey, characters]);

  const startNewCharacter = () => {
    setSelectedKey("__new__");
    setDisplayName("");
    setHandle("");
    setFullName("");
    setAvatarUrl("");
    setAvatarColor(AVATAR_COLORS[characters.length % AVATAR_COLORS.length]);
    setGender("unspecified");
    setDefaultTheme("auto");
    setIsProtagonist(characters.length === 0);
    setContactAliases({});
  };

  const handleSave = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!displayName.trim()) return;
    setSaving(true);
    try {
      const charKey = isNew ? makeClassicUid("c") : selectedChar.char_key;
      const cleanedAliases: Record<string, string> = {};
      for (const [k, v] of Object.entries(contactAliases)) {
        if (v.trim()) cleanedAliases[k] = v.trim();
      }
      const nextChar: ClassicCastMember = {
        char_key: charKey,
        display_name: displayName.trim(),
        full_name: fullName.trim(),
        handle: (
          handle.trim() ||
          displayName.trim().toLowerCase().replace(/[^a-z0-9_]+/g, "_")
        ).replace(/^@/, ""),
        avatar_url: avatarUrl,
        avatar_color: avatarColor,
        role_color: avatarColor,
        verified_tier: selectedChar?.verified_tier || "none",
        role_tag: selectedChar?.role_tag || "",
        gender,
        default_theme: defaultTheme,
        is_protagonist: isProtagonist,
        contact_aliases: cleanedAliases,
      };
      await onSaveCharacter(nextChar, isNew);
      setSelectedKey(charKey);
    } finally {
      setSaving(false);
    }
  };

  useEffect(() => {
    if (!characters.length) return;
    const stillValid = characters.some((c) => c.char_key === povSyncKey);
    if (!stillValid) {
      const protag = characters.find((c) => c.is_protagonist) || characters[0];
      setPovSyncKey(protag.char_key);
    }
    if (partnerSyncKey && partnerSyncKey === povSyncKey) {
      setPartnerSyncKey("");
    }
  }, [characters, povSyncKey, partnerSyncKey]);

  const otherCharacters = characters.filter(
    (c) => c.char_key !== selectedChar?.char_key,
  );
  const partnerCandidates = characters.filter(
    (c) => c.char_key !== povSyncKey,
  );

  return (
    <div className="mx-auto max-w-2xl space-y-4">
      {/* POV Episode & Primary Partner Bulk Sync Card */}
      {onSyncAllChatsToPov ? (
        <section className="space-y-3 rounded-2xl border border-amber-500/30 bg-[#1A1E2A] p-4">
          <div className="flex flex-wrap items-start justify-between gap-2">
            <div>
              <h2 className="text-base font-bold tracking-tight text-white">
                {tr(
                  "Episode POV & Primary Partner",
                  "POV Episode & Lawan Bicara Utama",
                )}
              </h2>
              <p className="mt-1 text-xs leading-relaxed text-slate-300">
                {tr(
                  "Switch perspective across all chat slides in one click. Right bubbles, contact aliases, and phone theme update automatically while keeping group chats intact.",
                  "Ganti sudut pandang seluruh slide chat dalam 1 klik. Bubble kanan, alias kontak, dan tema HP otomatis menyesuaikan tanpa mengubah nama grup chat.",
                )}
              </p>
            </div>
            <span className="rounded-lg border border-amber-500/30 bg-amber-500/10 px-2.5 py-1 text-[11px] font-semibold tabular-nums text-amber-200">
              {tr(
                `${chatSlideCount} chat slides`,
                `${chatSlideCount} slide chat`,
              )}
            </span>
          </div>

          {characters.length === 0 ? (
            <p className="rounded-xl border border-dashed border-white/15 bg-[#0D0F14] px-3 py-2.5 text-xs text-slate-400">
              {tr(
                "Add at least 1 character below to sync chat slides to a POV.",
                "Tambahkan minimal 1 tokoh di bawah untuk menyelaraskan slide chat ke POV.",
              )}
            </p>
          ) : (
            <>
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <div className="space-y-1">
                  <label
                    htmlFor="classic-pov-sync-select"
                    className="block text-[11px] font-medium text-slate-300"
                  >
                    {tr('Episode POV ("Me" / Right bubble)', 'Tokoh POV ("Aku" / Bubble kanan)')}
                  </label>
                  <select
                    id="classic-pov-sync-select"
                    value={povSyncKey}
                    onChange={(e) => {
                      setPovSyncKey(e.target.value);
                      setPovSyncFeedback(null);
                    }}
                    className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
                  >
                    {characters.map((ch) => (
                      <option key={ch.char_key} value={ch.char_key}>
                        {ch.display_name}
                        {ch.is_protagonist ? tr(" (Main POV)", " (POV Utama)") : ""}
                      </option>
                    ))}
                  </select>
                </div>

                <div className="space-y-1">
                  <label
                    htmlFor="classic-partner-sync-select"
                    className="block text-[11px] font-medium text-slate-300"
                  >
                    {tr(
                      "Primary 1:1 Chat Partner (optional)",
                      "Lawan Bicara Utama 1:1 (opsional)",
                    )}
                  </label>
                  <select
                    id="classic-partner-sync-select"
                    value={partnerSyncKey}
                    onChange={(e) => {
                      setPartnerSyncKey(e.target.value);
                      setPovSyncFeedback(null);
                    }}
                    className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
                  >
                    <option value="">
                      {tr("Keep existing 1:1 partner", "Ikuti lawan bicara saat ini")}
                    </option>
                    {partnerCandidates.map((ch) => (
                      <option key={ch.char_key} value={ch.char_key}>
                        {ch.display_name}
                      </option>
                    ))}
                  </select>
                </div>
              </div>

              <div className="flex flex-wrap items-center justify-between gap-2 pt-1">
                <p className="text-[11px] text-slate-400">
                  {tr(
                    `Will inspect ${chatSlideCount} chat slide(s). You can undo in 1 click (Ctrl+Z).`,
                    `Akan memeriksa ${chatSlideCount} slide chat. Bisa dibatalkan 1 klik lewat Undo (Ctrl+Z).`,
                  )}
                </p>
                <button
                  type="button"
                  disabled={!povSyncKey || chatSlideCount === 0}
                  onClick={() => {
                    const result = onSyncAllChatsToPov(
                      povSyncKey,
                      partnerSyncKey || undefined,
                    );
                    if (result) {
                      setPovSyncFeedback(
                        result.changedCount > 0
                          ? tr(
                              `${result.changedCount} chat slides synced to POV ${result.povName}.`,
                              `${result.changedCount} slide chat disesuaikan ke POV ${result.povName}.`,
                            )
                          : tr(
                              `All chat slides already match POV ${result.povName}.`,
                              `Semua slide chat sudah sesuai dengan POV ${result.povName}.`,
                            ),
                      );
                    }
                  }}
                  className="inline-flex min-h-[44px] items-center gap-2 rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white transition hover:bg-amber-500 disabled:opacity-45"
                >
                  <RefreshCw className="h-3.5 w-3.5" />
                  {tr(
                    "Sync all chats in this episode",
                    "Sesuaikan semua chat di episode ini",
                  )}
                </button>
              </div>

              {povSyncFeedback ? (
                <div
                  role="status"
                  className="flex items-center gap-2 rounded-xl border border-emerald-500/35 bg-emerald-500/10 px-3 py-2 text-xs font-medium text-emerald-200"
                >
                  <CheckCircle2 className="h-4 w-4 shrink-0 text-emerald-400" />
                  <span>{povSyncFeedback}</span>
                </div>
              ) : null}
            </>
          )}
        </section>
      ) : null}

      {/* Default WhatsApp Wallpaper Card */}
      {onChangeDefaultWaWallpaper ? (
        <section className="space-y-3 rounded-2xl border border-white/10 bg-[#141720] p-4">
          <div className="flex flex-wrap items-start justify-between gap-2">
            <div>
              <h2 className="flex items-center gap-2 text-sm font-bold text-white">
                <ImageIcon className="h-4 w-4 text-amber-400" />
                {tr("Default WhatsApp Wallpaper", "Wallpaper Bawaan WhatsApp")}
              </h2>
              <p className="mt-1 text-xs text-slate-400">
                {tr(
                  "Applied automatically to every WhatsApp slide using Default WA wallpaper.",
                  "Otomatis dipakai oleh semua slide WhatsApp yang memakai wallpaper Default WA.",
                )}
              </p>
            </div>
            {defaultWaWallpaperUrl ? (
              <button
                type="button"
                onClick={() => onChangeDefaultWaWallpaper("")}
                className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-rose-500/35 bg-rose-500/10 px-3 text-xs font-semibold text-rose-300 hover:bg-rose-500/20"
              >
                <X className="h-3.5 w-3.5" />
                {tr("Clear", "Hapus")}
              </button>
            ) : null}
          </div>

          <div className="flex flex-wrap items-center gap-3">
            {defaultWaWallpaperUrl ? (
              <img
                src={resolveMediaUrl(defaultWaWallpaperUrl)}
                alt={tr("Default WhatsApp wallpaper preview", "Pratinjau wallpaper bawaan WhatsApp")}
                className="h-16 w-12 shrink-0 rounded-xl border border-white/15 object-cover"
              />
            ) : (
              <div className="flex h-16 w-12 shrink-0 items-center justify-center rounded-xl border border-dashed border-white/15 bg-[#0D0F14] text-slate-500">
                <ImageIcon className="h-5 w-5" />
              </div>
            )}

            <div className="flex min-w-0 flex-1 flex-wrap items-center gap-2">
              {onUploadDefaultWaWallpaper ? (
                <label className="inline-flex min-h-[44px] cursor-pointer items-center gap-2 rounded-xl border border-white/15 bg-[#181C26] px-3.5 text-xs font-semibold text-slate-100 hover:bg-white/10">
                  <Upload className="h-3.5 w-3.5 text-amber-400" />
                  {uploadingWaWp
                    ? tr("Uploading...", "Mengunggah...")
                    : tr("Upload Wallpaper", "Unggah Wallpaper")}
                  <input
                    type="file"
                    accept="image/*"
                    className="hidden"
                    disabled={uploadingWaWp}
                    onChange={async (e) => {
                      const f = e.target.files?.[0];
                      e.target.value = "";
                      if (!f) return;
                      setUploadingWaWp(true);
                      try {
                        const uploaded = await onUploadDefaultWaWallpaper(f);
                        if (uploaded) onChangeDefaultWaWallpaper(uploaded);
                      } finally {
                        setUploadingWaWp(false);
                      }
                    }}
                  />
                </label>
              ) : null}
              <input
                aria-label={tr(
                  "Default WhatsApp wallpaper URL or media key",
                  "URL atau kunci media wallpaper bawaan WhatsApp",
                )}
                value={defaultWaWallpaperUrl}
                onChange={(e) => onChangeDefaultWaWallpaper(e.target.value)}
                placeholder={tr(
                  "Or paste image URL / R2 key...",
                  "Atau tempel URL gambar / kunci media...",
                )}
                className="min-h-[44px] min-w-[180px] flex-1 rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
              />
            </div>
          </div>
        </section>
      ) : null}

      <div className="rounded-2xl border border-white/10 bg-[#141720] p-4">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div>
            <h2 className="text-lg font-bold tracking-tight text-white">
              {tr("Profile & POV", "Profil & POV")}
            </h2>
            <p className="mt-1 text-xs leading-relaxed text-slate-400">
              {tr(
                'Characters in this story. The POV character becomes "Me" (right bubble) in chats. Photos, usernames, and contact names are automatically applied to slides.',
                'Tokoh di cerita ini. Tokoh POV jadi "aku" (bubble kanan) di chat. Foto, username, dan nama kontak otomatis dipakai di slide.',
              )}
            </p>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            {onOpenCastImport ? (
              <button
                type="button"
                onClick={onOpenCastImport}
                className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-3.5 text-xs font-semibold text-slate-100 hover:bg-white/10"
              >
                <Users className="h-3.5 w-3.5 text-amber-400" />
                {tr(
                  "Import from Universe / Series",
                  "Ambil Tokoh dari Universe / Seri Lain",
                )}
              </button>
            ) : null}
            <button
              type="button"
              onClick={startNewCharacter}
              className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl bg-amber-600 px-3.5 text-xs font-semibold text-white hover:bg-amber-500"
            >
              <Plus className="h-3.5 w-3.5" />
              {tr("New Character", "Tokoh Baru")}
            </button>
          </div>
        </div>

        {/* Character Pill Strip */}
        <div className="mt-3 flex flex-wrap gap-2">
          {characters.map((ch) => {
            const active = ch.char_key === selectedKey;
            return (
              <button
                key={ch.char_key}
                type="button"
                onClick={() => setSelectedKey(ch.char_key)}
                className={`inline-flex items-center gap-2 rounded-full border px-3 py-1.5 text-xs font-semibold transition ${
                  active
                    ? "border-amber-400 bg-amber-500/20 text-amber-100"
                    : "border-white/10 bg-black/30 text-slate-300 hover:bg-white/10"
                }`}
              >
                <span
                  style={{ backgroundColor: ch.avatar_color || "#EA580C" }}
                  className="flex h-5 w-5 items-center justify-center overflow-hidden rounded-full text-[10px] font-bold text-white"
                >
                  {ch.avatar_url ? (
                    <img
                      src={resolveMediaUrl(ch.avatar_url)}
                      alt={ch.display_name}
                      className="h-full w-full object-cover"
                    />
                  ) : (
                    ch.display_name.slice(0, 1).toUpperCase()
                  )}
                </span>
                <span>{ch.display_name}</span>
                {ch.is_protagonist ? (
                  <Crown className="h-3 w-3 text-amber-400" />
                ) : null}
              </button>
            );
          })}
        </div>
      </div>

      {/* Character Editor Card */}
      <form
        onSubmit={handleSave}
        className="space-y-4 rounded-2xl border border-white/10 bg-white/[0.03] p-5"
      >
        <div className="flex flex-wrap items-center gap-4">
          <div className="relative">
            <div
              style={{ backgroundColor: avatarColor }}
              className="flex h-16 w-16 items-center justify-center overflow-hidden rounded-full border-2 border-white/15 text-xl font-bold text-white shadow"
            >
              {avatarUrl ? (
                <img
                  src={resolveMediaUrl(avatarUrl)}
                  alt={displayName || "Avatar"}
                  className="h-full w-full object-cover"
                />
              ) : (
                (displayName || "?").slice(0, 1).toUpperCase()
              )}
            </div>
            <label
              aria-label={tr("Upload avatar", "Unggah foto profil")}
              className="absolute -bottom-1 -right-1 flex h-8 w-8 cursor-pointer items-center justify-center rounded-full bg-amber-600 text-white shadow-md hover:bg-amber-500"
            >
              <Upload className="h-3.5 w-3.5" />
              <input
                type="file"
                accept="image/*"
                className="hidden"
                disabled={uploading}
                onChange={async (e) => {
                  const f = e.target.files?.[0];
                  e.target.value = "";
                  if (!f) return;
                  setUploading(true);
                  try {
                    const url = await onUploadAvatar(f);
                    if (url) setAvatarUrl(url);
                  } finally {
                    setUploading(false);
                  }
                }}
              />
            </label>
          </div>

          <div className="grid flex-1 grid-cols-1 gap-3 sm:grid-cols-2">
            <label className="block space-y-1">
              <span className="text-[11px] font-medium text-slate-400">
                {tr("Nickname", "Panggilan")}
              </span>
              <input
                value={displayName}
                onChange={(e) => setDisplayName(e.target.value)}
                placeholder={tr("e.g. Kalu", "Mis. Kalu")}
                required
                className="w-full rounded-xl border border-white/10 bg-black/35 px-3 py-2 text-xs text-white outline-none focus:border-amber-400"
              />
            </label>
            <label className="block space-y-1">
              <span className="text-[11px] font-medium text-slate-400">
                Username
              </span>
              <input
                value={handle}
                onChange={(e) => setHandle(e.target.value.replace(/^@/, ""))}
                placeholder={tr("e.g. kanwesha", "Mis. kanwesha")}
                className="w-full rounded-xl border border-white/10 bg-black/35 px-3 py-2 text-xs text-white outline-none focus:border-amber-400"
              />
            </label>
          </div>
        </div>

        <label className="block space-y-1">
          <span className="text-[11px] font-medium text-slate-400">
            {tr("Full name", "Nama lengkap")}
          </span>
          <input
            value={fullName}
            onChange={(e) => setFullName(e.target.value)}
            placeholder={tr("e.g. Kaluna Anwesha", "Mis. Kaluna Anwesha")}
            className="w-full rounded-xl border border-white/10 bg-black/35 px-3 py-2 text-xs text-white outline-none focus:border-amber-400"
          />
        </label>

        {/* Gender */}
        <div className="space-y-1.5">
          <span className="text-[11px] font-medium text-slate-400">Gender</span>
          <div className="flex flex-wrap gap-2">
            {GENDER_OPTIONS.map((opt) => (
              <button
                key={opt.id}
                type="button"
                onClick={() => setGender(opt.id)}
                className={`rounded-full px-4 py-1.5 text-xs font-semibold transition ${
                  gender === opt.id
                    ? "bg-amber-600 text-white"
                    : "border border-white/10 bg-black/30 text-slate-300 hover:bg-white/10"
                }`}
              >
                {isId ? opt.label : opt.labelEn}
              </button>
            ))}
          </div>
        </div>

        {/* Tema HP tokoh */}
        <div className="space-y-1.5">
          <span className="text-[11px] font-medium text-slate-400">
            {tr("Character's phone theme", "Tema HP tokoh ini")}
          </span>
          <div className="inline-flex rounded-xl border border-white/10 bg-black/35 p-1">
            {THEME_OPTIONS.map((opt) => (
              <button
                key={opt.id}
                type="button"
                onClick={() => setDefaultTheme(opt.id)}
                className={`rounded-lg px-3.5 py-1.5 text-xs font-semibold transition ${
                  defaultTheme === opt.id
                    ? "bg-white text-slate-950 shadow-sm"
                    : "text-slate-300 hover:text-white"
                }`}
              >
                {isId ? opt.label : opt.labelEn}
              </button>
            ))}
          </div>
          <p className="text-[11px] text-slate-400">
            {tr("Current:", "Sekarang:")}{" "}
            <strong className="text-slate-200">
              {isId
                ? THEME_OPTIONS.find((t) => t.id === defaultTheme)?.label
                : THEME_OPTIONS.find((t) => t.id === defaultTheme)?.labelEn}
            </strong>
            . {tr("Used as the chat theme when this character is the POV.", "Dipakai sebagai mode chat saat tokoh ini jadi sudut pandang.")}
          </p>
        </div>

        {/* POV Utama Toggle */}
        <button
          type="button"
          onClick={() => setIsProtagonist((v) => !v)}
          className={`flex w-full items-center justify-between rounded-xl border px-3.5 py-2.5 text-left transition ${
            isProtagonist
              ? "border-amber-400/60 bg-amber-500/15 text-amber-100"
              : "border-white/10 bg-black/25 text-slate-300 hover:bg-white/5"
          }`}
        >
          <div className="flex items-center gap-2.5">
            <UserCheck className="h-4 w-4 text-amber-400" />
            <div>
              <p className="text-xs font-semibold">
                {tr('Main POV Character ("Me" / Right Bubble)', 'Tokoh POV Utama ("Aku" / Bubble Kanan)')}
              </p>
              <p className="text-[11px] text-slate-400">
                {tr("Messages from this character automatically appear on the right side of chats.", "Pesan dari tokoh ini otomatis muncul di sisi kanan chat.")}
              </p>
            </div>
          </div>
          <span
            className={`flex h-5 w-5 items-center justify-center rounded-full border ${
              isProtagonist
                ? "border-amber-400 bg-amber-500 text-slate-950"
                : "border-white/25"
            }`}
          >
            {isProtagonist ? <Check className="h-3 w-3" /> : null}
          </span>
        </button>

        {/* Avatar Accent Color */}
        <div className="space-y-1.5">
          <span className="text-[11px] font-medium text-slate-400">
            {tr("Character accent color", "Warna identitas tokoh")}
          </span>
          <div className="flex flex-wrap gap-2">
            {AVATAR_COLORS.map((hex) => (
              <button
                key={hex}
                type="button"
                aria-label={tr(`Color ${hex}`, `Warna ${hex}`)}
                onClick={() => setAvatarColor(hex)}
                style={{ backgroundColor: hex }}
                className={`h-6 w-6 rounded-full transition ${
                  avatarColor === hex
                    ? "ring-2 ring-white ring-offset-2 ring-offset-[#141720]"
                    : "opacity-80 hover:opacity-100"
                }`}
              />
            ))}
          </div>
        </div>

        {/* Nama kontaknya di HP tokoh lain */}
        {otherCharacters.length > 0 ? (
          <div className="space-y-2 border-t border-white/10 pt-3">
            <span className="text-xs font-semibold text-slate-200">
              {tr("Contact name on other characters' phones", "Nama kontaknya di HP tokoh lain")}
            </span>
            <p className="text-[11px] text-slate-400">
              {tr("Automatically used as the contact header name when viewing from another character's phone.", "Otomatis jadi nama header kontak saat cerita memakai sudut pandang HP tokoh lain.")}
            </p>
            <div className="space-y-2">
              {otherCharacters.map((other) => (
                <div
                  key={other.char_key}
                  className="grid grid-cols-[120px_1fr] items-center gap-3"
                >
                  <span className="truncate text-xs text-slate-300">
                    {tr(`on ${other.display_name}'s phone`, `di HP ${other.display_name}`)}
                  </span>
                  <input
                    value={contactAliases[other.char_key] || ""}
                    onChange={(e) =>
                      setContactAliases((prev) => ({
                        ...prev,
                        [other.char_key]: e.target.value,
                      }))
                    }
                    placeholder={displayName || tr("Default nickname", "Nama panggilan default")}
                    className="w-full rounded-xl border border-white/10 bg-black/35 px-3 py-1.5 text-xs text-white outline-none focus:border-amber-400"
                  />
                </div>
              ))}
            </div>
          </div>
        ) : null}

        {/* Actions */}
        <div className="flex items-center justify-between pt-2">
          {!isNew ? (
            <button
              type="button"
              onClick={() => void onDeleteCharacter(selectedChar.char_key)}
              className="inline-flex items-center gap-1.5 rounded-xl border border-rose-500/35 bg-rose-500/10 px-3 py-2 text-xs font-semibold text-rose-300 hover:bg-rose-500/20"
            >
              <Trash2 className="h-3.5 w-3.5" />
              {tr("Delete Character", "Hapus Tokoh")}
            </button>
          ) : (
            <span />
          )}

          <button
            type="submit"
            disabled={saving || !displayName.trim()}
            className="inline-flex items-center gap-1.5 rounded-xl bg-amber-600 px-4 py-2 text-xs font-semibold text-white hover:bg-amber-500 disabled:opacity-50"
          >
            <Save className="h-3.5 w-3.5" />
            {saving
              ? tr("Saving...", "Menyimpan...")
              : isNew
                ? tr("Add Character", "Tambah Tokoh")
                : tr("Save Profile", "Simpan Profil")}
          </button>
        </div>
      </form>
    </div>
  );
};
