"use client";

import React, { Suspense, useEffect, useState } from "react";
import { useParams, useRouter, useSearchParams } from "next/navigation";
import {
  ArrowLeft,
  Save,
  Send,
  Smartphone,
  Lock,
  LayoutGrid,
  GitBranch,
  Play,
  Plus,
  Trash2,
  Upload,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { ModernPhonePlayer } from "@/components/reader/modern-phone-player";
import {
  apiGet,
  apiPatch,
  apiPost,
  apiPut,
  apiUploadMedia,
  parseJsonSafe,
} from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";

type StudioTab = "lockscreen" | "apps" | "checkpoints" | "testrig";

function ModernStudioContent() {
  const params = useParams();
  const searchParams = useSearchParams();
  const router = useRouter();
  const episodeId = Number(params?.id);
  const seriesIdParam = Number(searchParams.get("seriesId") || 0);
  const tokens = useThemeStore((s) => s.getTokens());

  const [activeTab, setActiveTab] = useState<StudioTab>("lockscreen");
  const [seriesId, setSeriesId] = useState<number>(seriesIdParam);
  const [episodeTitle, setEpisodeTitle] = useState<string>("");
  const [isSaving, setIsSaving] = useState(false);

  // Tab 1: Phone Lockscreen & Passcode Config
  const [storyClock, setStoryClock] = useState("23:15");
  const [storyDate, setStoryDate] = useState("Sabtu, 4 November");
  const [wallpaperUrl, setWallpaperUrl] = useState("");
  const [passcode, setPasscode] = useState("");
  const [passcodeClue, setPasscodeClue] = useState(
    "Petunjuk ada di bio Instagram atau tanggal penting cerita"
  );
  const [appStatus, setAppStatus] = useState<Record<string, string>>({
    messages: "active",
    instagram: "active",
    notes: "active",
    photos: "active",
    safari: "active",
  });

  // Tab 2: Phone Apps Content
  const [instaPosts, setInstaPosts] = useState<any[]>([]);
  const [notes, setNotes] = useState<any[]>([]);
  const [photos, setPhotos] = useState<any[]>([]);

  // Temp form states for Tab 2
  const [igUser, setIgUser] = useState("ares_pratama");
  const [igCaption, setIgCaption] = useState("");
  const [igImage, setIgImage] = useState("");
  const [noteTitle, setNoteTitle] = useState("");
  const [noteBody, setNoteBody] = useState("");
  const [photoUrl, setPhotoUrl] = useState("");
  const [photoCaption, setPhotoCaption] = useState("");

  // Tab 3: Checkpoints & Linear Scenes
  const [checkpoints, setCheckpoints] = useState<any[]>([
    { title: "Checkpoint 1: Malam Kejadian", scenes: [] },
  ]);
  const [selectedCpIdx, setSelectedCpIdx] = useState(0);
  const [newCpTitle, setNewCpTitle] = useState("");
  const [sceneType, setSceneType] = useState<"chat" | "narasi" | "call" | "blackout">("chat");
  const [sceneSender, setSceneSender] = useState("Ares");
  const [sceneIsMe, setSceneIsMe] = useState(false);
  const [sceneText, setSceneText] = useState("");

  useEffect(() => {
    if (!episodeId) return;
    apiGet(`author/episodes/${episodeId}`, undefined, {
      forceRefresh: true,
    }).then(async (res) => {
      if (res.success && res.data) {
        const ep = res.data.episode ?? res.data;
        setEpisodeTitle(ep.title || `Episode #${episodeId}`);
        const sId = Number(ep.series_id || seriesIdParam);
        if (sId) setSeriesId(sId);

        let cfg = parseJsonSafe<Record<string, any>>(ep.phone_config, {});
        if (sId && Object.keys(cfg).length === 0) {
          const sRes = await apiGet("author/series", undefined, {
            forceRefresh: true,
          });
          const list = Array.isArray(sRes.data)
            ? sRes.data
            : Array.isArray(sRes.data?.series)
            ? sRes.data.series
            : [];
          const found = list.find((s: any) => Number(s.id) === sId);
          if (found?.phone_config) {
            cfg = parseJsonSafe<Record<string, any>>(found.phone_config, {});
          }
        }
        if (cfg.story_clock) setStoryClock(String(cfg.story_clock));
        if (cfg.story_date) setStoryDate(String(cfg.story_date));
        if (cfg.wallpaper_url) setWallpaperUrl(String(cfg.wallpaper_url));
        if (cfg.passcode) setPasscode(String(cfg.passcode));
        if (cfg.passcode_clue) setPasscodeClue(String(cfg.passcode_clue));
        if (cfg.app_status && typeof cfg.app_status === "object") {
          setAppStatus((prev) => ({ ...prev, ...cfg.app_status }));
        }
        if (Array.isArray(cfg.instagram_posts)) setInstaPosts(cfg.instagram_posts);
        if (Array.isArray(cfg.notes)) setNotes(cfg.notes);
        if (Array.isArray(cfg.photos)) setPhotos(cfg.photos);

        const script = parseJsonSafe<Record<string, any>>(ep.au_script, {});
        if (Array.isArray(script.checkpoints) && script.checkpoints.length > 0) {
          setCheckpoints(script.checkpoints);
        }
      }
    });
  }, [episodeId, seriesIdParam]);

  const buildPhoneConfigPayload = () => ({
    story_clock: storyClock,
    story_date: storyDate,
    wallpaper_url: wallpaperUrl,
    passcode,
    passcode_clue: passcodeClue,
    app_status: appStatus,
    instagram_posts: instaPosts,
    notes,
    photos,
  });

  const buildAuScriptPayload = () => ({
    checkpoints,
  });

  const handleSaveDraft = async (silent = false): Promise<boolean> => {
    setIsSaving(true);
    try {
      const phoneJson = JSON.stringify(buildPhoneConfigPayload());
      if (seriesId) {
        await apiPut(`author/series/${seriesId}`, {
          au_type: "modern",
          phone_config: phoneJson,
        });
      }
      const res = await apiPatch(`author/episodes/${episodeId}`, {
        au_script: JSON.stringify(buildAuScriptPayload()),
      });
      if (res.success) {
        if (!silent) {
          toast.success("Konfigurasi HP Modern berhasil disimpan!");
        }
        return true;
      }
      toast.error(res.message || "Gagal menyimpan studio modern");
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
      toast.success("Episode Modern HP berhasil dipublikasikan!");
      if (seriesId) router.push(`/author/series/${seriesId}/episodes`);
    } else {
      toast.error(res.message || "Gagal mempublikasikan episode");
    }
  };

  const handleAddScene = (e: React.FormEvent) => {
    e.preventDefault();
    if (!sceneText.trim()) return;
    const next = [...checkpoints];
    const current = next[selectedCpIdx] ?? {
      title: "Checkpoint 1",
      scenes: [],
    };
    current.scenes = [
      ...(Array.isArray(current.scenes) ? current.scenes : []),
      {
        type: sceneType,
        sender: sceneSender,
        caller: sceneSender,
        is_me: sceneIsMe,
        text: sceneText.trim(),
        dialogue: sceneText.trim(),
      },
    ];
    next[selectedCpIdx] = current;
    setCheckpoints(next);
    setSceneText("");
  };

  return (
    <AppShell>
      <div className="space-y-6">
        {/* Header */}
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
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <Smartphone
                style={{ color: tokens.accent }}
                className="w-6 h-6"
              />
              <span>Modern Phone Studio — {episodeTitle}</span>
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

        {/* 4 Studio Tabs */}
        <div className="flex flex-wrap gap-2">
          {[
            { id: "lockscreen", label: "1. Lockscreen & PIN", icon: Lock },
            { id: "apps", label: "2. Konten Aplikasi HP", icon: LayoutGrid },
            { id: "checkpoints", label: "3. Checkpoint & Adegan", icon: GitBranch },
            { id: "testrig", label: "4. Uji Coba HP (Test Rig)", icon: Play },
          ].map((t) => {
            const Icon = t.icon;
            const active = activeTab === t.id;
            return (
              <button
                key={t.id}
                onClick={() => setActiveTab(t.id as StudioTab)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surface,
                  color: active ? "#fff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="px-4 py-2.5 rounded-xl border text-xs font-extrabold flex items-center gap-2 cursor-pointer"
              >
                <Icon className="w-4 h-4" />
                <span>{t.label}</span>
              </button>
            );
          })}
        </div>

        {/* Workspace Split */}
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
          <div className="lg:col-span-7 space-y-5">
            {/* TAB 1: LOCKSCREEN & PASSCODE */}
            {activeTab === "lockscreen" && (
              <div className="pop-card p-6 space-y-4">
                <h2 className="font-display font-extrabold text-base">
                  Konfigurasi Layar Kunci & Passcode Cerita
                </h2>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div className="space-y-1">
                    <label className="text-xs font-bold">Jam di Layar HP</label>
                    <input
                      type="text"
                      value={storyClock}
                      onChange={(e) => setStoryClock(e.target.value)}
                      className="pop-input w-full text-xs"
                    />
                  </div>
                  <div className="space-y-1">
                    <label className="text-xs font-bold">
                      Tanggal di Layar HP
                    </label>
                    <input
                      type="text"
                      value={storyDate}
                      onChange={(e) => setStoryDate(e.target.value)}
                      className="pop-input w-full text-xs"
                    />
                  </div>
                </div>

                <div className="space-y-1">
                  <label className="text-xs font-bold">Wallpaper HP</label>
                  <div className="flex gap-2">
                    <input
                      type="text"
                      value={wallpaperUrl}
                      onChange={(e) => setWallpaperUrl(e.target.value)}
                      placeholder="URL Wallpaper atau unggah..."
                      className="pop-input flex-1 text-xs"
                    />
                    <label className="pop-btn-primary px-3.5 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer">
                      <Upload className="w-3.5 h-3.5" />
                      <span>Upload</span>
                      <input
                        type="file"
                        accept="image/*"
                        className="hidden"
                        onChange={async (e) => {
                          const f = e.target.files?.[0];
                          if (!f) return;
                          const up = await apiUploadMedia(f, "page");
                          if (up.success && up.data?.url) {
                            setWallpaperUrl(up.data.url);
                            toast.success("Wallpaper diunggah!");
                          }
                        }}
                      />
                    </label>
                  </div>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div className="space-y-1">
                    <label className="text-xs font-bold">
                      Passcode PIN (kosongkan jika tanpa PIN)
                    </label>
                    <input
                      type="text"
                      maxLength={6}
                      value={passcode}
                      onChange={(e) => setPasscode(e.target.value)}
                      placeholder="Contoh: 1402"
                      className="pop-input w-full text-xs"
                    />
                  </div>
                  <div className="space-y-1">
                    <label className="text-xs font-bold">
                      Petunjuk (Clue) Passcode
                    </label>
                    <input
                      type="text"
                      value={passcodeClue}
                      onChange={(e) => setPasscodeClue(e.target.value)}
                      className="pop-input w-full text-xs"
                    />
                  </div>
                </div>

                <div className="space-y-2 pt-2">
                  <label className="block text-xs font-bold">
                    Status Akses Aplikasi di Homescreen
                  </label>
                  <div className="grid grid-cols-2 sm:grid-cols-3 gap-2">
                    {Object.keys(appStatus).map((appKey) => (
                      <button
                        key={appKey}
                        type="button"
                        onClick={() =>
                          setAppStatus((prev) => ({
                            ...prev,
                            [appKey]:
                              prev[appKey] === "active" ? "locked" : "active",
                          }))
                        }
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="p-2.5 rounded-xl border text-xs font-bold flex items-center justify-between cursor-pointer"
                      >
                        <span className="capitalize">{appKey}</span>
                        <span
                          className={
                            appStatus[appKey] === "active"
                              ? "text-emerald-400"
                              : "text-amber-400"
                          }
                        >
                          {appStatus[appKey]}
                        </span>
                      </button>
                    ))}
                  </div>
                </div>
              </div>
            )}

            {/* TAB 2: APPS CONTENT (INSTAGRAM, NOTES, PHOTOS) */}
            {activeTab === "apps" && (
              <div className="space-y-5">
                {/* Instagram Posts */}
                <div className="pop-card p-5 space-y-3">
                  <h3 className="font-display font-extrabold text-sm">
                    Postingan InstaFeed ({instaPosts.length})
                  </h3>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                    <input
                      type="text"
                      value={igUser}
                      onChange={(e) => setIgUser(e.target.value)}
                      placeholder="Username IG"
                      className="pop-input text-xs"
                    />
                    <div className="flex gap-1.5">
                      <input
                        type="text"
                        value={igImage}
                        onChange={(e) => setIgImage(e.target.value)}
                        placeholder="URL Foto IG..."
                        className="pop-input flex-1 text-xs"
                      />
                      <label className="pop-btn-primary px-3 py-2 text-xs inline-flex items-center cursor-pointer">
                        <Upload className="w-3.5 h-3.5" />
                        <input
                          type="file"
                          accept="image/*"
                          className="hidden"
                          onChange={async (e) => {
                            const f = e.target.files?.[0];
                            if (!f) return;
                            const up = await apiUploadMedia(f, "page");
                            if (up.success && up.data?.url) setIgImage(up.data.url);
                          }}
                        />
                      </label>
                    </div>
                  </div>
                  <div className="flex gap-2">
                    <input
                      type="text"
                      value={igCaption}
                      onChange={(e) => setIgCaption(e.target.value)}
                      placeholder="Caption Instagram..."
                      className="pop-input flex-1 text-xs"
                    />
                    <button
                      type="button"
                      onClick={() => {
                        if (!igCaption.trim() && !igImage.trim()) return;
                        setInstaPosts((prev) => [
                          ...prev,
                          {
                            username: igUser,
                            image_url: igImage,
                            caption: igCaption,
                            likes: 245,
                          },
                        ]);
                        setIgCaption("");
                        setIgImage("");
                      }}
                      className="pop-btn-primary px-4 py-2 text-xs cursor-pointer"
                    >
                      + Post
                    </button>
                  </div>
                </div>

                {/* Notes */}
                <div className="pop-card p-5 space-y-3">
                  <h3 className="font-display font-extrabold text-sm">
                    Catatan Pribadi HP ({notes.length})
                  </h3>
                  <input
                    type="text"
                    value={noteTitle}
                    onChange={(e) => setNoteTitle(e.target.value)}
                    placeholder="Judul Catatan..."
                    className="pop-input w-full text-xs"
                  />
                  <div className="flex gap-2">
                    <textarea
                      rows={2}
                      value={noteBody}
                      onChange={(e) => setNoteBody(e.target.value)}
                      placeholder="Isi catatan rahasia karakter..."
                      className="pop-input flex-1 text-xs"
                    />
                    <button
                      type="button"
                      onClick={() => {
                        if (!noteBody.trim()) return;
                        setNotes((prev) => [
                          ...prev,
                          { title: noteTitle || "Catatan", content: noteBody },
                        ]);
                        setNoteTitle("");
                        setNoteBody("");
                      }}
                      className="pop-btn-primary px-4 py-2 text-xs cursor-pointer self-end"
                    >
                      + Catatan
                    </button>
                  </div>
                </div>

                {/* Photos */}
                <div className="pop-card p-5 space-y-3">
                  <h3 className="font-display font-extrabold text-sm">
                    Galeri Foto HP ({photos.length})
                  </h3>
                  <div className="flex gap-2">
                    <input
                      type="text"
                      value={photoUrl}
                      onChange={(e) => setPhotoUrl(e.target.value)}
                      placeholder="URL Foto Galeri..."
                      className="pop-input flex-1 text-xs"
                    />
                    <input
                      type="text"
                      value={photoCaption}
                      onChange={(e) => setPhotoCaption(e.target.value)}
                      placeholder="Keterangan..."
                      className="pop-input flex-1 text-xs"
                    />
                    <button
                      type="button"
                      onClick={() => {
                        if (!photoUrl.trim()) return;
                        setPhotos((prev) => [
                          ...prev,
                          { url: photoUrl, caption: photoCaption },
                        ]);
                        setPhotoUrl("");
                        setPhotoCaption("");
                      }}
                      className="pop-btn-primary px-4 py-2 text-xs cursor-pointer"
                    >
                      + Foto
                    </button>
                  </div>
                </div>
              </div>
            )}

            {/* TAB 3: CHECKPOINTS & LINEAR SCENES */}
            {activeTab === "checkpoints" && (
              <div className="pop-card p-5 space-y-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <h3 className="font-display font-extrabold text-sm">
                    Daftar Checkpoint Alur ({checkpoints.length})
                  </h3>
                  <div className="flex gap-2">
                    <input
                      type="text"
                      value={newCpTitle}
                      onChange={(e) => setNewCpTitle(e.target.value)}
                      placeholder="Nama Checkpoint baru..."
                      className="pop-input text-xs"
                    />
                    <button
                      type="button"
                      onClick={() => {
                        if (!newCpTitle.trim()) return;
                        setCheckpoints((prev) => [
                          ...prev,
                          { title: newCpTitle.trim(), scenes: [] },
                        ]);
                        setSelectedCpIdx(checkpoints.length);
                        setNewCpTitle("");
                      }}
                      className="pop-btn-primary px-3 py-1.5 text-xs cursor-pointer"
                    >
                      + Checkpoint
                    </button>
                  </div>
                </div>

                <div className="flex flex-wrap gap-2">
                  {checkpoints.map((cp, idx) => (
                    <button
                      key={idx}
                      type="button"
                      onClick={() => setSelectedCpIdx(idx)}
                      style={{
                        backgroundColor:
                          selectedCpIdx === idx
                            ? tokens.accent
                            : tokens.surfaceAlt,
                        color:
                          selectedCpIdx === idx ? "#fff" : tokens.textPrimary,
                      }}
                      className="px-3 py-1.5 rounded-xl text-xs font-bold cursor-pointer"
                    >
                      {cp.title}
                    </button>
                  ))}
                </div>

                <form onSubmit={handleAddScene} className="space-y-3 pt-3 border-t" style={{ borderColor: tokens.border }}>
                  <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                    <select
                      value={sceneType}
                      onChange={(e) => setSceneType(e.target.value as any)}
                      className="pop-input text-xs font-bold"
                    >
                      <option value="chat">Pesan Chat</option>
                      <option value="narasi">Narasi</option>
                      <option value="call">Panggilan Masuk (Incoming Call)</option>
                      <option value="blackout">Layar Mati (Ending Blackout)</option>
                    </select>
                    <input
                      type="text"
                      value={sceneSender}
                      onChange={(e) => setSceneSender(e.target.value)}
                      placeholder="Nama Pengirim / Penelpon"
                      className="pop-input text-xs"
                    />
                    <label className="flex items-center gap-2 text-xs font-bold px-2">
                      <input
                        type="checkbox"
                        checked={sceneIsMe}
                        onChange={(e) => setSceneIsMe(e.target.checked)}
                      />
                      <span>Pesan dari Pemilik HP (Kanan)</span>
                    </label>
                  </div>

                  <div className="flex gap-2">
                    <input
                      type="text"
                      value={sceneText}
                      onChange={(e) => setSceneText(e.target.value)}
                      placeholder="Isi pesan / dialog telepon / teks blackout..."
                      className="pop-input flex-1 text-xs"
                    />
                    <button
                      type="submit"
                      className="pop-btn-primary px-4 py-2 text-xs flex items-center gap-1 cursor-pointer"
                    >
                      <Plus className="w-4 h-4" />
                      <span>Tambah Scene</span>
                    </button>
                  </div>
                </form>

                {/* Current Checkpoint Scenes */}
                <div className="space-y-2 max-h-72 overflow-y-auto">
                  {(checkpoints[selectedCpIdx]?.scenes ?? []).map(
                    (sc: any, sIdx: number) => (
                      <div
                        key={sIdx}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="p-2.5 rounded-xl border flex items-center justify-between text-xs"
                      >
                        <div className="truncate">
                          <strong
                            style={{ color: tokens.accent }}
                            className="uppercase mr-2"
                          >
                            [{sc.type}]
                          </strong>
                          <span>
                            {sc.sender}: {sc.text}
                          </span>
                        </div>
                        <button
                          type="button"
                          onClick={() => {
                            const next = [...checkpoints];
                            next[selectedCpIdx].scenes = next[
                              selectedCpIdx
                            ].scenes.filter((_: any, i: number) => i !== sIdx);
                            setCheckpoints(next);
                          }}
                          style={{ color: tokens.danger }}
                          className="p-1 cursor-pointer"
                        >
                          <Trash2 className="w-3.5 h-3.5" />
                        </button>
                      </div>
                    )
                  )}
                </div>
              </div>
            )}

            {/* TAB 4: TEST RIG INFO */}
            {activeTab === "testrig" && (
              <div className="pop-card p-6 space-y-3">
                <h2 className="font-display font-extrabold text-base">
                  Simulator HP Interaktif Aktif!
                </h2>
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs leading-relaxed"
                >
                  Gunakan layar HP di sebelah kanan (atau di bawah pada layar mobile) untuk menguji langsung alur Lockscreen, Passcode, InstaFeed, Catatan, Galeri, Checkpoint, dan Panggilan Masuk persis seperti yang akan dirasakan Reader.
                </p>
              </div>
            )}
          </div>

          {/* Right Panel: Always-Live Interactive ModernPhonePlayer */}
          <div className="lg:col-span-5 pop-card p-4">
            <div className="text-center text-xs font-extrabold pb-2">
              Live Phone Simulator Preview
            </div>
            <ModernPhonePlayer
              seriesId={seriesId}
              phoneConfig={buildPhoneConfigPayload()}
              auScript={buildAuScriptPayload()}
            />
          </div>
        </div>
      </div>
    </AppShell>
  );
}

export default function ModernStudioPage() {
  return (
    <Suspense fallback={null}>
      <ModernStudioContent />
    </Suspense>
  );
}
