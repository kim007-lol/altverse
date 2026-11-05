"use client";

import React, { Suspense, useEffect, useState } from "react";
import { useParams, useRouter, useSearchParams } from "next/navigation";
import {
  ArrowLeft,
  Save,
  Send,
  Plus,
  Trash2,
  ArrowUp,
  ArrowDown,
  MessageSquare,
  FileText,
  Image as ImageIcon,
  UserPlus,
  Upload,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import {
  AuCharacter,
  ClassicAuRenderer,
} from "@/components/reader/classic-au-renderer";
import {
  apiGet,
  apiPatch,
  apiPost,
  apiPut,
  apiUploadMedia,
  parseJsonSafe,
} from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";

function ClassicStudioContent() {
  const params = useParams();
  const searchParams = useSearchParams();
  const router = useRouter();
  const episodeId = Number(params?.id);
  const seriesIdParam = Number(searchParams.get("seriesId") || 0);
  const tokens = useThemeStore((s) => s.getTokens());

  const [seriesId, setSeriesId] = useState<number>(seriesIdParam);
  const [episodeTitle, setEpisodeTitle] = useState<string>("");
  const [characters, setCharacters] = useState<AuCharacter[]>([
    { name: "Ares", handle: "ares_pratama" },
    { name: "Laras", handle: "larasati_" },
  ]);
  const [blocks, setBlocks] = useState<any[]>([]);
  const [isSaving, setIsSaving] = useState(false);

  // New Character Form
  const [newCharName, setNewCharName] = useState("");
  const [newCharHandle, setNewCharHandle] = useState("");

  // New Block Form
  const [blockType, setBlockType] = useState<"chat" | "tweet" | "narasi" | "image">("chat");
  const [sender, setSender] = useState("Ares");
  const [align, setAlign] = useState<"left" | "right">("left");
  const [text, setText] = useState("");
  const [imageUrl, setImageUrl] = useState("");
  const [time, setTime] = useState("21:15");
  const [isUploadingImg, setIsUploadingImg] = useState(false);

  useEffect(() => {
    if (!episodeId) return;
    apiGet(`author/episodes/${episodeId}`, undefined, {
      forceRefresh: true,
    }).then((res) => {
      if (res.success && res.data) {
        const ep = res.data.episode ?? res.data;
        setEpisodeTitle(ep.title || `Episode #${episodeId}`);
        const sId = Number(ep.series_id || seriesIdParam);
        if (sId) {
          setSeriesId(sId);
          apiGet(`series/${sId}`).then((sRes) => {
            const sObj = sRes.data?.series ?? sRes.data;
            const parsedChars = parseJsonSafe<AuCharacter[]>(
              sObj?.characters,
              []
            );
            if (Array.isArray(parsedChars) && parsedChars.length > 0) {
              setCharacters(parsedChars);
              setSender(parsedChars[0].name);
            }
          });
        }
        const rawScript = parseJsonSafe<any>(ep.au_script, {});
        if (Array.isArray(rawScript)) {
          setBlocks(rawScript);
        } else if (Array.isArray(rawScript?.blocks)) {
          setBlocks(rawScript.blocks);
        }
      }
    });
  }, [episodeId, seriesIdParam]);

  const handleAddCharacter = async () => {
    if (!newCharName.trim()) return;
    const next = [
      ...characters,
      {
        name: newCharName.trim(),
        handle:
          newCharHandle.trim() ||
          newCharName.trim().toLowerCase().replace(/\s+/g, "_"),
      },
    ];
    setCharacters(next);
    setSender(newCharName.trim());
    setNewCharName("");
    setNewCharHandle("");
    if (seriesId) {
      await apiPut(`author/series/${seriesId}`, {
        characters: JSON.stringify(next),
      });
      toast.success("Karakter disimpan ke Series!");
    }
  };

  const handleAddBlock = (e: React.FormEvent) => {
    e.preventDefault();
    if (!text.trim() && !imageUrl.trim()) {
      toast.error("Isi teks atau gambar blok terlebih dahulu");
      return;
    }
    const newBlock = {
      type: blockType,
      sender: sender || "Karakter",
      align,
      is_right: align === "right",
      text: text.trim(),
      image_url: imageUrl.trim(),
      time,
    };
    setBlocks((prev) => [...prev, newBlock]);
    setText("");
    setImageUrl("");
  };

  const handleMoveBlock = (idx: number, dir: -1 | 1) => {
    const target = idx + dir;
    if (target < 0 || target >= blocks.length) return;
    const next = [...blocks];
    const [moved] = next.splice(idx, 1);
    next.splice(target, 0, moved);
    setBlocks(next);
  };

  const handleSaveDraft = async (silent = false): Promise<boolean> => {
    setIsSaving(true);
    try {
      if (seriesId) {
        await apiPut(`author/series/${seriesId}`, {
          characters: JSON.stringify(characters),
        });
      }
      const res = await apiPatch(`author/episodes/${episodeId}`, {
        au_script: JSON.stringify({ blocks }),
      });
      if (res.success) {
        if (!silent) {
          toast.success("Draft Kanvas AU Klasik berhasil disimpan!");
        }
        return true;
      }
      toast.error(res.message || "Gagal menyimpan skrip AU");
      return false;
    } finally {
      setIsSaving(false);
    }
  };

  const handlePublish = async () => {
    const ok = await handleSaveDraft(true);
    if (!ok) return;
    const res = await apiPost(`author/episodes/${episodeId}/publish`, {});
    if (res.success) {
      toast.success("Episode AU Klasik berhasil dipublikasikan!");
      if (seriesId) router.push(`/author/series/${seriesId}/episodes`);
    } else {
      toast.error(res.message || "Gagal mempublikasikan episode");
    }
  };

  return (
    <AppShell>
      <div className="space-y-6">
        {/* Top Studio Toolbar */}
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div className="space-y-1">
            <button
              onClick={() =>
                seriesId
                  ? router.push(`/author/series/${seriesId}/episodes`)
                  : router.back()
              }
              style={{ color: tokens.textSecondary }}
              className="inline-flex items-center gap-1.5 text-xs font-bold hover:underline cursor-pointer"
            >
              <ArrowLeft className="w-4 h-4" />
              <span>Kembali ke Daftar Episode</span>
            </button>
            <h1 className="font-display text-2xl font-extrabold">
              Classic AU Studio — {episodeTitle}
            </h1>
          </div>

          <div className="flex items-center gap-2.5">
            <button
              onClick={() => handleSaveDraft(false)}
              disabled={isSaving}
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
              }}
              className="px-4 py-2.5 rounded-xl border text-xs font-extrabold flex items-center gap-1.5 cursor-pointer"
            >
              <Save className="w-4 h-4" />
              <span>{isSaving ? "Menyimpan..." : "Simpan Draft"}</span>
            </button>
            <button
              onClick={handlePublish}
              disabled={isSaving}
              className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-1.5 cursor-pointer"
            >
              <Send className="w-4 h-4" />
              <span>Publish Episode</span>
            </button>
          </div>
        </div>

        {/* Split Studio Workspace: Left Editor, Right Live Preview */}
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
          {/* Left Panel: Character Manager + Block Composer + Block Sequence */}
          <div className="lg:col-span-7 space-y-5">
            {/* Character Manager */}
            <div className="pop-card p-5 space-y-3">
              <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
                <UserPlus
                  style={{ color: tokens.accent }}
                  className="w-4 h-4"
                />
                <span>Daftar Karakter Cerita ({characters.length})</span>
              </h2>
              <div className="flex flex-wrap gap-2">
                {characters.map((c, idx) => (
                  <span
                    key={idx}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="px-3 py-1 rounded-xl border text-xs font-bold"
                  >
                    {c.name} (@{c.handle})
                  </span>
                ))}
              </div>
              <div className="flex flex-col sm:flex-row gap-2 pt-1">
                <input
                  type="text"
                  placeholder="Nama Karakter (mis: Saka)"
                  value={newCharName}
                  onChange={(e) => setNewCharName(e.target.value)}
                  className="pop-input flex-1 text-xs"
                />
                <input
                  type="text"
                  placeholder="@handle_x"
                  value={newCharHandle}
                  onChange={(e) => setNewCharHandle(e.target.value)}
                  className="pop-input flex-1 text-xs"
                />
                <button
                  type="button"
                  onClick={handleAddCharacter}
                  className="pop-btn-primary px-4 py-2 text-xs cursor-pointer"
                >
                  + Karakter
                </button>
              </div>
            </div>

            {/* Block Composer */}
            <form onSubmit={handleAddBlock} className="pop-card p-5 space-y-4">
              <h2 className="font-display font-extrabold text-sm">
                Tambah Blok Cerita Baru
              </h2>

              <div className="grid grid-cols-4 gap-2">
                {[
                  { id: "chat", label: "Bubble Chat", icon: MessageSquare },
                  { id: "tweet", label: "Tweet 𝕏", icon: MessageSquare },
                  { id: "narasi", label: "Narasi", icon: FileText },
                  { id: "image", label: "Gambar", icon: ImageIcon },
                ].map((b) => {
                  const Icon = b.icon;
                  const active = blockType === b.id;
                  return (
                    <button
                      key={b.id}
                      type="button"
                      onClick={() => setBlockType(b.id as any)}
                      style={{
                        backgroundColor: active
                          ? tokens.accent
                          : tokens.surfaceAlt,
                        color: active ? "#fff" : tokens.textPrimary,
                        borderColor: active ? tokens.accent : tokens.border,
                      }}
                      className="p-2.5 rounded-xl border text-xs font-bold flex flex-col items-center gap-1 cursor-pointer"
                    >
                      <Icon className="w-4 h-4" />
                      <span>{b.label}</span>
                    </button>
                  );
                })}
              </div>

              {(blockType === "chat" || blockType === "tweet") && (
                <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                  <div>
                    <label className="block text-[11px] font-bold mb-1">
                      Pengirim / Karakter
                    </label>
                    <select
                      value={sender}
                      onChange={(e) => setSender(e.target.value)}
                      className="pop-input w-full text-xs font-bold"
                    >
                      {characters.map((c, i) => (
                        <option key={i} value={c.name}>
                          {c.name} (@{c.handle})
                        </option>
                      ))}
                    </select>
                  </div>

                  {blockType === "chat" && (
                    <div>
                      <label className="block text-[11px] font-bold mb-1">
                        Posisi Gelembung
                      </label>
                      <select
                        value={align}
                        onChange={(e) =>
                          setAlign(e.target.value as "left" | "right")
                        }
                        className="pop-input w-full text-xs font-bold"
                      >
                        <option value="left">Kiri (Lawan Bicara)</option>
                        <option value="right">Kanan (Sudut Pandang Utama)</option>
                      </select>
                    </div>
                  )}

                  <div>
                    <label className="block text-[11px] font-bold mb-1">
                      Waktu
                    </label>
                    <input
                      type="text"
                      value={time}
                      onChange={(e) => setTime(e.target.value)}
                      className="pop-input w-full text-xs"
                    />
                  </div>
                </div>
              )}

              <div>
                <label className="block text-[11px] font-bold mb-1">
                  Teks Pesan / Tweet / Narasi
                </label>
                <textarea
                  rows={3}
                  value={text}
                  onChange={(e) => setText(e.target.value)}
                  placeholder="Ketik isi dialog, kicauan tweet, atau narasi adegan..."
                  className="pop-input w-full text-xs"
                />
              </div>

              <div className="flex items-center gap-2">
                <input
                  type="text"
                  value={imageUrl}
                  onChange={(e) => setImageUrl(e.target.value)}
                  placeholder="Lampiran URL Gambar (opsional)..."
                  className="pop-input flex-1 text-xs"
                />
                <label
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="px-3.5 py-2 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer"
                >
                  <Upload className="w-3.5 h-3.5" />
                  <span>{isUploadingImg ? "..." : "Upload Foto"}</span>
                  <input
                    type="file"
                    accept="image/*"
                    className="hidden"
                    onChange={async (e) => {
                      const file = e.target.files?.[0];
                      if (!file) return;
                      setIsUploadingImg(true);
                      const up = await apiUploadMedia(file, "page");
                      setIsUploadingImg(false);
                      if (up.success && up.data?.url) {
                        setImageUrl(up.data.url);
                        toast.success("Foto berhasil diunggah!");
                      }
                    }}
                  />
                </label>
              </div>

              <button
                type="submit"
                className="pop-btn-primary w-full py-2.5 text-xs flex items-center justify-center gap-1.5 cursor-pointer"
              >
                <Plus className="w-4 h-4" />
                <span>Tambahkan Blok ke Kanvas ({blocks.length})</span>
              </button>
            </form>

            {/* Block Sequence List */}
            <div className="pop-card p-5 space-y-2.5">
              <h3 className="font-display font-extrabold text-sm">
                Urutan Blok ({blocks.length})
              </h3>
              {blocks.length === 0 ? (
                <div
                  style={{ color: tokens.textSecondary }}
                  className="py-6 text-center text-xs"
                >
                  Belum ada blok. Tambahkan blok di atas untuk mulai menyusun cerita.
                </div>
              ) : (
                <div className="space-y-2 max-h-96 overflow-y-auto">
                  {blocks.map((b, idx) => (
                    <div
                      key={idx}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="p-3 rounded-xl border flex items-center justify-between gap-3 text-xs"
                    >
                      <div className="min-w-0 flex-1">
                        <span
                          style={{ color: tokens.accent }}
                          className="font-extrabold uppercase mr-2"
                        >
                          [{b.type}]
                        </span>
                        {b.sender && (
                          <strong className="mr-1.5">{b.sender}:</strong>
                        )}
                        <span className="truncate">{b.text || b.image_url}</span>
                      </div>
                      <div className="flex items-center gap-1 shrink-0">
                        <button
                          type="button"
                          onClick={() => handleMoveBlock(idx, -1)}
                          className="p-1 cursor-pointer"
                        >
                          <ArrowUp className="w-3.5 h-3.5" />
                        </button>
                        <button
                          type="button"
                          onClick={() => handleMoveBlock(idx, 1)}
                          className="p-1 cursor-pointer"
                        >
                          <ArrowDown className="w-3.5 h-3.5" />
                        </button>
                        <button
                          type="button"
                          onClick={() =>
                            setBlocks((prev) =>
                              prev.filter((_, i) => i !== idx)
                            )
                          }
                          style={{ color: tokens.danger }}
                          className="p-1 cursor-pointer"
                        >
                          <Trash2 className="w-3.5 h-3.5" />
                        </button>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>

          {/* Right Panel: Live Reader Preview */}
          <div className="lg:col-span-5 pop-card p-5 space-y-3 lg:sticky lg:top-6 max-h-[85vh] overflow-y-auto">
            <div className="flex items-center justify-between border-b pb-3" style={{ borderColor: tokens.border }}>
              <span className="font-display font-extrabold text-sm">
                Live Reader Preview
              </span>
              <span
                style={{ color: tokens.accent }}
                className="text-[11px] font-bold"
              >
                Real-Time
              </span>
            </div>
            <ClassicAuRenderer blocks={blocks} characters={characters} />
          </div>
        </div>
      </div>
    </AppShell>
  );
}

export default function ClassicStudioPage() {
  return (
    <Suspense fallback={null}>
      <ClassicStudioContent />
    </Suspense>
  );
}
