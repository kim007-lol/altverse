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
  Users,
  ArrowUp,
  ArrowDown,
  Sparkles,
} from "lucide-react";
import { toast } from "sonner";
import { validatePasscode } from "@/lib/au-schema";
import { formatApiErrorMessage } from "@/lib/error-helper";
import { AppShell } from "@/components/layout/app-shell";
import {
  IosRealIcon,
  ModernPhonePlayer,
} from "@/components/reader/modern-phone-player";
import {
  apiGet,
  apiPatch,
  apiPost,
  apiPut,
  apiUploadMedia,
  parseJsonSafe,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";

type StudioTab =
  | "lockscreen"
  | "characters"
  | "checkpoints"
  | "apps"
  | "testrig";

function ModernStudioContent() {
  const params = useParams();
  const searchParams = useSearchParams();
  const router = useRouter();
  const episodeId = Number(params?.id);
  const seriesIdParam = Number(searchParams.get("seriesId") || 0);
  const tokens = useThemeStore((s) => s.tokens);

  const [activeTab, setActiveTab] = useState<StudioTab>("lockscreen");
  const [mobileViewMode, setMobileViewMode] = useState<"editor" | "preview">(
    "editor"
  );
  const [seriesId, setSeriesId] = useState<number>(seriesIdParam);
  const [episodeTitle, setEpisodeTitle] = useState<string>("");
  const [isSaving, setIsSaving] = useState(false);
  const [storyMapMode, setStoryMapMode] = useState(false);
  const [showTemplateConfirm, setShowTemplateConfirm] = useState(false);

  // Kontrak skema dari server: katalog aplikasi, tipe adegan, dan batas kuota.
  // Sumbernya sama dengan yang dipakai Studio Flutter, sehingga kedua UI
  // menawarkan pilihan yang identik. Kalau gagal dimuat, studio tetap jalan
  // memakai daftar bawaan.
  const [schemaContract, setSchemaContract] = useState<{
    format_version?: number;
    scene_types?: string[];
    apps?: Record<string, string>;
  } | null>(null);

  // Step 1: Phone Lockscreen, Device & Passcode Config
  const [storyClock, setStoryClock] = useState("23:15");
  const [storyDate, setStoryDate] = useState("Sabtu, 4 November");
  const [phoneOwner, setPhoneOwner] = useState("Laras");
  const [city, setCity] = useState("Jakarta");
  const [weatherTemp, setWeatherTemp] = useState("24°");
  const [weatherCond, setWeatherCond] = useState("Hujan Ringan");
  const [appearance, setAppearance] = useState<"dark" | "light">("dark");
  const [chatApp, setChatApp] = useState<string>("whatsapp");
  const [secondaryChatApp, setSecondaryChatApp] = useState<string>("none");
  const [allowReaderName, setAllowReaderName] = useState<boolean>(true);
  const [wallpaperUrl, setWallpaperUrl] = useState("");
  const [passcode, setPasscode] = useState("");
  const [passcodeClue, setPasscodeClue] = useState(
    "Petunjuk ada di bio Instagram atau tanggal penting cerita"
  );
  const [appStatus, setAppStatus] = useState<Record<string, string>>({
    messages: "active",
    instagram: "active",
    x: "active",
    notes: "active",
    photos: "active",
    safari: "active",
    phone: "active",
    weather: "active",
    calendar: "active",
    music: "active",
  });

  // Step 2: Characters
  const [characters, setCharacters] = useState<any[]>([
    { name: "Ares", handle: "ares_pratama", role: "contact" },
    { name: "Laras", handle: "larasati_", role: "owner" },
  ]);
  const [newCharName, setNewCharName] = useState("");
  const [newCharHandle, setNewCharHandle] = useState("");

  // Step 3: Checkpoints & Linear Scenes
  const [checkpoints, setCheckpoints] = useState<any[]>([
    { id: 1, title: "Checkpoint 1: Malam Kejadian", scenes: [] },
  ]);
  const [selectedCpIdx, setSelectedCpIdx] = useState(0);
  const [newCpTitle, setNewCpTitle] = useState("");
  const [sceneType, setSceneType] = useState<string>("chat");
  const [sceneSender, setSceneSender] = useState("Ares");
  const [sceneIsMe, setSceneIsMe] = useState(false);
  const [sceneText, setSceneText] = useState("");
  const [sceneApp, setSceneApp] = useState("default");
  const [sceneAtmosphereText, setSceneAtmosphereText] = useState("");
  const [sceneAtmosphereSfx, setSceneAtmosphereSfx] = useState("");
  const [sceneDrafts, setSceneDrafts] = useState("");
  const [sceneChoices, setSceneChoices] = useState("");
  const [sceneNoteText, setSceneNoteText] = useState("");
  const [scenePostText, setScenePostText] = useState("");
  const [showAtmosphereConfig, setShowAtmosphereConfig] = useState(false);

  // Step 4: Phone Apps Content
  const [instaPosts, setInstaPosts] = useState<any[]>([]);
  const [xPosts, setXPosts] = useState<any[]>([]);
  const [notes, setNotes] = useState<any[]>([]);
  const [photos, setPhotos] = useState<any[]>([]);

  const [igUser, setIgUser] = useState("ares_pratama");
  const [igCaption, setIgCaption] = useState("");
  const [igImage, setIgImage] = useState("");
  const [xName, setXName] = useState("Ares");
  const [xHandle, setXHandle] = useState("ares_pratama");
  const [xText, setXText] = useState("");
  const [noteTitle, setNoteTitle] = useState("");
  const [noteBody, setNoteBody] = useState("");
  const [photoUrl, setPhotoUrl] = useState("");
  const [photoCaption, setPhotoCaption] = useState("");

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
        let sData: any = null;
        if (sId) {
          try {
            const sRes = await apiGet(`author/series/${sId}`, undefined, {
              forceRefresh: true,
            });
            if (sRes.success && sRes.data) {
              sData = sRes.data.series ?? sRes.data;
            }
          } catch {
            // fallback
          }
        }
        const seriesCfg = parseJsonSafe<Record<string, any>>(sData?.phone_config, {});
        cfg = { ...seriesCfg, ...cfg };
        const dev = cfg.device || seriesCfg.device || {};

        const effectiveOwner = dev.owner || cfg.phone_owner || cfg.owner || seriesCfg.phone_owner;
        if (effectiveOwner) setPhoneOwner(String(effectiveOwner));

        const effectivePasscode = dev.passcode ?? cfg.passcode ?? seriesCfg.passcode;
        if (effectivePasscode !== undefined && effectivePasscode !== null) setPasscode(String(effectivePasscode));

        const effectiveWallpaper = (Array.isArray(dev.wallpapers) && dev.wallpapers[0]) || cfg.wallpaper_url || dev.wallpaper_url || seriesCfg.wallpaper_url;
        if (effectiveWallpaper) setWallpaperUrl(String(effectiveWallpaper));

        if (cfg.story_clock || dev.clock) setStoryClock(String(cfg.story_clock || dev.clock));
        if (cfg.story_date || dev.date) setStoryDate(String(cfg.story_date || dev.date));
        if (cfg.city || dev.city) setCity(String(cfg.city || dev.city));
        if (cfg.weather_temp || dev.weather_temp) setWeatherTemp(String(cfg.weather_temp || dev.weather_temp));
        if (cfg.weather_cond || dev.weather_cond) setWeatherCond(String(cfg.weather_cond || dev.weather_cond));
        if (cfg.appearance === "light" || cfg.appearance === "dark" || dev.appearance === "light" || dev.appearance === "dark") {
          setAppearance((cfg.appearance || dev.appearance) as "light" | "dark");
        }
        if (cfg.chat_app || dev.chat_app) {
          setChatApp(String(cfg.chat_app || dev.chat_app) === "messages" ? "messages" : "whatsapp");
        }
        const effectiveClue = cfg.passcode_clue ?? dev.passcode_clue ?? seriesCfg.passcode_clue;
        if (effectiveClue) setPasscodeClue(String(effectiveClue));
        if (cfg.app_status && typeof cfg.app_status === "object") {
          setAppStatus((prev) => ({ ...prev, ...cfg.app_status }));
        }

        const rawChars = ep.characters || sData?.characters || cfg.characters || dev.characters || seriesCfg.characters;
        if (rawChars) {
          let parsedChars: any[] = [];
          if (typeof rawChars === "string") {
            parsedChars = parseJsonSafe(rawChars, []);
          } else if (Array.isArray(rawChars)) {
            parsedChars = rawChars;
          } else if (typeof rawChars === "object") {
            parsedChars = Object.entries(rawChars).map(([k, v]: [string, any]) => ({
              id: v?.id || k,
              name: v?.name || k,
              handle: v?.handle || v?.username || k,
              role: v?.role || "contact",
              avatar: v?.avatar || v?.avatar_url || "",
            }));
          }
          if (parsedChars.length > 0) {
            setCharacters(parsedChars);
          }
        }
        if (Array.isArray(cfg.instagram_posts)) {
          setInstaPosts(cfg.instagram_posts);
        }
        if (Array.isArray(cfg.x_posts)) setXPosts(cfg.x_posts);
        if (Array.isArray(cfg.notes)) setNotes(cfg.notes);
        if (Array.isArray(cfg.photos)) setPhotos(cfg.photos);

        const script = parseJsonSafe<Record<string, any>>(ep.au_script, {});
        if (
          Array.isArray(script.checkpoints) &&
          script.checkpoints.length > 0
        ) {
          setCheckpoints(script.checkpoints);
        }
      }
    });
  }, [episodeId, seriesIdParam]);

  // Ambil kontrak skema sekali saat studio dibuka. Kegagalan tidak fatal:
  // studio memakai daftar aplikasi dan tipe adegan bawaannya.
  useEffect(() => {
    apiGet("author/au/schema")
      .then((res) => {
        if (!res.success || !res.data) return;
        setSchemaContract(res.data as typeof schemaContract);
      })
      .catch(() => {
        // Abaikan; daftar bawaan tetap dipakai.
      });
  }, []);

  const buildPhoneConfigPayload = () => ({
    story_clock: storyClock,
    story_date: storyDate,
    phone_owner: phoneOwner,
    city,
    weather_temp: weatherTemp,
    weather_cond: weatherCond,
    appearance,
    chat_app: chatApp,
    secondary_chat_app: secondaryChatApp !== "none" ? secondaryChatApp : undefined,
    allow_reader_name: allowReaderName,
    wallpaper_url: wallpaperUrl,
    passcode,
    passcode_clue: passcodeClue,
    app_status: appStatus,
    instagram_posts: instaPosts,
    x_posts: xPosts,
    notes,
    photos,
    device: {
      owner: phoneOwner,
      passcode,
      passcode_clue: passcodeClue,
      wallpapers: wallpaperUrl ? [wallpaperUrl] : [],
      appearance,
    },
    characters,
  });

  const buildAuScriptPayload = () => ({
    checkpoints: checkpoints.map((cp, idx) => ({
      ...cp,
      id: Number(cp.id || idx + 1),
    })),
    instagram_posts: instaPosts,
    x_posts: xPosts,
    notes,
    photos,
  });

  const handleSaveDraft = async (silent = false): Promise<boolean> => {
    const pinErr = validatePasscode(passcode.trim());
    if (pinErr) {
      toast.error(pinErr);
      return false;
    }
    setIsSaving(true);
    try {
      const phoneJson = JSON.stringify(buildPhoneConfigPayload());
      if (seriesId) {
        const sRes = await apiPut(`author/series/${seriesId}`, {
          au_type: "modern",
          phone_config: phoneJson,
          characters: JSON.stringify(characters),
        });
        if (!sRes.success) {
          toast.error(
            formatApiErrorMessage(sRes, "Gagal menyimpan konfigurasi series")
          );
          return false;
        }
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
      toast.error(
        formatApiErrorMessage(res, "Gagal menyimpan studio modern")
      );
      return false;
    } catch (err: any) {
      toast.error(
        err?.message || "Terjadi kesalahan saat menyimpan studio modern"
      );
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
      toast.success("Episode AU Modern berhasil dipublikasikan!");
      if (seriesId) router.push(`/author/series/${seriesId}/episodes`);
    } else {
      toast.error(
        formatApiErrorMessage(res, "Gagal mempublikasikan episode")
      );
    }
  };

  const handleApplyModernTemplate = () => {
    setShowTemplateConfirm(true);
  };

  const confirmApplyModernTemplate = () => {
    setShowTemplateConfirm(false);
    setPhoneOwner("Klara");
    setChatApp("whatsapp");
    setSecondaryChatApp("line");
    setAllowReaderName(true);
    setStoryClock("23:45");
    setStoryDate("Sabtu, 9 November");
    setPasscode("1109");
    setPasscodeClue("Tanggal penting dalam cerita (1109)");
    setAppearance("dark");
    setCharacters([
      { id: "char_klara", name: "Klara", handle: "klara_aurora", role: "owner", color: "#EC4899" },
      { id: "char_saka", name: "Saka", handle: "saka_p", role: "contact", color: "#38BDF8" },
      { id: "char_ray", name: "Detektif Ray", handle: "ray_investigator", role: "contact", color: "#10B981" },
    ]);
    setCheckpoints([
      {
        id: 1,
        title: "Checkpoint 1: Misteri Cyber-Room",
        scenes: [
          {
            id: "sc_1",
            scene_type: "chat",
            app: "whatsapp",
            sender: "char_saka",
            text: "Klara! Jangan buka file yang dikirimkan Ray barusan di grup!",
            atmosphere: {
              transition_text: "Pukul 23:45 WIB. Hujan deras mengguyur kota, ketika layar ponsel Klara tiba-tiba menyala sendiri...",
              sound_effect: "whisper",
            },
          },
          {
            id: "sc_2",
            scene_type: "chat",
            app: "whatsapp",
            sender: "char_klara",
            text: "Kenapa Saka? Aku baru saja mau mengunduhnya...",
            drafts: ["Sebenarnya aku sudah membacanya...", "Kenapa panik sekali?"],
          },
          {
            id: "sc_3",
            scene_type: "post_on_x",
            app: "x",
            sender: "char_klara",
            title_text: "Trending: Altverse Cyber Alert",
            text: "BREAKING: Terdeteksi aktivitas misterius di server Altverse malam ini. Siapapun pemilik ID #1109 harap segera mengamankan sistem!",
          },
          {
            id: "sc_4",
            scene_type: "bank",
            app: "bank",
            sender: "char_klara",
            title_text: "AltBank Instant Notification",
            text: "Dana Masuk: Rp 5.000.000 dari REK-ANONIM-99. Catatan: 'Gunakan dana ini untuk evakuasi {{reader_name}} sekarang.'",
          },
          {
            id: "sc_5",
            scene_type: "reply_choices",
            app: "whatsapp",
            sender: "char_klara",
            text: "Apa tindakan terbaik yang harus diambil Klara sekarang?",
            options: [
              { label: "Hubungi Detektif Ray sekarang!", next_scene: "sc_6" },
              { label: "Abaikan dan selidiki rekening", next_scene: "sc_6" },
            ],
          },
          {
            id: "sc_6",
            scene_type: "incoming_call",
            app: "phone",
            sender: "char_ray",
            text: "Klara, dengarkan aku baik-baik! Tinggalkan tempat itu sekarang!",
          },
        ],
      },
    ]);
    toast.success("Template AU Modern berhasil diterapkan!");
  };

  const handleAddScene = (e: React.FormEvent, insertAtIndex?: number) => {
    e.preventDefault();
    const textValue = sceneText.trim() || sceneNoteText.trim() || scenePostText.trim();
    if (!textValue && !sceneAtmosphereText.trim()) return;
    const next = [...checkpoints];
    const current = next[selectedCpIdx] ?? {
      title: "Checkpoint 1",
      scenes: [],
    };
    const list = Array.isArray(current.scenes) ? [...current.scenes] : [];
    const newSceneObj: any = {
      type: sceneType,
      sender: sceneSender,
      caller: sceneSender,
      side: sceneIsMe ? "right" : "left",
      is_me: sceneIsMe,
      text: textValue,
      dialogue: textValue,
    };
    if (sceneAtmosphereText.trim() || sceneAtmosphereSfx) {
      newSceneObj.atmosphere = {
        transition_text: sceneAtmosphereText.trim(),
        sound_effect: sceneAtmosphereSfx || undefined,
      };
    }
    if (sceneDrafts.trim()) {
      newSceneObj.drafts = sceneDrafts
        .split("\n")
        .map((s) => s.trim())
        .filter(Boolean);
    }
    if (sceneApp && sceneApp !== "default") {
      newSceneObj.app = sceneApp;
    }
    if (sceneNoteText.trim()) {
      newSceneObj.note_text = sceneNoteText.trim();
    }
    if (scenePostText.trim()) {
      newSceneObj.post_text = scenePostText.trim();
    }
    if (sceneChoices.trim()) {
      newSceneObj.choices = sceneChoices
        .split("\n")
        .map((s) => ({ text: s.trim() }))
        .filter((c) => c.text);
    }
    if (typeof insertAtIndex === "number") {
      list.splice(insertAtIndex, 0, newSceneObj);
    } else {
      list.push(newSceneObj);
    }
    current.scenes = list;
    next[selectedCpIdx] = current;
    setCheckpoints(next);
    setSceneText("");
    setSceneNoteText("");
    setScenePostText("");
    setSceneDrafts("");
    setSceneChoices("");
  };

  const handleMoveSceneToPosition = (fromIdx: number, toOneBased: number) => {
    const next = [...checkpoints];
    const current = next[selectedCpIdx];
    if (!current || !Array.isArray(current.scenes)) return;
    const list = [...current.scenes];
    const targetIdx = Math.max(
      0,
      Math.min(list.length - 1, Number(toOneBased) - 1)
    );
    if (isNaN(targetIdx) || targetIdx === fromIdx) return;
    const [moved] = list.splice(fromIdx, 1);
    list.splice(targetIdx, 0, moved);
    current.scenes = list;
    next[selectedCpIdx] = current;
    setCheckpoints(next);
  };

  const currentScenes: any[] = checkpoints[selectedCpIdx]?.scenes ?? [];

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
              <span>AU Creator Studio (iOS 26) : {episodeTitle}</span>
            </h1>
          </div>

          <div className="flex items-center gap-2.5">
            <button
              onClick={handleApplyModernTemplate}
              type="button"
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
                color: tokens.accent,
              }}
              className="px-3.5 py-2.5 rounded-xl border text-xs font-extrabold flex items-center gap-1.5 cursor-pointer hover:opacity-90"
              title="Terapkan template AU Modern lengkap dengan 2 chat apps, atmosphere, drafts, dan branching"
            >
              <Sparkles className="w-4 h-4" />
              <span>Template Modern</span>
            </button>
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
              <span>{isSaving ? "Menyimpan..." : "Simpan Studio"}</span>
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

        {/* 5-Step Studio Navigation Tabs */}
        <div className="flex flex-wrap items-center gap-2">
          {[
            { id: "lockscreen", label: "1. Setup HP & PIN", icon: Lock },
            { id: "characters", label: "2. Karakter", icon: Users },
            { id: "checkpoints", label: "3. Tulis Cerita", icon: GitBranch },
            { id: "apps", label: "4. Aplikasi HP", icon: LayoutGrid },
            { id: "testrig", label: "5. Try as Reader", icon: Play },
          ].map((t) => {
            const Icon = t.icon;
            const active = activeTab === t.id;
            return (
              <button
                key={t.id}
                onClick={() => {
                  setActiveTab(t.id as StudioTab);
                  if (t.id === "testrig") {
                    setMobileViewMode("preview");
                  } else {
                    setMobileViewMode("editor");
                  }
                }}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surface,
                  color: active ? "#fff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="px-3.5 sm:px-4 py-2.5 rounded-xl border text-xs font-extrabold flex items-center gap-2 cursor-pointer"
              >
                <Icon className="w-4 h-4 shrink-0" />
                <span>{t.label}</span>
              </button>
            );
          })}

          {/* Penanda kontrak skema. Berguna saat mendiagnosis kenapa sebuah
              ikon atau tipe adegan tidak muncul: format versi dan jumlah
              aplikasi yang dikenali server tampil di sini. */}
          {schemaContract && (
            <span
              className="ml-auto text-[10px] font-bold px-2.5 py-1 rounded-lg border"
              style={{ color: tokens.textSecondary, borderColor: tokens.border }}
              title="Versi skema dan jumlah aplikasi yang dikenali server"
            >
              Skema v{schemaContract.format_version ?? "-"} ·{" "}
              {Object.keys(schemaContract.apps ?? {}).length} aplikasi
            </span>
          )}
        </div>

        {/* Mobile & Tablet Workspace Switcher (< lg) */}
        <div
          style={{
            backgroundColor: tokens.surface,
            borderColor: tokens.border,
          }}
          className="flex lg:hidden items-center gap-2 p-1.5 rounded-2xl border sticky top-2 z-20"
        >
          <button
            type="button"
            onClick={() => setMobileViewMode("editor")}
            style={{
              backgroundColor:
                mobileViewMode === "editor" ? tokens.accent : "transparent",
              color:
                mobileViewMode === "editor" ? "#fff" : tokens.textPrimary,
            }}
            className="flex-1 py-2.5 px-3 rounded-xl text-xs font-extrabold text-center cursor-pointer"
          >
            Mode Editor Studio
          </button>
          <button
            type="button"
            onClick={() => setMobileViewMode("preview")}
            style={{
              backgroundColor:
                mobileViewMode === "preview" ? tokens.accent : "transparent",
              color:
                mobileViewMode === "preview" ? "#fff" : tokens.textPrimary,
            }}
            className="flex-1 py-2.5 px-3 rounded-xl text-xs font-extrabold text-center cursor-pointer"
          >
            Simulator HP Live (iOS 26)
          </button>
        </div>

        {/* Workspace Split */}
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
          <div
            className={`${
              mobileViewMode === "preview" ? "hidden lg:block" : "block"
            } lg:col-span-7 space-y-5 min-w-0`}
          >
            {/* TAB 1: LOCKSCREEN, DEVICE & REAL APP ICON MATRIX */}
            {activeTab === "lockscreen" && (
              <div className="pop-card p-6 space-y-5">
                <h2 className="font-display font-extrabold text-base">
                  1. Identitas Ponsel Karakter & Lockscreen iOS 26
                </h2>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div className="space-y-1">
                    <label className="text-xs font-bold">
                      Nama Pemilik HP (POV)
                    </label>
                    <input
                      type="text"
                      value={phoneOwner}
                      onChange={(e) => setPhoneOwner(e.target.value)}
                      className="pop-input w-full text-xs"
                    />
                  </div>
                  <div className="space-y-1">
                    <label className="text-xs font-bold">Kota / Lokasi</label>
                    <input
                      type="text"
                      value={city}
                      onChange={(e) => setCity(e.target.value)}
                      className="pop-input w-full text-xs"
                    />
                  </div>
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
                  <div className="space-y-1">
                    <label className="text-xs font-bold">
                      Tema Layar iOS 26
                    </label>
                    <select
                      value={appearance}
                      onChange={(e) =>
                        setAppearance(e.target.value as "dark" | "light")
                      }
                      className="pop-input w-full text-xs font-bold"
                    >
                      <option value="dark">Dark Liquid Glass</option>
                      <option value="light">Light Frosted Glass</option>
                    </select>
                  </div>
                  <div className="space-y-1">
                    <label className="text-xs font-bold">
                      Aplikasi Chat Utama
                    </label>
                    <select
                      value={chatApp}
                      onChange={(e) => setChatApp(e.target.value)}
                      className="pop-input w-full text-xs font-bold"
                    >
                      <option value="whatsapp">WhatsApp (Doodle Pattern)</option>
                      <option value="messages">iMessage (iOS Blue)</option>
                      <option value="line">LINE (Mint Green & Pale Blue)</option>
                      <option value="kakao">KakaoTalk (Yellow & Pastel Blue)</option>
                    </select>
                  </div>
                  <div className="space-y-1">
                    <label className="text-xs font-bold">
                      Aplikasi Chat Kedua (Two Chat Apps)
                    </label>
                    <select
                      value={secondaryChatApp}
                      onChange={(e) => setSecondaryChatApp(e.target.value)}
                      className="pop-input w-full text-xs font-bold"
                    >
                      <option value="none">Tidak Ada (Satu Aplikasi Chat)</option>
                      <option value="whatsapp">WhatsApp</option>
                      <option value="messages">iMessage</option>
                      <option value="line">LINE</option>
                      <option value="kakao">KakaoTalk</option>
                    </select>
                  </div>
                </div>

                <div className="p-3.5 rounded-2xl border flex items-center justify-between" style={{ backgroundColor: tokens.surfaceAlt, borderColor: tokens.border }}>
                  <div className="space-y-0.5">
                    <div className="text-xs font-extrabold flex items-center gap-1.5">
                      <span>Persona Nama Pembaca (Reader Name)</span>
                      <span className="text-[10px] px-2 py-0.2 rounded-full bg-emerald-500/15 text-emerald-500 font-bold">Baru</span>
                    </div>
                    <p className="text-[11px]" style={{ color: tokens.textSecondary }}>
                      Izinkan pembaca memasukkan namanya sendiri. Karakter akan memanggil nama mereka melalui placeholder <code>{"{{reader_name}}"}</code>.
                    </p>
                  </div>
                  <label className="relative inline-flex items-center cursor-pointer">
                    <input
                      type="checkbox"
                      checked={allowReaderName}
                      onChange={(e) => setAllowReaderName(e.target.checked)}
                      className="w-4 h-4 rounded text-emerald-600 focus:ring-emerald-500"
                    />
                  </label>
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
                          const up = await apiUploadMedia(f, "wallpaper");
                          const url =
                            up.data?.public_url ||
                            up.data?.url ||
                            (up.data?.path ? resolveMediaUrl(up.data.path) : "");
                          if (up.success && url) {
                            setWallpaperUrl(url);
                            toast.success("Wallpaper berhasil diunggah!");
                          } else {
                            toast.error(up.message || "Gagal mengunggah wallpaper");
                          }
                        }}
                      />
                    </label>
                  </div>
                  {wallpaperUrl.trim() && (
                    <div className="mt-2 flex items-center gap-3 p-2.5 rounded-xl border" style={{ backgroundColor: tokens.surfaceAlt, borderColor: tokens.border }}>
                      <img
                        src={resolveMediaUrl(wallpaperUrl)}
                        alt="Preview Wallpaper"
                        className="w-12 h-16 rounded-lg object-cover border shrink-0"
                        style={{ borderColor: tokens.border }}
                      />
                      <div className="min-w-0 flex-1 space-y-1">
                        <div className="text-[11px] font-extrabold truncate">Wallpaper Aktif</div>
                        <button
                          type="button"
                          onClick={() => setWallpaperUrl("")}
                          style={{ color: tokens.danger }}
                          className="text-[11px] font-bold hover:underline cursor-pointer"
                        >
                          Hapus Wallpaper
                        </button>
                      </div>
                    </div>
                  )}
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
                      placeholder="Contoh: 0411"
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

                {/* Real iOS 26 App Icon Placement Manager */}
                <div className="space-y-2 pt-2">
                  <label className="block text-xs font-bold">
                    Susunan Ikon Aplikasi iOS 26 Asli di Homescreen
                  </label>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                    {Object.keys(appStatus).map((appKey) => (
                      <div
                        key={appKey}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="p-2.5 rounded-2xl border text-xs font-bold flex items-center justify-between gap-2"
                      >
                        <div className="flex items-center gap-2.5">
                          <IosRealIcon
                            appKey={appKey === "messages" ? chatApp : appKey}
                            size={34}
                          />
                          <span className="capitalize">{appKey}</span>
                        </div>
                        <select
                          value={appStatus[appKey]}
                          disabled={appKey === "messages"}
                          onChange={(e) =>
                            setAppStatus((prev) => ({
                              ...prev,
                              [appKey]: e.target.value,
                            }))
                          }
                          className="pop-input py-1 px-2 text-[11px] font-extrabold"
                        >
                          <option value="active">Aktif</option>
                          <option value="locked">Kunci PIN</option>
                          <option value="hidden">Sembunyikan</option>
                        </select>
                      </div>
                    ))}
                  </div>
                </div>
              </div>
            )}

            {/* TAB 2: CHARACTERS */}
            {activeTab === "characters" && (
              <div className="pop-card p-6 space-y-4">
                <h2 className="font-display font-extrabold text-base">
                  2. Daftar Karakter & Kontak HP ({characters.length})
                </h2>
                <div className="flex flex-col sm:flex-row gap-2">
                  <input
                    type="text"
                    value={newCharName}
                    onChange={(e) => setNewCharName(e.target.value)}
                    placeholder="Nama Karakter (mis: Saka)"
                    className="pop-input flex-1 text-xs"
                  />
                  <input
                    type="text"
                    value={newCharHandle}
                    onChange={(e) => setNewCharHandle(e.target.value)}
                    placeholder="Username @handle"
                    className="pop-input flex-1 text-xs"
                  />
                  <button
                    type="button"
                    onClick={() => {
                      if (!newCharName.trim()) return;
                      const n = newCharName.trim();
                      const h =
                        newCharHandle.trim() ||
                        n.toLowerCase().replace(/\s+/g, "_");
                      setCharacters((prev) => [
                        ...prev,
                        { name: n, handle: h, role: "contact" },
                      ]);
                      setSceneSender(n);
                      setNewCharName("");
                      setNewCharHandle("");
                    }}
                    className="pop-btn-primary px-4 py-2 text-xs cursor-pointer"
                  >
                    + Karakter
                  </button>
                </div>

                <div className="space-y-2">
                  {characters.map((c, idx) => (
                    <div
                      key={idx}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="p-3 rounded-xl border flex items-center justify-between text-xs"
                    >
                      <div>
                        <span className="font-extrabold mr-2">{c.name}</span>
                        <span style={{ color: tokens.textSecondary }}>
                          @{c.handle}
                        </span>
                      </div>
                      <div className="flex items-center gap-2">
                        <button
                          type="button"
                          onClick={() => {
                            const next = characters.map((item, i) => ({
                              ...item,
                              role: i === idx ? "owner" : "contact",
                            }));
                            setCharacters(next);
                            setPhoneOwner(c.name);
                          }}
                          style={{
                            backgroundColor:
                              c.role === "owner"
                                ? tokens.accent
                                : tokens.surface,
                            color:
                              c.role === "owner" ? "#fff" : tokens.textPrimary,
                          }}
                          className="px-2.5 py-1 rounded-lg text-[11px] font-bold cursor-pointer"
                        >
                          {c.role === "owner"
                              ? "Pemilik HP (POV Kanan)"
                              : "Jadikan POV"}
                        </button>
                        {characters.length > 1 && (
                          <button
                            type="button"
                            onClick={() =>
                              setCharacters((prev) =>
                                prev.filter((_, i) => i !== idx)
                              )
                            }
                            style={{ color: tokens.danger }}
                            className="p-1 cursor-pointer"
                          >
                            <Trash2 className="w-3.5 h-3.5" />
                          </button>
                        )}
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            )}

            {/* TAB 3: WRITE STORY (SCENE LIST + STORY MAP + REORDER POSITION #X) */}
            {activeTab === "checkpoints" && (
              <div className="pop-card p-5 space-y-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <button
                      type="button"
                      onClick={() => setStoryMapMode(false)}
                      style={{
                        backgroundColor: !storyMapMode
                          ? tokens.accent
                          : tokens.surfaceAlt,
                        color: !storyMapMode ? "#fff" : tokens.textPrimary,
                      }}
                      className="px-3 py-1.5 rounded-xl text-xs font-extrabold cursor-pointer"
                    >
                      Daftar Adegan ({currentScenes.length})
                    </button>
                    <button
                      type="button"
                      onClick={() => setStoryMapMode(true)}
                      style={{
                        backgroundColor: storyMapMode
                          ? tokens.accent
                          : tokens.surfaceAlt,
                        color: storyMapMode ? "#fff" : tokens.textPrimary,
                      }}
                      className="px-3 py-1.5 rounded-xl text-xs font-extrabold cursor-pointer"
                    >
                      Story Map ({checkpoints.length} Checkpoint)
                    </button>
                  </div>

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
                          {
                            id: prev.length + 1,
                            title: newCpTitle.trim(),
                            scenes: [],
                          },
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

                {/* Checkpoint Pills */}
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
                      {cp.title.toLowerCase().includes("checkpoint") || cp.title.toLowerCase().includes("cp")
                        ? cp.title
                        : `CP #${cp.id || idx + 1}: ${cp.title}`}
                    </button>
                  ))}
                </div>

                {storyMapMode ? (
                  <div className="space-y-3 pt-2">
                    {checkpoints.map((cp, idx) => (
                      <div
                        key={idx}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="p-4 rounded-2xl border flex items-center justify-between"
                      >
                        <div>
                          <div
                            style={{ color: tokens.accent }}
                            className="text-[10px] font-extrabold uppercase"
                          >
                            NODE CHECKPOINT #{idx + 1}
                          </div>
                          <div className="text-sm font-extrabold">
                            {cp.title.toLowerCase().includes("checkpoint") || cp.title.toLowerCase().includes("cp")
                        ? cp.title
                        : `CP #${cp.id || idx + 1}: ${cp.title}`}
                          </div>
                          <div
                            style={{ color: tokens.textSecondary }}
                            className="text-xs"
                          >
                            {Array.isArray(cp.scenes) ? cp.scenes.length : 0}{" "}
                            adegan percakapan
                          </div>
                        </div>
                        <button
                          type="button"
                          onClick={() => {
                            setSelectedCpIdx(idx);
                            setStoryMapMode(false);
                          }}
                          className="pop-btn-primary px-3 py-1.5 text-xs cursor-pointer"
                        >
                          Edit Alur Ini
                        </button>
                      </div>
                    ))}
                  </div>
                ) : (
                  <>
                    {/* Quick Speaker Switcher + Composer */}
                    <form
                      onSubmit={(e) => handleAddScene(e)}
                      className="space-y-3 pt-3 border-t"
                      style={{ borderColor: tokens.border }}
                    >
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span className="text-[11px] font-bold mr-1">
                          1-Tap Speaker:
                        </span>
                        {characters.map((c, ci) => (
                          <button
                            key={ci}
                            type="button"
                            onClick={() => {
                              setSceneSender(c.name);
                              setSceneIsMe(c.role === "owner");
                            }}
                            style={{
                              backgroundColor:
                                sceneSender === c.name
                                  ? tokens.accent
                                  : tokens.surfaceAlt,
                              color:
                                sceneSender === c.name
                                  ? "#fff"
                                  : tokens.textPrimary,
                            }}
                            className="px-2.5 py-1 rounded-full text-[11px] font-bold cursor-pointer"
                          >
                            {c.name} {c.role === "owner" ? "(POV)" : ""}
                          </button>
                        ))}
                      </div>

                      <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                        <select
                          value={sceneType}
                          onChange={(e) => setSceneType(e.target.value)}
                          className="pop-input text-xs font-bold"
                        >
                          <option value="chat">Pesan Chat Otomatis</option>
                          <option value="reply_choices">Pilihan Balasan Pembaca (Branching)</option>
                          <option value="call">Panggilan Suara (Incoming Call)</option>
                          <option value="facetime">Video Call (FaceTime)</option>
                          <option value="post_on_x">Posting Cuitan di X / Twitter</option>
                          <option value="write_note">Catatan Rahasia (Apple Notes)</option>
                          <option value="open_instagram">Postingan Instagram</option>
                          <option value="bank">Transfer Bank / E-Wallet</option>
                          <option value="youtube">Video YouTube</option>
                          <option value="shopee">Status Paket Shopee</option>
                          <option value="narasi">Teks Narasi Interstisial</option>
                          <option value="note_unlock">Buka Kunci Catatan</option>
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

                      {/* Secondary Chat App Selector if Enabled */}
                      {secondaryChatApp !== "none" && (
                        <div className="flex items-center gap-2 text-xs">
                          <span className="font-bold text-[11px]">Aplikasi Adegan:</span>
                          <select
                            value={sceneApp}
                            onChange={(e) => setSceneApp(e.target.value)}
                            className="pop-input py-1 text-xs font-bold flex-1"
                          >
                            <option value="default">Aplikasi Utama ({chatApp})</option>
                            <option value={secondaryChatApp}>
                              Aplikasi Kedua ({secondaryChatApp})
                            </option>
                          </select>
                        </div>
                      )}

                      {/* Type-specific inputs */}
                      {sceneType === "reply_choices" && (
                        <div className="space-y-1">
                          <label className="text-[11px] font-bold text-amber-500">
                            Pilihan Balasan Pembaca (1 pilihan per baris):
                          </label>
                          <textarea
                            value={sceneChoices}
                            onChange={(e) => setSceneChoices(e.target.value)}
                            placeholder="Balas: Iya, aku masih di perpustakaan&#10;Balas: Maaf, aku sudah tidur..."
                            rows={2}
                            className="pop-input w-full text-xs font-medium"
                          />
                        </div>
                      )}

                      {sceneType === "post_on_x" && (
                        <div className="space-y-1">
                          <label className="text-[11px] font-bold text-sky-400">
                            Teks Awal Cuitan di X (Bisa diedit pembaca):
                          </label>
                          <input
                            type="text"
                            value={scenePostText}
                            onChange={(e) => setScenePostText(e.target.value)}
                            placeholder="Ketik teks cuitan X..."
                            className="pop-input w-full text-xs"
                          />
                        </div>
                      )}

                      {sceneType === "write_note" && (
                        <div className="space-y-1">
                          <label className="text-[11px] font-bold text-amber-400">
                            Isi Catatan Rahasia di Apple Notes:
                          </label>
                          <textarea
                            value={sceneNoteText}
                            onChange={(e) => setSceneNoteText(e.target.value)}
                            placeholder="Ketik catatan rahasia yang ditemukan pembaca..."
                            rows={2}
                            className="pop-input w-full text-xs"
                          />
                        </div>
                      )}

                      {/* Atmosphere & Hesitated Drafts Accordion */}
                      <div className="pt-1 space-y-2">
                        <button
                          type="button"
                          onClick={() => setShowAtmosphereConfig(!showAtmosphereConfig)}
                          className="text-[11px] font-bold flex items-center gap-1.5 opacity-80 hover:opacity-100 cursor-pointer"
                          style={{ color: tokens.accent }}
                        >
                          <span>{showAtmosphereConfig ? "▼ Tutup" : "► Buka"} Opsi Lanjutan: Scene Atmosphere & Type-and-Erase</span>
                        </button>

                        {showAtmosphereConfig && (
                          <div className="p-3.5 rounded-2xl border space-y-3 bg-black/5 dark:bg-white/5" style={{ borderColor: tokens.border }}>
                            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                              <div className="space-y-1">
                                <label className="text-[11px] font-bold">Transition Note (Teks Transisi)</label>
                                <input
                                  type="text"
                                  value={sceneAtmosphereText}
                                  onChange={(e) => setSceneAtmosphereText(e.target.value)}
                                  placeholder="mis: Tiga hari kemudian · Perpustakaan / 17:15"
                                  className="pop-input w-full text-xs"
                                />
                              </div>
                              <div className="space-y-1">
                                <label className="text-[11px] font-bold">Sound Effect (SFX)</label>
                                <select
                                  value={sceneAtmosphereSfx}
                                  onChange={(e) => setSceneAtmosphereSfx(e.target.value)}
                                  className="pop-input w-full text-xs"
                                >
                                  <option value="">Tanpa Efek Suara</option>
                                  <option value="ping">Ping / Notifikasi</option>
                                  <option value="typing">Typing Click (Ketikan Keyboard)</option>
                                  <option value="shutter">Camera Shutter (Foto)</option>
                                  <option value="call">Call Ringtone (Telepon)</option>
                                  <option value="chime">Chime / Melodi Positif</option>
                                </select>
                              </div>
                            </div>

                            <div className="space-y-1">
                              <label className="text-[11px] font-bold flex items-center gap-1.5">
                                <span>Type-and-Erase Drafts (Pesan Ragu/Dihapus)</span>
                                <span className="text-[9px] px-1.5 py-0.2 rounded bg-amber-500/15 text-amber-500 font-bold">Jeanverseis Feature</span>
                              </label>
                              <textarea
                                value={sceneDrafts}
                                onChange={(e) => setSceneDrafts(e.target.value)}
                                placeholder="Ketik draft pesan yang diketik lalu dihapus sebelum pesan asli terkirim... (1 draft per baris)&#10;misal: Aku kangen kamu banget&#10;misal: Bisa ketemu sebentar?"
                                rows={2}
                                className="pop-input w-full text-xs font-mono"
                              />
                            </div>
                          </div>
                        )}
                      </div>

                      <div className="flex gap-2">
                        <input
                          type="text"
                          value={sceneText}
                          onChange={(e) => setSceneText(e.target.value)}
                          placeholder="Ketik pesan chat / dialog telepon / teks lalu tekan Enter..."
                          className="pop-input flex-1 text-xs"
                        />
                        <button
                          type="submit"
                          className="pop-btn-primary px-4 py-2 text-xs flex items-center gap-1 cursor-pointer"
                        >
                          <Plus className="w-4 h-4" />
                          <span>Tambah</span>
                        </button>
                      </div>
                    </form>

                    {/* Reorderable Scene List with Position Number Jumper (#X) */}
                    <div className="space-y-2 max-h-96 overflow-y-auto pt-1">
                      {currentScenes.map((sc: any, sIdx: number) => (
                        <div
                          key={sIdx}
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                          }}
                          className="p-2.5 rounded-xl border flex items-center justify-between gap-2 text-xs"
                        >
                          <div className="flex items-center gap-2 min-w-0 flex-1">
                            {/* Jump to position input */}
                            <input
                              type="number"
                              min={1}
                              max={currentScenes.length}
                              value={sIdx + 1}
                              title="Ketik nomor urutan untuk memindahkan adegan ini"
                              onChange={(e) =>
                                handleMoveSceneToPosition(
                                  sIdx,
                                  Number(e.target.value)
                                )
                              }
                              className="w-12 px-1.5 py-1 rounded-lg border text-center font-extrabold text-[11px]"
                              style={{
                                borderColor: tokens.accent,
                                color: tokens.accent,
                              }}
                            />
                            <div className="truncate">
                              <strong
                                style={{ color: tokens.accent }}
                                className="uppercase mr-1.5"
                              >
                                [{sc.type}]
                              </strong>
                              <strong>{sc.sender}: </strong>
                              <span>{sc.text}</span>
                            </div>
                          </div>

                          <div className="flex items-center gap-1 shrink-0">
                            <button
                              type="button"
                              onClick={() =>
                                handleMoveSceneToPosition(
                                  sIdx,
                                  Math.max(1, sIdx)
                                )
                              }
                              title="Geser ke Atas"
                              className="p-1.5 rounded-lg hover:bg-white/10 cursor-pointer"
                            >
                              <ArrowUp className="w-3.5 h-3.5" />
                            </button>
                            <button
                              type="button"
                              onClick={() =>
                                handleMoveSceneToPosition(
                                  sIdx,
                                  Math.min(currentScenes.length, sIdx + 2)
                                )
                              }
                              title="Geser ke Bawah"
                              className="p-1.5 rounded-lg hover:bg-white/10 cursor-pointer"
                            >
                              <ArrowDown className="w-3.5 h-3.5" />
                            </button>
                            <button
                              type="button"
                              onClick={() => {
                                const next = [...checkpoints];
                                next[selectedCpIdx].scenes = next[
                                  selectedCpIdx
                                ].scenes.filter(
                                  (_: any, i: number) => i !== sIdx
                                );
                                setCheckpoints(next);
                              }}
                              style={{ color: tokens.danger }}
                              className="p-1.5 rounded-lg hover:bg-white/10 cursor-pointer"
                            >
                              <Trash2 className="w-3.5 h-3.5" />
                            </button>
                          </div>
                        </div>
                      ))}
                    </div>
                  </>
                )}
              </div>
            )}

            {/* TAB 4: APPS CONTENT (INSTAGRAM, X, NOTES, PHOTOS) */}
            {activeTab === "apps" && (
              <div className="space-y-5">
                {/* Instagram Posts */}
                <div className="pop-card p-5 space-y-3">
                  <div className="flex items-center gap-2">
                    <IosRealIcon appKey="instagram" size={28} />
                    <h3 className="font-display font-extrabold text-sm">
                      Postingan Instagram ({instaPosts.length})
                    </h3>
                  </div>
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
                            const url =
                              up.data?.public_url ||
                              up.data?.url ||
                              (up.data?.path ? resolveMediaUrl(up.data.path) : "");
                            if (up.success && url) {
                              setIgImage(url);
                              toast.success("Foto Instagram berhasil diunggah!");
                            } else {
                              toast.error(up.message || "Gagal mengunggah foto Instagram");
                            }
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
                            handle: igUser,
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
                      + Post IG
                    </button>
                  </div>
                </div>

                {/* X / Twitter Posts */}
                <div className="pop-card p-5 space-y-3">
                  <div className="flex items-center gap-2">
                    <IosRealIcon appKey="x" size={28} />
                    <h3 className="font-display font-extrabold text-sm">
                      Timeline X / Twitter ({xPosts.length})
                    </h3>
                  </div>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                    <input
                      type="text"
                      value={xName}
                      onChange={(e) => setXName(e.target.value)}
                      placeholder="Nama Tampilan"
                      className="pop-input text-xs"
                    />
                    <input
                      type="text"
                      value={xHandle}
                      onChange={(e) => setXHandle(e.target.value)}
                      placeholder="Username @handle"
                      className="pop-input text-xs"
                    />
                  </div>
                  <div className="flex gap-2">
                    <input
                      type="text"
                      value={xText}
                      onChange={(e) => setXText(e.target.value)}
                      placeholder="Isi cuitan X..."
                      className="pop-input flex-1 text-xs"
                    />
                    <button
                      type="button"
                      onClick={() => {
                        if (!xText.trim()) return;
                        setXPosts((prev) => [
                          ...prev,
                          {
                            name: xName,
                            handle: xHandle,
                            text: xText,
                            time: "Baru saja",
                            likes: 142,
                          },
                        ]);
                        setXText("");
                      }}
                      className="pop-btn-primary px-4 py-2 text-xs cursor-pointer"
                    >
                      + Tweet X
                    </button>
                  </div>
                </div>

                {/* Notes */}
                <div className="pop-card p-5 space-y-3">
                  <div className="flex items-center gap-2">
                    <IosRealIcon appKey="notes" size={28} />
                    <h3 className="font-display font-extrabold text-sm">
                      Catatan Pribadi HP ({notes.length})
                    </h3>
                  </div>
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
                          {
                            title: noteTitle || "Catatan",
                            content: noteBody,
                            body: noteBody,
                          },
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
                  <div className="flex items-center gap-2">
                    <IosRealIcon appKey="photos" size={28} />
                    <h3 className="font-display font-extrabold text-sm">
                      Galeri Foto HP ({photos.length})
                    </h3>
                  </div>
                  <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                    <input
                      type="text"
                      value={photoUrl}
                      onChange={(e) => setPhotoUrl(e.target.value)}
                      placeholder="URL Foto Galeri..."
                      className="pop-input w-full text-xs"
                    />
                    <input
                      type="text"
                      value={photoCaption}
                      onChange={(e) => setPhotoCaption(e.target.value)}
                      placeholder="Keterangan..."
                      className="pop-input w-full text-xs"
                    />
                    <button
                      type="button"
                      onClick={() => {
                        if (!photoUrl.trim()) return;
                        setPhotos((prev) => [
                          ...prev,
                          {
                            url: photoUrl,
                            image_url: photoUrl,
                            caption: photoCaption,
                          },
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

            {/* TAB 5: TEST RIG INFO */}
            {activeTab === "testrig" && (
              <div className="pop-card p-6 space-y-3">
                <h2 className="font-display font-extrabold text-base">
                  5. Simulator HP iOS 26 Interaktif Aktif!
                </h2>
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs leading-relaxed"
                >
                  Gunakan layar iPhone untuk menguji langsung Lockscreen Liquid
                  Glass, Passcode, WhatsApp/iMessage, Instagram, X, Notes,
                  Galeri, Checkpoint, dan Panggilan Masuk persis seperti yang
                  akan dirasakan Reader.
                </p>
              </div>
            )}
          </div>

          {/* Right Panel: Always-Live Interactive ModernPhonePlayer */}
          <div
            className={`${
              mobileViewMode === "editor" ? "hidden lg:block" : "block"
            } lg:col-span-5 pop-card p-4 lg:sticky lg:top-6 min-w-0`}
          >
            <div className="text-center text-xs font-extrabold pb-2">
              Live iOS 26 Phone Simulator Preview
            </div>
            <ModernPhonePlayer
              seriesId={seriesId}
              episodeId={episodeId}
              phoneConfig={buildPhoneConfigPayload()}
              auScript={buildAuScriptPayload()}
              isTestRig={true}
              onBack={() => {
                setActiveTab("lockscreen");
                setMobileViewMode("editor");
              }}
            />
          </div>
        </div>

        {showTemplateConfirm && (
          <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
            <div className="pop-card w-full max-w-md p-6 space-y-4">
              <h3 className="font-display font-extrabold text-base">
                Terapkan Template AU Modern?
              </h3>
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs leading-relaxed"
              >
                Tindakan ini akan mengganti naskah, adegan, karakter, passcode, dan pengaturan HP saat ini dengan contoh template lengkap.
              </p>
              <div className="flex justify-end gap-2 pt-1">
                <button
                  type="button"
                  onClick={() => setShowTemplateConfirm(false)}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="px-4 py-2 rounded-xl border text-xs font-bold cursor-pointer"
                >
                  Batal
                </button>
                <button
                  type="button"
                  onClick={confirmApplyModernTemplate}
                  className="pop-btn-primary px-4 py-2 text-xs font-extrabold cursor-pointer"
                >
                  Ya, Terapkan Template
                </button>
              </div>
            </div>
          </div>
        )}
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
