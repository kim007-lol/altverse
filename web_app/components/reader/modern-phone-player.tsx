"use client";

import React, { useEffect, useState, useRef } from "react";
import { useLanguageStore } from "@/lib/language-store";
import {
  Lock,
  Unlock,
  Phone,
  PhoneOff,
  Home,
  Wifi,
  Battery,
  Heart,
  ChevronLeft,
  ChevronRight,
  RotateCcw,
  Sun,
  Moon,
  Flame,
  Camera,
  Video,
  Send,
  User,
  CheckCheck,
  ShoppingBag,
  CreditCard,
  Play,
  Share2,
  Check,
  MessageCircle,
  Bookmark,
  Search,
  Plus,
  Grid,
  Film,
  MoreHorizontal,
  Repeat,
  Menu,
  Edit3,
  Compass,
  Flashlight,
  Smartphone,
  Mic,
  Users,
  Settings,
} from "lucide-react";
import { toast } from "sonner";
import {
  apiGet,
  apiPost,
  apiPut,
  parseJsonSafe,
  resolveMediaUrl,
  safeCssUrl,
} from "@/lib/api-client";
import { createFlowRuntime } from "@/lib/au-schema";
import { ModernStoryPlayer } from "./modern-story-player";
import {
  AppIcon,
  WhatsAppBackground,
  LineBackground,
  KakaoBackground,
  XBackground,
} from "@/components/reader/app-icons";

export type PhoneScreenState =
  | "lockscreen"
  | "passcode"
  | "homescreen"
  | "messages"
  | "instagram"
  | "x"
  | "notes"
  | "photos"
  | "safari"
  | "phone"
  | "weather"
  | "calendar"
  | "music"
  | "settings"
  | "call"
  | "facetime"
  | "bank"
  | "youtube"
  | "shopee"
  | "blackout";

/**
 * Built-in Web Audio API sound synthesizer for zero-latency, offline AU SFX.
 */
function playBuiltInSound(nameOrUrl?: string) {
  if (!nameOrUrl) return;
  const sfx = nameOrUrl.toLowerCase().trim();
  if (
    sfx.startsWith("http://") ||
    sfx.startsWith("https://") ||
    sfx.startsWith("/api/")
  ) {
    try {
      const audio = new Audio(nameOrUrl);
      audio.play().catch(() => {});
    } catch {}
    return;
  }
  try {
    const AudioCtx =
      window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    if (!AudioCtx) return;
    const ctx = new AudioCtx();
    const now = ctx.currentTime;

    if (sfx === "ping" || sfx === "notification") {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = "sine";
      osc.frequency.setValueAtTime(880, now);
      osc.frequency.exponentialRampToValueAtTime(1760, now + 0.15);
      gain.gain.setValueAtTime(0.3, now);
      gain.gain.exponentialRampToValueAtTime(0.01, now + 0.4);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.4);
    } else if (sfx === "typing" || sfx === "click") {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = "triangle";
      osc.frequency.setValueAtTime(1400, now);
      gain.gain.setValueAtTime(0.15, now);
      gain.gain.exponentialRampToValueAtTime(0.01, now + 0.04);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.04);
    } else if (sfx === "shutter" || sfx === "camera") {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = "square";
      osc.frequency.setValueAtTime(300, now);
      gain.gain.setValueAtTime(0.2, now);
      gain.gain.exponentialRampToValueAtTime(0.01, now + 0.08);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.08);
    } else if (sfx === "chime" || sfx === "success") {
      [523.25, 659.25, 783.99].forEach((freq, i) => {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = "sine";
        osc.frequency.setValueAtTime(freq, now + i * 0.08);
        gain.gain.setValueAtTime(0.2, now + i * 0.08);
        gain.gain.exponentialRampToValueAtTime(0.01, now + i * 0.08 + 0.3);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(now + i * 0.08);
        osc.stop(now + i * 0.08 + 0.3);
      });
    } else if (sfx === "call" || sfx === "ring") {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = "sine";
      osc.frequency.setValueAtTime(440, now);
      osc.frequency.setValueAtTime(480, now + 0.1);
      gain.gain.setValueAtTime(0.25, now);
      gain.gain.exponentialRampToValueAtTime(0.01, now + 0.6);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.6);
    }
  } catch {}
}

export function IosRealIcon({
  appKey,
  size = 54,
  badge = 0,
  locked = false,
}: {
  appKey: string;
  size?: number;
  badge?: number;
  locked?: boolean;
}) {
  return (
    <AppIcon
      appKey={appKey}
      size={size}
      badge={badge}
      locked={locked}
    />
  );
}

type LegacyStoryPayload = { phone: Record<string, unknown>; script: Record<string, unknown>; characters: unknown };

export function ModernPhonePlayer(props: { seriesId?: number; episodeId?: number; phoneConfig: any; auScript: any; episodeTitle?: string; fullScreen?: boolean; isTestRig?: boolean; modernPasscodeRequired?: boolean; legacyPasscodeRequired?: boolean; onBack?: () => void; onReaderDocumentLoaded?: (doc: any) => void; onLegacyStoryLoaded?: (story: LegacyStoryPayload) => void }) {
  const phone = parseJsonSafe<Record<string, any>>(props.phoneConfig, {});
  const script = parseJsonSafe<Record<string, any>>(props.auScript, {});
  if (!props.legacyPasscodeRequired && (props.modernPasscodeRequired || phone.format_version === 2 || script.flow?.scenes?.length)) return <ModernStoryPlayer {...props} phoneConfig={phone} auScript={script} />;
  return <LegacyModernPhonePlayer {...props} />;
}

export function LegacyModernPhonePlayer({
  seriesId,
  episodeId = 0,
  phoneConfig: rawConfig,
  auScript: rawScript,
  fullScreen = false,
  isTestRig = false,
  onBack,
  onReaderDocumentLoaded,
  legacyPasscodeRequired = false,
  onLegacyStoryLoaded,
}: {
  seriesId?: number;
  episodeId?: number;
  phoneConfig: any;
  auScript: any;
  fullScreen?: boolean;
  isTestRig?: boolean;
  onBack?: () => void;
  onReaderDocumentLoaded?: (doc: any) => void;
  legacyPasscodeRequired?: boolean;
  onLegacyStoryLoaded?: (story: LegacyStoryPayload) => void;
}) {
  const cfg = parseJsonSafe<Record<string, any>>(rawConfig, {});
  const script = parseJsonSafe<Record<string, any>>(rawScript, {});

  const dev = cfg.device || {};
  const storyClock = String(cfg.story_clock || dev.clock || "23:15");
  const storyDate = String(cfg.story_date || dev.date || "Sabtu, 4 November");
  const phoneOwner = String(dev.owner || cfg.phone_owner || cfg.owner || "Laras");
  const city = String(cfg.city || dev.city || "Jakarta");
  const weatherTemp = String(cfg.weather_temp || dev.weather_temp || "24°");
  const weatherCond = String(cfg.weather_cond || dev.weather_cond || "Hujan Ringan");
  const chatAppKey =
    String(cfg.chat_app || dev.chat_app || "whatsapp").toLowerCase() === "messages"
      ? "messages"
      : "whatsapp";
  const rawWallpaper = (Array.isArray(dev.wallpapers) && dev.wallpapers[0]) || cfg.wallpaper_url || dev.wallpaper_url || "";
  const wallpaperUrl = resolveMediaUrl(rawWallpaper);
  const passcode = String(dev.passcode || cfg.passcode || "").trim();
  const hasPasscode = legacyPasscodeRequired || Boolean(cfg.has_passcode || passcode.length > 0);
  const passcodeLength = Math.max(
    4,
    Number(cfg.passcode_length || passcode.length || 4)
  );
  const passcodeClue = String(
    cfg.passcode_clue ||
      cfg.device?.passcode_clue ||
      dev.passcode_clue ||
      "Petunjuk ada di bio Instagram atau tanggal penting cerita"
  );
  const appStatus: Record<string, string> =
    cfg.app_status && typeof cfg.app_status === "object"
      ? cfg.app_status
      : {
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
          settings: "active",
        };

  const instaPosts: any[] = Array.isArray(cfg.instagram_posts)
    ? cfg.instagram_posts
    : [];
  const xPosts: any[] = Array.isArray(cfg.x_posts) ? cfg.x_posts : [];
  const notes: any[] = Array.isArray(cfg.notes) ? cfg.notes : [];
  const photos: any[] = Array.isArray(cfg.photos) ? cfg.photos : [];
  const checkpoints: any[] = Array.isArray(script.checkpoints)
    ? script.checkpoints
    : [];

  const secondaryChatAppKey = String(cfg.secondary_chat_app || "").toLowerCase();
  const allowReaderName = Boolean(cfg.allow_reader_name);

  const formatTemp = (t: string) => {
    if (!t) return "24°";
    const cleaned = t.trim();
    return cleaned.endsWith("°") ? cleaned : `${cleaned}°`;
  };

  const rawCharacters = cfg.characters || script.characters || cfg.device?.characters;
  const characterMap = React.useMemo(() => {
    const map = new Map<string, { id: string; name: string; avatar?: string; role?: string }>();
    if (Array.isArray(rawCharacters)) {
      for (const c of rawCharacters) {
        if (!c) continue;
        const id = String(c.id || c.name || "").toLowerCase();
        const name = String(c.name || c.id || "");
        const item = { id: c.id || name, name, avatar: c.avatar || c.avatar_url, role: c.role };
        if (id) map.set(id, item);
        map.set(name.toLowerCase(), item);
      }
    } else if (rawCharacters && typeof rawCharacters === "object") {
      for (const [key, val] of Object.entries(rawCharacters as Record<string, any>)) {
        if (!val) continue;
        const id = key.toLowerCase();
        const name = String(val.name || key);
        const item = { id: val.id || key, name, avatar: val.avatar || val.avatar_url, role: val.role };
        map.set(id, item);
        map.set(name.toLowerCase(), item);
      }
    }
    return map;
  }, [rawCharacters]);

  const resolveCharacterName = (keyOrName?: string) => {
    if (!keyOrName) return "";
    const found = characterMap.get(keyOrName.toLowerCase());
    return found?.name || keyOrName;
  };

  // Dokumen formatVersion 2 boleh memakai flow (adegan bercabang) alih-alih
  // checkpoint. Runtime-nya sengaja dipisah ke lib/au-schema supaya perilakunya
  // bisa diuji tanpa merender UI, dan supaya identik dengan versi Dart.
  const flowRuntime = React.useMemo(() => createFlowRuntime(script), [script]);
  const hasFlow = !flowRuntime.usesLegacyCheckpoints;

  const storageKey = `au_modern_state_${seriesId || 0}_${episodeId || 0}`;

  const isId = useLanguageStore((s) => s.locale) === "id";
  const [screen, setScreen] = useState<PhoneScreenState>("lockscreen");
  const [enteredPin, setEnteredPin] = useState("");
  const [unlockedPin, setUnlockedPin] = useState(!hasPasscode);
  const [activeCheckpointIdx, setActiveCheckpointIdx] = useState(0);
  const [revealedCount, setRevealedCount] = useState(1);
  const [unlockedNotes, setUnlockedNotes] = useState<string[]>([]);
  const [selectedReplyByScene, setSelectedReplyByScene] = useState<
    Record<number, string>
  >({});
  const [callAccepted, setCallAccepted] = useState(false);
  const [isDarkAppearance, setIsDarkAppearance] = useState(
    String(cfg.appearance || "dark") !== "light"
  );
  const [showRestartConfirm, setShowRestartConfirm] = useState(false);
  // Balasan yang ditulis penulis untuk pilihan yang baru diambil. Dikosongkan
  // setiap kali adegan berpindah supaya tidak menumpuk.
  const [flowResponses, setFlowResponses] = useState<
    { text: string; sender: string }[]
  >([]);
  const [hydrated, setHydrated] = useState(false);

  // AU Modern additions: Atmosphere, Reader Persona & Type-and-Erase
  const [readerName, setReaderName] = useState(() => {
    if (typeof window !== "undefined") {
      return localStorage.getItem("altverse_reader_name") || "Kamu";
    }
    return "Kamu";
  });
  const [showReaderNameModal, setShowReaderNameModal] = useState(false);
  const [atmosphereActive, setAtmosphereActive] = useState<{
    transitionText: string;
    soundEffect?: string;
  } | null>(null);

  const [postComposerText, setPostComposerText] = useState("");
  const [liveXPosts, setLiveXPosts] = useState<any[]>(xPosts);
  const [typeAndEraseText, setTypeAndEraseText] = useState<string | null>(null);

  // iOS Realism Sub-Views & Instagram/Messages State
  const [messagesSubView, setMessagesSubView] = useState<"list" | "chat">("chat");
  const [messagesSearch, setMessagesSearch] = useState("");
  const [instagramTab, setInstagramTab] = useState<"feed" | "reels" | "direct" | "search" | "profile">("feed");
  const [activeIgDmChat, setActiveIgDmChat] = useState<string | null>(null);
  const [likedPosts, setLikedPosts] = useState<Record<string | number, boolean>>({});
  const [bookmarkedPosts, setBookmarkedPosts] = useState<Record<string | number, boolean>>({});
  const [showInAppBanner, setShowInAppBanner] = useState(true);
  const [activeStoryModal, setActiveStoryModal] = useState<{ name: string; avatar: string; image?: string } | null>(null);
  const [selectedPhotoPreview, setSelectedPhotoPreview] = useState<string | null>(null);
  const [showNotificationCenter, setShowNotificationCenter] = useState(false);
  const [flashlightActive, setFlashlightActive] = useState(false);

  useEffect(() => {
    setLiveXPosts(xPosts);
  }, [xPosts]);

  useEffect(() => {
    if (!atmosphereActive) return;
    const timer = setTimeout(() => {
      setAtmosphereActive(null);
    }, 2600);
    return () => clearTimeout(timer);
  }, [atmosphereActive]);

  const interpolate = (text?: string | null): string => {
    if (!text) return "";
    return String(text)
      .replace(/\{\{reader_name\}\}/gi, readerName)
      .replace(/\{reader_name\}/gi, readerName)
      .replace(/\{\{name\}\}/gi, readerName)
      .replace(/\{name\}/gi, readerName);
  };

  const currentCheckpoint = checkpoints[activeCheckpointIdx] ?? {
    title: "Checkpoint 1",
    scenes: Array.isArray(script.blocks) ? script.blocks : [],
  };

  // Mode flow: adegan aktif berasal dari runtime, dan "scenes" berisi satu
  // adegan itu saja supaya jalur render yang sudah ada tetap dipakai tanpa
  // perubahan. Mode checkpoint lama tetap memakai daftar scenes seperti biasa.
  const flowScene = hasFlow ? flowRuntime.current : null;
  const flowSceneList: any[] = flowScene ? [flowScene] : [];

  const scenes: any[] = hasFlow
    ? flowSceneList
    : Array.isArray(currentCheckpoint?.scenes)
    ? currentCheckpoint.scenes
    : [];

  // Studio mounts before its config loads. Re-test a new PIN/episode without
  // remounting on every draft edit or touching persisted reader progress.
  useEffect(() => {
    if (!isTestRig) return;
    setScreen("lockscreen");
    setEnteredPin("");
    setUnlockedPin(!hasPasscode);
  }, [isTestRig, storageKey, passcode, hasPasscode]);

  // Load saved reader state on mount
  useEffect(() => {
    if (isTestRig || typeof window === "undefined") {
      setHydrated(true);
      return;
    }
    try {
      const raw = window.localStorage.getItem(storageKey);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (!legacyPasscodeRequired && parsed.screen) setScreen(parsed.screen as PhoneScreenState);
        if (!legacyPasscodeRequired && typeof parsed.unlockedPin === "boolean") {
          setUnlockedPin(parsed.unlockedPin);
        }
        if (typeof parsed.activeCheckpointIdx === "number") {
          setActiveCheckpointIdx(parsed.activeCheckpointIdx);
        }
        if (typeof parsed.revealedCount === "number") {
          setRevealedCount(Math.max(1, parsed.revealedCount));
        }
        if (Array.isArray(parsed.unlockedNotes)) {
          setUnlockedNotes(parsed.unlockedNotes);
        }
        if (parsed.selectedReplyByScene) {
          setSelectedReplyByScene(parsed.selectedReplyByScene);
        }
        if (typeof parsed.isDarkAppearance === "boolean") {
          setIsDarkAppearance(parsed.isDarkAppearance);
        }
      } else if (seriesId && episodeId) {
        try {
          if (!seriesId || !episodeId) return;
    const req = apiGet(`reader/series/${seriesId}/episodes/${episodeId}/au-progress?by=id`);
          if (req && typeof req.then === "function") {
            req
              .then((res: any) => {
                const st = res?.data?.au_state;
                if (!st || typeof st !== "object") return;
                const savedScreen = st.phone_screen || st.active_app;
                if (!legacyPasscodeRequired && typeof savedScreen === "string" && savedScreen) {
                  setScreen(savedScreen as PhoneScreenState);
                }
                if (!legacyPasscodeRequired && typeof st.pin_unlocked === "boolean") {
                  setUnlockedPin(st.pin_unlocked);
                }
                if (typeof st.checkpoint_idx === "number") {
                  setActiveCheckpointIdx(st.checkpoint_idx);
                }
                if (typeof st.revealed_messages === "number") {
                  setRevealedCount(Math.max(1, st.revealed_messages));
                }
                if (Array.isArray(st.unlocked_notes)) {
                  setUnlockedNotes(st.unlocked_notes);
                }
              })
              .catch(() => {});
          }
        } catch {
          // ignore offline or unauthenticated state
        }
      }
    } catch {
      // ignore
    }
    setHydrated(true);
  }, [storageKey, isTestRig, legacyPasscodeRequired, seriesId, episodeId]);

  // Persist reader state automatically
  useEffect(() => {
    if (!hydrated || isTestRig || (legacyPasscodeRequired && !unlockedPin) || typeof window === "undefined") return;
    try {
      window.localStorage.setItem(
        storageKey,
        JSON.stringify({
          screen,
          unlockedPin,
          activeCheckpointIdx,
          revealedCount,
          unlockedNotes,
          selectedReplyByScene,
          isDarkAppearance,
        })
      );
    } catch {
      // ignore
    }
  }, [
    hydrated,
    isTestRig,
    legacyPasscodeRequired,
    storageKey,
    screen,
    unlockedPin,
    activeCheckpointIdx,
    revealedCount,
    unlockedNotes,
    selectedReplyByScene,
    isDarkAppearance,
  ]);

  // Sinkronkan posisi baca ke server supaya pembaca yang berpindah perangkat
  // melanjutkan dari titik yang sama. State lokal di atas tetap jalur utama
  // supaya membaca tidak pernah tersendat jaringan, jadi efek ini sengaja
  // diberi jeda dan menelan galat.
  useEffect(() => {
    if (!hydrated || isTestRig || (legacyPasscodeRequired && !unlockedPin) || typeof window === "undefined") return;
    if (!seriesId) return;
    const timer = window.setTimeout(() => {
      void apiPut(`reader/series/${seriesId}/episodes/${episodeId ?? 0}/au-progress?by=id`, {
        mode: "modern",
        checkpoint_idx: activeCheckpointIdx,
        revealed_messages: revealedCount,
        pin_unlocked: unlockedPin,
        phone_screen: screen,
        active_app: screen,
        unlocked_notes: unlockedNotes,
      }).catch(() => {
        // Jaringan bermasalah tidak boleh mengganggu pembaca.
      });
    }, 1500);
    return () => window.clearTimeout(timer);
  }, [
    hydrated,
    isTestRig,
    legacyPasscodeRequired,
    seriesId,
    episodeId,
    activeCheckpointIdx,
    revealedCount,
    unlockedPin,
    screen,
    unlockedNotes,
  ]);

  const handleRestartFromBeginning = () => {
    setScreen("lockscreen");
    setEnteredPin("");
    setUnlockedPin(!hasPasscode);
    setActiveCheckpointIdx(0);
    setRevealedCount(1);
    setUnlockedNotes([]);
    setSelectedReplyByScene({});
    setCallAccepted(false);
    setShowRestartConfirm(false);
    if (!isTestRig && typeof window !== "undefined") {
      window.localStorage.removeItem(storageKey);
    }
    toast.success(isId ? "Simulasi HP diulang dari awal." : "Phone simulation restarted from the beginning.");
  };

  const handleUnlockAttempt = async (candidate: string) => {
    if (!hasPasscode) {
      setUnlockedPin(true);
      setScreen("homescreen");
      return;
    }
    if (isTestRig && passcode && candidate === passcode) {
      setUnlockedPin(true);
      setScreen("homescreen");
      toast.success(isId ? "PIN Benar! Layar HP terbuka." : "Correct PIN! Phone unlocked.");
      return;
    }
    if (seriesId) {
      try {
        const res = await apiPost(`reader/series/${seriesId}/verify-passcode`, {
          passcode: candidate,
          episode_id: episodeId,
        });
        if (res.success && res.data?.valid) {
          if (legacyPasscodeRequired) {
            const phone = parseJsonSafe<LegacyStoryPayload["phone"] | null>(res.data.phone_config, null);
            const story = parseJsonSafe<LegacyStoryPayload["script"] | null>(res.data.au_script, null);
            if (!phone || !story || !onLegacyStoryLoaded) {
              setEnteredPin("");
              toast.error(isId ? "Cerita belum berhasil dimuat. Coba lagi." : "Unable to load story yet. Please try again.");
              return;
            }
            onLegacyStoryLoaded({ phone, script: story, characters: res.data.characters });
          } else if (res.data.reader_document) {
            onReaderDocumentLoaded?.(res.data.reader_document);
          }
          setUnlockedPin(true);
          setScreen("homescreen");
          toast.success(isId ? "PIN benar. Cerita berhasil dibuka." : "Correct PIN. Story unlocked.");
          return;
        }
        toast.error(isId ? "PIN belum cocok. Periksa petunjuk lalu coba lagi." : "Incorrect PIN. Check the hint and try again.");
      } catch {
        toast.error(isId ? "Cerita belum berhasil dimuat. Periksa koneksi lalu coba lagi." : "Unable to load story. Check your connection and try again.");
      }
    }
    if (!seriesId) toast.error(isId ? "Episode belum siap diverifikasi." : "Episode is not ready for verification yet.");
    setEnteredPin("");
  };

  const handlePinDigit = (digit: string) => {
    const next = (enteredPin + digit).slice(0, passcodeLength);
    setEnteredPin(next);
    if (next.length === passcodeLength) {
      handleUnlockAttempt(next);
    }
  };

  const openApp = (app: PhoneScreenState, key: string) => {
    if (appStatus[key] === "locked" && !unlockedPin) {
      toast.info(isId ? "Aplikasi ini dikunci dengan PIN!" : "This app is locked with a PIN!");
      setScreen("passcode");
      return;
    }
    setScreen(app);
  };

  const runDraftsAnimation = (drafts: string[]) => {
    if (!drafts || drafts.length === 0) return;
    let step = 0;
    const playStep = () => {
      if (step >= drafts.length) {
        setTypeAndEraseText(null);
        return;
      }
      const draft = interpolate(drafts[step]);
      setTypeAndEraseText(draft);
      playBuiltInSound("typing");
      setTimeout(() => {
        setTypeAndEraseText("");
        playBuiltInSound("click");
        setTimeout(() => {
          step++;
          playStep();
        }, 300);
      }, 1000);
    };
    playStep();
  };

  const applySceneEffects = (sceneObj: any) => {
    if (!sceneObj) return;

    // 1. Atmosphere Transition & SFX
    if (sceneObj.atmosphere?.transition_text || sceneObj.atmosphere?.sound_effect) {
      setAtmosphereActive({
        transitionText: interpolate(sceneObj.atmosphere.transition_text) || "Transisi Adegan...",
        soundEffect: sceneObj.atmosphere.sound_effect,
      });
      playBuiltInSound(sceneObj.atmosphere.sound_effect);
    }

    // 2. Type-and-Erase Anxious Drafts
    if (Array.isArray(sceneObj.drafts) && sceneObj.drafts.length > 0) {
      runDraftsAnimation(sceneObj.drafts);
    }

    // 3. Screen Switch for Dedicated Scene Types
    const st = String(sceneObj.type || sceneObj.scene_type || "chat").toLowerCase();
    if (st === "call" || st === "incoming_call") {
      setCallAccepted(false);
      setScreen("call");
      playBuiltInSound("call");
    } else if (st === "facetime") {
      setCallAccepted(false);
      setScreen("facetime");
      playBuiltInSound("call");
    } else if (st === "post_on_x") {
      setPostComposerText(interpolate(sceneObj.post_text || sceneObj.text || ""));
      setScreen("x");
    } else if (st === "write_note") {
      setScreen("notes");
    } else if (st === "open_instagram") {
      setScreen("instagram");
    } else if (st === "bank") {
      setScreen("bank");
    } else if (st === "youtube") {
      setScreen("youtube");
    } else if (st === "shopee") {
      setScreen("shopee");
    } else if (st === "note_unlock") {
      const nid = String(sceneObj.note_id || "1");
      if (!unlockedNotes.includes(nid)) {
        setUnlockedNotes((prev) => [...prev, nid]);
      }
    } else if (st === "ending" || st === "blackout") {
      setScreen("blackout");
    }
  };

  const advanceScene = () => {
    // Mode flow: maju lewat runtime. Adegan ending menutup cerita; selain itu
    // runtime mengikuti field next. Ini tidak menyentuh jalur checkpoint.
    if (hasFlow) {
      if (flowRuntime.isFinished || flowRuntime.current.type === "ending") {
        setScreen("blackout");
        return;
      }
      flowRuntime.advance();
      setFlowResponses([]);
      setRevealedCount(1);
      const next = flowRuntime.current;
      applySceneEffects(next);
      return;
    }

    if (revealedCount < scenes.length) {
      const nextIdx = revealedCount;
      const nextScene = scenes[nextIdx];
      setRevealedCount(nextIdx + 1);
      applySceneEffects(nextScene);
    } else if (activeCheckpointIdx < checkpoints.length - 1) {
      setActiveCheckpointIdx((i) => i + 1);
      setRevealedCount(1);
      const nextCp = checkpoints[activeCheckpointIdx + 1];
      if (nextCp?.scenes?.[0]) {
        applySceneEffects(nextCp.scenes[0]);
      }
      toast.success("Melanjutkan ke Checkpoint berikutnya...");
    }
  };

  const visibleScenes = scenes.slice(0, Math.min(revealedCount, scenes.length));
  const callScene =
    visibleScenes.find((s) => s?.type === "call") ||
    scenes.find((s) => s?.type === "call");
  const blackoutScene =
    visibleScenes.find(
      (s) => s?.type === "blackout" || s?.type === "ending"
    ) || scenes.find((s) => s?.type === "blackout" || s?.type === "ending");

  const unreadChatCount = Math.max(0, scenes.length - revealedCount);

  const allHomeApps: {
    key: string;
    iconKey: string;
    label: string;
    target: PhoneScreenState;
    badge?: number;
  }[] = [
    {
      key: "messages",
      iconKey: chatAppKey,
      label: chatAppKey === "whatsapp" ? "WhatsApp" : "Messages",
      target: "messages",
      badge: unreadChatCount,
    },
    {
      key: "instagram",
      iconKey: "instagram",
      label: "Instagram",
      target: "instagram",
      badge: instaPosts.length,
    },
    {
      key: "x",
      iconKey: "x",
      label: "X",
      target: "x",
      badge: xPosts.length,
    },
    {
      key: "notes",
      iconKey: "notes",
      label: "Notes",
      target: "notes",
      badge: notes.length,
    },
    {
      key: "photos",
      iconKey: "photos",
      label: "Photos",
      target: "photos",
      badge: photos.length,
    },
    {
      key: "safari",
      iconKey: "safari",
      label: "Checkpoints",
      target: "safari",
      badge: checkpoints.length > 1 ? checkpoints.length : 0,
    },
    {
      key: "weather",
      iconKey: "weather",
      label: "Weather",
      target: "weather",
    },
    {
      key: "calendar",
      iconKey: "calendar",
      label: "Calendar",
      target: "calendar",
    },
    {
      key: "music",
      iconKey: "music",
      label: "Music",
      target: "music",
    },
    {
      key: "settings",
      iconKey: "settings",
      label: "Settings",
      target: "settings",
    },
  ];
  const homeApps = allHomeApps.filter((a) => appStatus[a.key] !== "hidden");

  return (
    <div
      className={
        fullScreen
          ? "w-full h-dvh bg-black flex flex-col items-center justify-between overflow-hidden select-none"
          : "flex flex-col items-center py-2 select-none"
      }
    >
      {/* ── Separate Reader Toolbar (Outside Phone Viewport) ── */}
      <div className="w-full max-w-[385px] sm:max-w-[420px] px-3 py-1.5 mb-1.5 flex items-center justify-between text-xs select-none shrink-0 z-40">
        <button
          type="button"
          onClick={() => {
            if (onBack) {
              onBack();
              return;
            }
            if (seriesId) {
              window.location.href = `/series/${seriesId}`;
              return;
            }
            // history.back() tanpa entri sebelumnya (tab baru/deep link)
            // tidak melakukan apa-apa, jadi sediakan rute aman terakhir.
            if (window.history.length > 1) {
              window.history.back();
              return;
            }
            window.location.href = "/";
          }}
          className="flex items-center gap-1.5 px-3 py-1.5 rounded-full bg-zinc-900 hover:bg-zinc-800 text-zinc-300 hover:text-white transition cursor-pointer border border-zinc-700/60 shadow-sm"
        >
          <ChevronLeft className="w-4 h-4 text-zinc-400" />
          <span className="font-bold text-[11px]">Keluar Cerita</span>
        </button>

        <div className="flex items-center gap-1.5 px-3 py-1 rounded-full bg-zinc-900/80 border border-zinc-800 text-[11px] font-medium text-zinc-400">
          <Smartphone className="w-3.5 h-3.5 text-zinc-400" />
          <span>Simulasi HP</span>
        </div>

        <button
          type="button"
          onClick={() => setShowRestartConfirm(true)}
          className="flex items-center gap-1.5 px-3 py-1.5 rounded-full bg-zinc-900 hover:bg-zinc-800 text-zinc-300 hover:text-rose-400 transition cursor-pointer border border-zinc-700/60 shadow-sm"
          title="Ulangi dari Awal"
        >
          <RotateCcw className="w-3.5 h-3.5 text-zinc-400" />
          <span className="font-bold text-[11px]">Reset</span>
        </button>
      </div>

      {/* iPhone 16 Pro / iOS 26 Viewport */}
      <div
        className={
          fullScreen
            ? "w-full max-w-[460px] h-full flex-1 bg-zinc-950 text-white flex flex-col relative overflow-hidden"
            : "w-full max-w-[385px] h-[740px] rounded-[46px] border-[7px] border-zinc-800 bg-zinc-950 text-white shadow-2xl overflow-hidden flex flex-col relative"
        }
      >
        {/* Top Status Bar & Dynamic Island (Pure Apple iOS Realism - Click to open Notification Center!) */}
        <div className="px-6 pt-3 pb-2 flex items-center justify-between text-white z-30 bg-black/60 backdrop-blur-xl border-b border-white/5 relative shrink-0 select-none">
          {/* Left: Clock Only in clean SF Pro Typography */}
          <div className="text-[14px] font-bold tracking-tight text-white drop-shadow-xs min-w-[50px]">
            {storyClock}
          </div>

          {/* Authentic Dynamic Island Capsule (Click to pull down Notification Center!) */}
          <div
            onClick={() => setShowNotificationCenter((prev) => !prev)}
            title="Tarik / Ketuk untuk Buka Notification Center"
            className="w-[118px] h-[28px] bg-black rounded-full shadow-md flex items-center justify-between px-3 relative border border-white/10 overflow-hidden shrink-0 cursor-pointer active:scale-95 transition hover:border-white/20"
          >
            {callScene ? (
              <>
                <div className="flex items-center gap-1.5">
                  <span className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse" />
                  <Phone className="w-3 h-3 text-emerald-400" />
                </div>
                <div className="flex items-center gap-0.5">
                  <span className="w-0.5 h-2.5 bg-emerald-400 animate-pulse" />
                  <span className="w-0.5 h-4 bg-emerald-400 animate-pulse delay-75" />
                  <span className="w-0.5 h-2 bg-emerald-400 animate-pulse delay-150" />
                </div>
              </>
            ) : (
              <>
                <div className="w-2 h-2 rounded-full bg-zinc-900" />
                <div className="w-2.5 h-2.5 rounded-full bg-[#050510] border border-zinc-800 flex items-center justify-center">
                  <div className="w-1 h-1 rounded-full bg-[#0a1020]" />
                </div>
              </>
            )}
          </div>

          {/* Right: Cellular Signal + 5G + Real iOS Battery Icon */}
          <div className="flex items-center justify-end gap-1.5 text-white min-w-[50px]">
            {/* 4-bar Cellular Signal */}
            <svg viewBox="0 0 17 12" className="w-4 h-3 fill-white">
              <rect x="0" y="9" width="3" height="3" rx="0.8" />
              <rect x="4.5" y="6" width="3" height="6" rx="0.8" />
              <rect x="9" y="3" width="3" height="9" rx="0.8" />
              <rect x="13.5" y="0" width="3" height="12" rx="0.8" />
            </svg>
            <span className="text-[10px] font-black tracking-tight leading-none text-white/95">5G</span>
            {/* Real Apple Battery Pill */}
            <div className="flex items-center">
              <div className="w-[23px] h-[11.5px] rounded-[3.5px] border border-white/70 p-[1.5px] flex items-center justify-center relative bg-white/10">
                <span className="text-[7.5px] font-black leading-none text-white tracking-tighter text-center">81</span>
              </div>
              <div className="w-[1.5px] h-[4px] bg-white/60 rounded-r-xs" />
            </div>
          </div>
        </div>

        {/* iOS Pull-Down Notification Center / Cover Sheet */}
        {showNotificationCenter && (
          <div className="absolute inset-0 z-50 bg-black/85 backdrop-blur-3xl flex flex-col justify-between p-5 text-white animate-in slide-in-from-top duration-300 select-none">
            {/* Top Close / Dismiss Pill */}
            <div className="flex flex-col items-center gap-2">
              <button
                type="button"
                onClick={() => setShowNotificationCenter(false)}
                className="w-12 h-1.5 rounded-full bg-white/40 hover:bg-white cursor-pointer transition"
                title="Tutup Notification Center"
              />
              <div className="flex items-center gap-1.5 text-xs font-semibold text-white/80 mt-2">
                <Lock className="w-3.5 h-3.5" />
                <span>{storyDate || "Senin, 9 November"}</span>
              </div>
              <div className="text-6xl font-black tracking-tighter text-white">
                {storyClock}
              </div>
            </div>

            {/* Notification Stack */}
            <div className="flex-1 overflow-y-auto my-4 space-y-2.5">
              <div className="flex items-center justify-between text-xs font-bold text-zinc-400 px-1">
                <span>NOTIFIKASI MASUK</span>
                <button
                  type="button"
                  onClick={() => setShowNotificationCenter(false)}
                  className="text-sky-400 hover:text-sky-300 text-xs"
                >
                  Tutup
                </button>
              </div>

              {/* Notification Card 1 (Latest Scene/Message) */}
              <div
                onClick={() => {
                  setShowNotificationCenter(false);
                  setScreen("messages");
                  setMessagesSubView("chat");
                }}
                className="p-3.5 rounded-2xl bg-white/10 hover:bg-white/15 backdrop-blur-xl border border-white/15 shadow-xl flex items-start gap-3 cursor-pointer transition active:scale-[0.99]"
              >
                <div className="relative shrink-0">
                  <div className="w-10 h-10 rounded-full overflow-hidden bg-zinc-800 border border-white/20">
                    <img
                      src={
                        resolveMediaUrl(scenes[0]?.avatar) ||
                        "https://images.unsplash.com/photo-1544005313-94ddf0286df2?auto=format&fit=crop&w=200&q=80"
                      }
                      alt="Avatar"
                      className="w-full h-full object-cover"
                    />
                  </div>
                  <div className="absolute -bottom-1 -right-1 w-4.5 h-4.5 rounded-full overflow-hidden bg-[#25D366] border-2 border-black flex items-center justify-center">
                    <IosRealIcon appKey={chatAppKey} size={14} />
                  </div>
                </div>

                <div className="min-w-0 flex-1">
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-white truncate">
                      {resolveCharacterName(scenes[0]?.sender) || phoneOwner || "Klara"}
                    </span>
                    <span className="text-[10px] text-zinc-400">now</span>
                  </div>
                  <div className="text-xs text-zinc-200 mt-0.5 line-clamp-2 leading-relaxed">
                    {interpolate(scenes[0]?.text || "Kamu, tolong balas pesan ini secepatnya. Ada yang mengikutiku.")}
                  </div>
                </div>
              </div>

              {/* Notification Card 2 (Instagram update) */}
              <div
                onClick={() => {
                  setShowNotificationCenter(false);
                  setScreen("instagram");
                }}
                className="p-3.5 rounded-2xl bg-white/10 hover:bg-white/15 backdrop-blur-xl border border-white/15 shadow-xl flex items-start gap-3 cursor-pointer transition active:scale-[0.99]"
              >
                <div className="w-10 h-10 rounded-full overflow-hidden shrink-0 flex items-center justify-center">
                  <IosRealIcon appKey="instagram" size={38} />
                </div>
                <div className="min-w-0 flex-1">
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-white">Instagram</span>
                    <span className="text-[10px] text-zinc-400">1h ago</span>
                  </div>
                  <div className="text-xs text-zinc-200 mt-0.5 line-clamp-2 leading-relaxed">
                    park.jihoon membagikan postingan baru. Ketuk untuk melihat.
                  </div>
                </div>
              </div>
            </div>

            {/* Bottom Quick Controls & Close Indicator */}
            <div className="space-y-4">
              <div className="flex items-center justify-between px-2">
                <button
                  type="button"
                  onClick={() => setFlashlightActive((f) => !f)}
                  className={`w-12 h-12 rounded-full backdrop-blur-xl border border-white/20 flex items-center justify-center cursor-pointer transition shadow-lg ${
                    flashlightActive
                      ? "bg-white text-black"
                      : "bg-black/40 text-white hover:bg-black/60"
                  }`}
                >
                  <Flashlight className="w-5 h-5" />
                </button>

                <button
                  type="button"
                  onClick={() => setShowNotificationCenter(false)}
                  className="text-xs font-semibold text-white/90 drop-shadow"
                >
                  Swipe up to close
                </button>

                <button
                  type="button"
                  onClick={() => {
                    setShowNotificationCenter(false);
                    openApp("photos", "photos");
                  }}
                  className="w-12 h-12 rounded-full bg-black/40 hover:bg-black/60 backdrop-blur-xl border border-white/20 flex items-center justify-center text-white cursor-pointer transition shadow-lg"
                >
                  <Camera className="w-5 h-5" />
                </button>
              </div>

              {/* Close Home Bar */}
              <div
                onClick={() => setShowNotificationCenter(false)}
                className="py-1 flex justify-center cursor-pointer group"
              >
                <div className="w-36 h-1.5 rounded-full bg-white/80 group-hover:bg-white group-active:scale-95 transition shadow-sm" />
              </div>
            </div>
          </div>
        )}

        {/* Floating In-App Notification Banner (Below Dynamic Island) */}
        {unreadChatCount > 0 && showInAppBanner && screen !== "lockscreen" && screen !== "passcode" && screen !== "messages" && (
          <div className="absolute top-12 left-3 right-3 z-40 animate-in slide-in-from-top-4 duration-300">
            <div
              onClick={() => {
                setScreen("messages");
                setMessagesSubView("chat");
              }}
              className="p-3 rounded-2xl bg-zinc-900/90 hover:bg-zinc-800/95 active:scale-[0.99] backdrop-blur-2xl border border-white/20 shadow-2xl flex items-center gap-3 cursor-pointer transition"
            >
              <div className="relative shrink-0">
                <IosRealIcon appKey={chatAppKey} size={38} />
              </div>
              <div className="min-w-0 flex-1">
                <div className="flex items-center justify-between">
                  <span className="text-xs font-bold text-white truncate">
                    {resolveCharacterName(scenes[0]?.sender) || phoneOwner || "Unknown"}
                  </span>
                  <span className="text-[10px] text-zinc-400">Now</span>
                </div>
                <div className="text-xs text-zinc-300 truncate mt-0.5">
                  {interpolate(scenes[0]?.text || "Photo")}
                </div>
              </div>
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  setShowInAppBanner(false);
                }}
                className="w-5 h-5 rounded-full bg-white/10 hover:bg-white/20 flex items-center justify-center text-[10px] text-zinc-400"
              >
                ✕
              </button>
            </div>
          </div>
        )}

        {/* Main Phone Viewport */}
        <div className="flex-1 relative overflow-y-auto flex flex-col">
          {/* 1. LOCKSCREEN (Authentic iOS Lockscreen matching media_1794282541460_094fae78.jpg) */}
          {screen === "lockscreen" && (
            <div
              style={{
                backgroundImage: safeCssUrl(
                  wallpaperUrl ||
                  "https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=800&q=80"
                ),
                backgroundSize: "cover",
                backgroundPosition: "center",
              }}
              className="flex-1 flex flex-col justify-between p-5 relative select-none"
            >
              {/* Subtle dark gradient overlay */}
              <div className="absolute inset-0 bg-gradient-to-b from-black/25 via-transparent to-black/65 pointer-events-none" />

              {/* Top Lockscreen Clock & Date */}
              <div className="text-center mt-3 space-y-1 relative z-10 drop-shadow-md">
                <div className="text-[13px] font-semibold text-white/90 tracking-wide">
                  {storyDate || "Thursday, October 22"}
                </div>
                <div className="text-[76px] font-bold tracking-tighter text-white leading-none">
                  {storyClock}
                </div>
              </div>

              {/* Bottom Stack: Notification + Flashlight/Camera + Home Bar */}
              <div className="space-y-4 relative z-10 mb-2">
                {/* Floating Notification Banner at Bottom */}
                <div
                  onClick={() => {
                    if (hasPasscode && !unlockedPin) {
                      setScreen("passcode");
                    } else {
                      setScreen("messages");
                      setMessagesSubView("chat");
                    }
                  }}
                  className="p-3.5 rounded-2xl bg-black/65 hover:bg-black/75 active:scale-[0.99] backdrop-blur-2xl border border-white/15 shadow-2xl flex items-start gap-3 cursor-pointer transition"
                >
                  {/* Avatar thumbnail with mini Messages app badge */}
                  <div className="relative shrink-0">
                    <div className="w-10 h-10 rounded-full overflow-hidden bg-zinc-800 border border-white/20">
                      <img
                        src={
                          resolveMediaUrl(scenes[0]?.avatar) ||
                          "https://images.unsplash.com/photo-1544005313-94ddf0286df2?auto=format&fit=crop&w=200&q=80"
                        }
                        alt="Avatar"
                        className="w-full h-full object-cover"
                      />
                    </div>
                    <div className="absolute -bottom-1 -right-1 w-4.5 h-4.5 rounded-full overflow-hidden border border-black shadow">
                      <IosRealIcon appKey={chatAppKey} size={18} />
                    </div>
                  </div>

                  <div className="min-w-0 flex-1">
                    <div className="flex items-center justify-between">
                      <span className="text-xs font-bold text-white truncate">
                        {resolveCharacterName(scenes[0]?.sender) || phoneOwner || "Istri"}
                      </span>
                      <span className="text-[10px] text-zinc-400">now</span>
                    </div>
                    <div className="text-xs text-zinc-200 mt-0.5 line-clamp-2 leading-relaxed">
                      {interpolate(
                        scenes[0]?.text || "Abang dimanaaaAAAA"
                      )}
                    </div>
                  </div>
                </div>

                {/* Bottom Shortcuts: Flashlight, "Swipe up to open", Camera */}
                <div className="flex items-center justify-between px-2 pt-1">
                  <button
                    type="button"
                    onClick={() => {
                      setFlashlightActive((f) => !f);
                      toast.info(flashlightActive ? "Senter dimatikan" : "Senter aktif");
                    }}
                    className={`w-12 h-12 rounded-full backdrop-blur-xl border border-white/20 flex items-center justify-center cursor-pointer transition shadow-lg ${
                      flashlightActive
                        ? "bg-white text-black"
                        : "bg-black/40 text-white hover:bg-black/60"
                    }`}
                  >
                    <Flashlight className="w-5 h-5" />
                  </button>

                  <button
                    type="button"
                    onClick={() =>
                      setScreen(
                        hasPasscode && !unlockedPin ? "passcode" : "homescreen"
                      )
                    }
                    className="text-xs font-semibold text-white/90 drop-shadow cursor-pointer hover:text-white transition"
                  >
                    Swipe up to open
                  </button>

                  <button
                    type="button"
                    onClick={() => openApp("photos", "photos")}
                    className="w-12 h-12 rounded-full bg-black/40 hover:bg-black/60 active:bg-white active:text-black backdrop-blur-xl border border-white/20 flex items-center justify-center text-white cursor-pointer transition shadow-lg"
                  >
                    <Camera className="w-5 h-5" />
                  </button>
                </div>

                {/* High-contrast Home Indicator Bar at the bottom of lockscreen */}
                <div
                  onClick={() =>
                    setScreen(
                      hasPasscode && !unlockedPin ? "passcode" : "homescreen"
                    )
                  }
                  className="pt-2 pb-1 flex justify-center cursor-pointer group"
                >
                  <div className="w-36 h-1.5 rounded-full bg-white shadow-[0_0_8px_rgba(255,255,255,0.7)] group-hover:scale-105 group-active:scale-95 transition" />
                </div>
              </div>
            </div>
          )}

          {/* 2. PASSCODE SCREEN */}
          {screen === "passcode" && (
            <div className="flex-1 flex flex-col justify-between p-6 bg-zinc-950/95 backdrop-blur-2xl">
              <div className="space-y-3 text-center mt-4">
                <Lock className="w-7 h-7 mx-auto text-sky-400" />
                <div className="text-base font-extrabold">
                  Masukkan Kode Sandi
                </div>
                <div className="p-3 rounded-2xl bg-white/10 border border-white/15 text-[11px] text-zinc-200">
                  <strong>Petunjuk Cerita:</strong> {passcodeClue}
                </div>
                <div className="flex justify-center gap-3.5 py-2">
                  {Array.from({ length: passcodeLength }).map((_, i) => (
                    <div
                      key={i}
                      className={`w-3.5 h-3.5 rounded-full border transition ${
                        i < enteredPin.length
                          ? "bg-white border-white scale-110"
                          : "border-white/50"
                      }`}
                    />
                  ))}
                </div>
              </div>

              <div className="grid grid-cols-3 gap-3.5 max-w-[250px] mx-auto w-full my-auto">
                {["1", "2", "3", "4", "5", "6", "7", "8", "9"].map((d) => (
                  <button
                    key={d}
                    onClick={() => handlePinDigit(d)}
                    className="h-15 rounded-full bg-white/12 hover:bg-white/25 backdrop-blur-md border border-white/15 text-xl font-extrabold flex items-center justify-center cursor-pointer transition"
                  >
                    {d}
                  </button>
                ))}
                <button
                  onClick={() => setScreen("lockscreen")}
                  className="h-15 rounded-full text-xs font-bold text-zinc-300 flex items-center justify-center cursor-pointer"
                >
                  Batal
                </button>
                <button
                  onClick={() => handlePinDigit("0")}
                  className="h-15 rounded-full bg-white/12 hover:bg-white/25 backdrop-blur-md border border-white/15 text-xl font-extrabold flex items-center justify-center cursor-pointer transition"
                >
                  0
                </button>
                <button
                  onClick={() => setEnteredPin((p) => p.slice(0, -1))}
                  className="h-15 rounded-full text-xs font-bold text-zinc-300 flex items-center justify-center cursor-pointer"
                >
                  Hapus
                </button>
              </div>
            </div>
          )}

          {/* 3. HOMESCREEN (Dual Widgets + iOS App Grid + Frosted Dock matching Screenshot 1) */}
          {screen === "homescreen" && (
            <div
              style={{
                backgroundImage: safeCssUrl(
                  wallpaperUrl ||
                  "https://images.unsplash.com/photo-1517841905240-472988babdf9?auto=format&fit=crop&w=800&q=80"
                ),
                backgroundSize: "cover",
                backgroundPosition: "center",
              }}
              className="flex-1 flex flex-col justify-between p-4 relative select-none"
            >
              {/* Subtle dark overlay for contrast */}
              <div className="absolute inset-0 bg-black/20 pointer-events-none" />

              <div className="space-y-4 relative z-10">
                {/* iOS Dual Widgets Row (Weather + Calendar) */}
                <div className="grid grid-cols-2 gap-3">
                  {/* Weather Widget (Screenshot 1: Blue sky gradient, 23°, Clear, Sun icon) */}
                  <button
                    type="button"
                    onClick={() => setScreen("weather")}
                    className="p-3.5 rounded-3xl bg-gradient-to-br from-[#38A1F3] to-[#1E88E5] text-left text-white shadow-lg cursor-pointer transition hover:scale-[1.02] flex flex-col justify-between h-[115px]"
                  >
                    <div className="flex items-center justify-between">
                      <span className="text-[11px] font-bold tracking-tight text-white/90">
                        {city || "Seoul"}
                      </span>
                      <Sun className="w-5 h-5 text-amber-300 fill-amber-300" />
                    </div>
                    <div className="text-3xl font-black tracking-tight">
                      {formatTemp(weatherTemp)}
                    </div>
                    <div className="text-[11px] font-medium text-white/90">
                      {weatherCond || "Clear"}
                    </div>
                  </button>

                  {/* Calendar Widget (Screenshot 1: White background, mini calendar, circled date 10) */}
                  <button
                    type="button"
                    onClick={() => setScreen("calendar")}
                    className="p-3 rounded-3xl bg-white text-zinc-900 text-left shadow-lg cursor-pointer transition hover:scale-[1.02] flex flex-col justify-between h-[115px]"
                  >
                    <div
                      style={{
                        display: "grid",
                        gridTemplateColumns: "repeat(7, minmax(0, 1fr))",
                      }}
                      className="text-[8px] font-bold text-center text-zinc-400 border-b pb-0.5"
                    >
                      <span className="text-rose-500">S</span>
                      <span>M</span>
                      <span>T</span>
                      <span>W</span>
                      <span>T</span>
                      <span>F</span>
                      <span>S</span>
                    </div>
                    <div
                      style={{
                        display: "grid",
                        gridTemplateColumns: "repeat(7, minmax(0, 1fr))",
                      }}
                      className="gap-y-0.5 text-[8.5px] font-bold text-center text-zinc-800"
                    >
                      <span>1</span><span>2</span><span>3</span><span>4</span><span>5</span><span>6</span><span>7</span>
                      <span>8</span><span>9</span>
                      <span className="w-4 h-4 rounded-full bg-rose-500 text-white flex items-center justify-center mx-auto text-[8px]">10</span>
                      <span>11</span><span>12</span><span>13</span><span>14</span>
                      <span>15</span><span>16</span><span>17</span><span>18</span><span>19</span><span>20</span><span>21</span>
                      <span>22</span><span>23</span><span>24</span><span>25</span><span>26</span><span>27</span><span>28</span>
                    </div>
                    <div className="text-[9px] font-extrabold text-rose-500 truncate mt-0.5">
                      {storyDate || "Tuesday 10"}
                    </div>
                  </button>
                </div>

                {/* Incoming Call Banner if present */}
                {callScene && (
                  <button
                    onClick={() => {
                      setCallAccepted(false);
                      setScreen("call");
                    }}
                    className="w-full p-3 rounded-2xl bg-emerald-500/90 text-white text-xs font-extrabold flex items-center justify-between shadow-lg animate-pulse cursor-pointer"
                  >
                    <span>
                      Panggilan Masuk:{" "}
                      {resolveCharacterName(callScene.caller || callScene.sender) || "Misterius"}
                    </span>
                    <Phone className="w-4 h-4" />
                  </button>
                )}

                {/* 4-Column Real iOS App Icons Grid */}
                <div className="grid grid-cols-4 gap-y-4 gap-x-2 pt-1">
                  {homeApps.map((app) => (
                    <button
                      key={app.key}
                      onClick={() => openApp(app.target, app.key)}
                      className="flex flex-col items-center gap-1.5 cursor-pointer group"
                    >
                      <div className="group-hover:scale-105 active:scale-95 transition">
                        <IosRealIcon
                          appKey={app.iconKey}
                          size={54}
                          badge={app.badge || 0}
                          locked={
                            appStatus[app.key] === "locked" && !unlockedPin
                          }
                        />
                      </div>
                      <span className="text-[11px] font-semibold text-white drop-shadow truncate max-w-[68px]">
                        {app.label}
                      </span>
                    </button>
                  ))}
                </div>
              </div>

              {/* Frosted Liquid Glass Bottom Dock (Screenshot 1: Phone, Messages, Settings, Safari) */}
              <div className="p-3 rounded-[32px] bg-white/20 dark:bg-white/15 backdrop-blur-2xl border border-white/20 flex items-center justify-around shadow-2xl relative z-10">
                <button
                  onClick={() => openApp("phone", "phone")}
                  className="hover:scale-105 active:scale-95 transition cursor-pointer"
                  title="Phone"
                >
                  <IosRealIcon appKey="phone" size={50} />
                </button>
                <button
                  onClick={() => {
                    setScreen("messages");
                    setMessagesSubView("chat");
                  }}
                  className="hover:scale-105 active:scale-95 transition cursor-pointer relative"
                  title="Messages"
                >
                  <IosRealIcon
                    appKey={chatAppKey}
                    size={50}
                    badge={unreadChatCount}
                  />
                </button>
                <button
                  onClick={() => openApp("settings", "settings")}
                  className="hover:scale-105 active:scale-95 transition cursor-pointer"
                  title="Settings"
                >
                  <IosRealIcon appKey="settings" size={50} />
                </button>
                <button
                  onClick={() => openApp("safari", "safari")}
                  className="hover:scale-105 active:scale-95 transition cursor-pointer"
                  title="Safari"
                >
                  <IosRealIcon appKey="safari" size={50} />
                </button>
              </div>
            </div>
          )}

          {/* 4. MESSAGES / WHATSAPP / LINE / KAKAO APP (Authentic iOS Conversation List & Interactive Chat) */}
          {screen === "messages" && (() => {
            const lastVisible = visibleScenes[visibleScenes.length - 1];
            const activeChatApp = String(lastVisible?.app || chatAppKey).toLowerCase();

            // Authentic iOS Messages / WhatsApp Conversation List View (iOS 26 Liquid Glass)
            if (messagesSubView === "list") {
              return (
                <div className="flex-1 flex flex-col bg-black text-white select-none relative pb-16">
                  {/* Top Bar with ... / Edit & Compose / Plus */}
                  <div className="px-4 py-2.5 flex items-center justify-between text-sky-400 text-sm font-semibold border-b border-zinc-900 bg-zinc-950/80 backdrop-blur-xl shrink-0">
                    {activeChatApp === "whatsapp" ? (
                      <button
                        type="button"
                        onClick={() => toast.info("Opsi menu")}
                        className="w-7 h-7 rounded-full bg-zinc-800/80 border border-white/10 flex items-center justify-center text-zinc-300 hover:text-white transition cursor-pointer"
                        title="Opsi"
                      >
                        <MoreHorizontal className="w-4 h-4" />
                      </button>
                    ) : (
                      <button
                        type="button"
                        onClick={() => setScreen("homescreen")}
                        className="hover:opacity-80 transition cursor-pointer"
                      >
                        Edit
                      </button>
                    )}

                    <div className="flex items-center gap-3">
                      {activeChatApp === "whatsapp" ? (
                        <>
                          <button
                            type="button"
                            onClick={() => toast.info("Buka Kamera")}
                            className="w-7 h-7 rounded-full bg-zinc-800/80 border border-white/10 flex items-center justify-center text-zinc-300 hover:text-white transition cursor-pointer"
                          >
                            <Camera className="w-4 h-4" />
                          </button>
                          <button
                            type="button"
                            onClick={() => setMessagesSubView("chat")}
                            className="w-7 h-7 rounded-full bg-[#25D366] text-black font-extrabold flex items-center justify-center shadow-[0_0_10px_rgba(37,211,102,0.4)] hover:scale-105 transition cursor-pointer"
                            title="Chat Baru"
                          >
                            <Plus className="w-4 h-4 stroke-[3]" />
                          </button>
                        </>
                      ) : (
                        <button
                          type="button"
                          onClick={() => setMessagesSubView("chat")}
                          className="w-7 h-7 rounded-full flex items-center justify-center hover:bg-zinc-900 transition cursor-pointer text-sky-400"
                        >
                          <Edit3 className="w-4 h-4" />
                        </button>
                      )}
                    </div>
                  </div>

                  {/* Large Apple iOS Title */}
                  <div className="px-4 pt-2 pb-1.5">
                    <h1 className="text-3xl font-black tracking-tight text-white">
                      {activeChatApp === "whatsapp" ? "Chats" : "Messages"}
                    </h1>
                  </div>

                  {/* Search Bar */}
                  <div className="px-4 pb-2">
                    <div className="flex items-center gap-2 px-3 py-1.5 rounded-xl bg-zinc-900/90 border border-zinc-800/80 text-xs text-zinc-400 backdrop-blur-md">
                      <Search className="w-3.5 h-3.5 text-zinc-500" />
                      <input
                        type="text"
                        value={messagesSearch}
                        onChange={(e) => setMessagesSearch(e.target.value)}
                        placeholder="Search"
                        className="bg-transparent text-white placeholder-zinc-500 focus:outline-none flex-1 text-xs"
                      />
                    </div>
                  </div>

                  {/* WhatsApp Filter Chips Row (iOS 26) */}
                  {activeChatApp === "whatsapp" && (
                    <div className="flex items-center gap-2 px-4 pb-2 overflow-x-auto no-scrollbar text-xs font-semibold">
                      <button className="px-3 py-1 rounded-full bg-emerald-500/20 text-emerald-400 border border-emerald-500/40 text-[11px] font-bold">
                        All
                      </button>
                      <button className="px-3 py-1 rounded-full bg-zinc-900 text-zinc-300 border border-white/10 text-[11px] hover:text-white">
                        Unread {unreadChatCount > 0 ? unreadChatCount : ""}
                      </button>
                      <button className="px-3 py-1 rounded-full bg-zinc-900 text-zinc-300 border border-white/10 text-[11px] hover:text-white">
                        Favourites
                      </button>
                      <button className="px-3 py-1 rounded-full bg-zinc-900 text-zinc-300 border border-white/10 text-[11px] hover:text-white">
                        Groups
                      </button>
                      <button className="w-6 h-6 rounded-full bg-zinc-900 text-zinc-300 border border-white/10 flex items-center justify-center text-xs hover:text-white">
                        +
                      </button>
                    </div>
                  )}

                  {/* Conversation List */}
                  <div className="flex-1 overflow-y-auto divide-y divide-zinc-900/80">
                    {/* Primary Conversation Thread */}
                    <div
                      onClick={() => setMessagesSubView("chat")}
                      className="px-4 py-3 flex items-center gap-3 hover:bg-zinc-900/50 active:bg-zinc-900 transition cursor-pointer"
                    >
                      {/* Contact Avatar with app badge */}
                      <div className="relative shrink-0">
                        <div className="w-13 h-13 rounded-full overflow-hidden bg-zinc-800 border border-white/10">
                          <img
                            src={
                              resolveMediaUrl(scenes[0]?.avatar) ||
                              "https://images.unsplash.com/photo-1544005313-94ddf0286df2?auto=format&fit=crop&w=200&q=80"
                            }
                            alt="Avatar"
                            className="w-full h-full object-cover"
                          />
                        </div>
                        {activeChatApp === "whatsapp" ? (
                          <span className="w-3.5 h-3.5 rounded-full bg-emerald-500 border-2 border-black absolute bottom-0 right-0 shadow" />
                        ) : (
                          <div className="absolute -bottom-1 -right-1 w-4.5 h-4.5 rounded-full overflow-hidden border border-black shadow">
                            <IosRealIcon appKey={activeChatApp} size={18} />
                          </div>
                        )}
                      </div>

                      {/* Conversation Details */}
                      <div className="min-w-0 flex-1">
                        <div className="flex items-center justify-between">
                          <span className="text-sm font-bold text-white truncate">
                            {resolveCharacterName(scenes[0]?.sender) || phoneOwner || "Istri"}
                          </span>
                          <span className={`text-[11px] font-medium flex items-center gap-1 ${
                            unreadChatCount > 0 ? "text-[#25D366] font-bold" : "text-zinc-400"
                          }`}>
                            <span>{storyClock}</span>
                            {activeChatApp !== "whatsapp" && (
                              <ChevronRight className="w-3 h-3 text-zinc-600" />
                            )}
                          </span>
                        </div>
                        <div className="flex items-center justify-between mt-0.5">
                          <p className="text-xs text-zinc-300 truncate leading-relaxed">
                            {interpolate(
                              visibleScenes[visibleScenes.length - 1]?.text ||
                                scenes[0]?.text ||
                                "Ketuk untuk membuka percakapan..."
                            )}
                          </p>
                          {unreadChatCount > 0 && (
                            <span className="ml-2 w-5 h-5 rounded-full bg-[#25D366] text-black text-[10px] font-extrabold flex items-center justify-center shrink-0 shadow">
                              {unreadChatCount}
                            </span>
                          )}
                        </div>
                      </div>
                    </div>
                  </div>

                  {/* Floating Bottom Navigation Tab (iOS 26 Liquid Glass Bar Menu Bawah) */}
                  {activeChatApp === "whatsapp" && (
                    <div className="absolute bottom-3 left-4 right-4 rounded-3xl bg-zinc-900/85 backdrop-blur-2xl border border-white/10 shadow-2xl py-2 px-3 flex items-center justify-between text-zinc-400 z-30">
                      <button
                        type="button"
                        onClick={() => toast.info("Status & Saluran")}
                        className="flex flex-col items-center gap-0.5 text-[9px] hover:text-white transition cursor-pointer"
                      >
                        <Compass className="w-5 h-5" />
                        <span>Updates</span>
                      </button>
                      <button
                        type="button"
                        onClick={() => toast.info("Riwayat Panggilan")}
                        className="flex flex-col items-center gap-0.5 text-[9px] hover:text-white transition cursor-pointer"
                      >
                        <Phone className="w-5 h-5" />
                        <span>Calls</span>
                      </button>
                      <button
                        type="button"
                        onClick={() => toast.info("Komunitas")}
                        className="flex flex-col items-center gap-0.5 text-[9px] hover:text-white transition cursor-pointer"
                      >
                        <Users className="w-5 h-5" />
                        <span>Tools</span>
                      </button>
                      <button
                        type="button"
                        className="flex flex-col items-center gap-0.5 text-[9px] text-white font-bold px-3 py-1 rounded-full bg-white/15 backdrop-blur-md transition shadow"
                      >
                        <div className="relative">
                          <MessageCircle className="w-5 h-5 text-[#25D366]" />
                          <span className="w-1.5 h-1.5 rounded-full bg-[#25D366] absolute -top-0.5 -right-0.5" />
                        </div>
                        <span>Chats</span>
                      </button>
                      <button
                        type="button"
                        onClick={() => openApp("settings", "settings")}
                        className="flex flex-col items-center gap-0.5 text-[9px] hover:text-white transition cursor-pointer"
                      >
                        <Settings className="w-5 h-5" />
                        <span>Settings</span>
                      </button>
                    </div>
                  )}
                </div>
              );
            }

            const renderChatContent = () => (
              <div className="flex-1 flex flex-col h-full select-none">
                {/* Authentic Header for Active Chat App (iOS 26 Translucent Liquid Glass Header) */}
                <div
                  className={`px-3.5 py-2.5 border-b flex items-center justify-between shadow-md backdrop-blur-2xl sticky top-0 z-20 ${
                    activeChatApp === "whatsapp"
                      ? "bg-zinc-950/80 text-white border-white/10"
                      : activeChatApp === "line"
                      ? "bg-[#1E2327]/90 text-white border-white/10"
                      : activeChatApp === "kakao"
                      ? "bg-[#FEE500]/95 text-[#3A1D1D] border-black/10"
                      : isDarkAppearance
                      ? "bg-zinc-900/90 border-zinc-800 text-white"
                      : "bg-white/90 border-zinc-200 text-zinc-900"
                  }`}
                >
                  <button
                    onClick={() => setMessagesSubView("list")}
                    className="flex items-center gap-1 text-xs font-bold text-sky-400 cursor-pointer opacity-90 hover:opacity-100"
                  >
                    <ChevronLeft className="w-4 h-4" />
                    <span>{activeChatApp === "whatsapp" ? "Chats" : "Messages"}</span>
                    {unreadChatCount > 0 && (
                      <span className="ml-1 px-1.5 py-0.2 rounded-full bg-[#25D366] text-[10px] text-black font-extrabold">
                        {unreadChatCount}
                      </span>
                    )}
                  </button>

                  <div className="flex items-center gap-2 min-w-0">
                    <div className="w-8 h-8 rounded-full overflow-hidden bg-zinc-800 border border-white/20 shrink-0">
                      <img
                        src={
                          resolveMediaUrl(scenes[0]?.avatar) ||
                          "https://images.unsplash.com/photo-1544005313-94ddf0286df2?auto=format&fit=crop&w=200&q=80"
                        }
                        alt="Avatar"
                        className="w-full h-full object-cover"
                      />
                    </div>
                    <div className="flex flex-col min-w-0">
                      <span className="text-xs font-extrabold truncate">
                        {resolveCharacterName(scenes[0]?.sender) || phoneOwner || "Ruang Obrolan"}
                      </span>
                      <span className="text-[9.5px] text-[#25D366] font-semibold flex items-center gap-1">
                        <span className="w-1.5 h-1.5 rounded-full bg-[#25D366] animate-pulse" />
                        <span>online</span>
                      </span>
                    </div>
                  </div>

                  <div className="flex items-center gap-3 text-white">
                    <button
                      type="button"
                      onClick={() => {
                        setCallAccepted(false);
                        setScreen("facetime");
                      }}
                      className="cursor-pointer hover:opacity-80 p-1"
                      title="Video Call"
                    >
                      <Video className="w-4 h-4 text-zinc-300 hover:text-white" />
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        setCallAccepted(false);
                        setScreen("call");
                      }}
                      className="cursor-pointer hover:opacity-80 p-1"
                      title="Voice Call"
                    >
                      <Phone className="w-4 h-4 text-zinc-300 hover:text-white" />
                    </button>
                  </div>
                </div>

                {/* Messages Body */}
                <div className="flex-1 p-4 space-y-3 overflow-y-auto">
                  {/* End-to-End Encryption Banner (iOS 26 WhatsApp) */}
                  {activeChatApp === "whatsapp" && (
                    <div className="p-2.5 rounded-xl bg-amber-500/10 border border-amber-400/20 text-amber-200/90 text-[10.5px] text-center leading-relaxed">
                      🔒 Pesan dan panggilan dienkripsi secara end-to-end. Tidak ada pihak lain, bahkan WhatsApp, yang dapat membaca atau mendengarkannya.
                    </div>
                  )}
                  {visibleScenes.length === 0 ? (
                    <div className="text-center text-xs opacity-60 py-12">
                      Belum ada percakapan di checkpoint ini.
                    </div>
                  ) : (
                    visibleScenes.map((sc: any, idx: number) => {
                      const stype = String(sc.type || sc.scene_type || "chat").toLowerCase();
                      if (stype === "narasi" || stype === "narrative") {
                        return (
                          <div
                            key={idx}
                            className="p-3 rounded-xl bg-black/25 backdrop-blur-xs border border-white/15 text-center italic text-xs text-white"
                          >
                            {interpolate(sc.text || sc.content)}
                          </div>
                        );
                      }
                      if (stype === "call" || stype === "incoming_call") {
                        return (
                          <button
                            key={idx}
                            onClick={() => {
                              setCallAccepted(false);
                              setScreen("call");
                            }}
                            className="w-full p-3 rounded-2xl bg-emerald-500/20 border border-emerald-500/40 text-emerald-400 text-xs font-bold flex items-center justify-center gap-2 cursor-pointer shadow"
                          >
                            <Phone className="w-4 h-4" />
                            <span>
                              Panggilan Masuk dari{" "}
                              {resolveCharacterName(sc.caller || sc.sender) || "Misterius"} (Ketuk)
                            </span>
                          </button>
                        );
                      }
                      if (stype === "facetime") {
                        return (
                          <button
                            key={idx}
                            onClick={() => {
                              setCallAccepted(false);
                              setScreen("facetime");
                            }}
                            className="w-full p-3 rounded-2xl bg-emerald-600/25 border border-emerald-500/40 text-emerald-300 text-xs font-bold flex items-center justify-center gap-2 cursor-pointer shadow"
                          >
                            <Video className="w-4 h-4" />
                            <span>
                              FaceTime Video dari{" "}
                              {resolveCharacterName(sc.caller || sc.sender) || "Karakter"} (Ketuk)
                            </span>
                          </button>
                        );
                      }
                      if (stype === "post_on_x") {
                        return (
                          <button
                            key={idx}
                            onClick={() => {
                              setPostComposerText(interpolate(sc.post_text || sc.text || ""));
                              setScreen("x");
                            }}
                            className="w-full p-3 rounded-2xl bg-zinc-900 border border-white/20 text-white text-xs font-bold flex items-center justify-between gap-2 cursor-pointer shadow"
                          >
                            <div className="flex items-center gap-2">
                              <IosRealIcon appKey="x" size={20} />
                              <span>Buka Postingan X</span>
                            </div>
                            <span className="text-[10px] text-zinc-400">Tulis Cuitan →</span>
                          </button>
                        );
                      }
                      if (stype === "bank") {
                        return (
                          <button
                            key={idx}
                            onClick={() => setScreen("bank")}
                            className="w-full p-3 rounded-2xl bg-sky-900/40 border border-sky-500/40 text-sky-200 text-xs font-bold flex items-center justify-between gap-2 cursor-pointer shadow"
                          >
                            <div className="flex items-center gap-2">
                              <CreditCard className="w-4 h-4 text-sky-400" />
                              <span>Bukti Transfer Bank</span>
                            </div>
                            <span className="text-[10px] text-sky-400">Lihat Resi →</span>
                          </button>
                        );
                      }
                      if (stype === "youtube") {
                        return (
                          <button
                            key={idx}
                            onClick={() => setScreen("youtube")}
                            className="w-full p-3 rounded-2xl bg-red-950/40 border border-red-500/40 text-red-200 text-xs font-bold flex items-center justify-between gap-2 cursor-pointer shadow"
                          >
                            <div className="flex items-center gap-2">
                              <Play className="w-4 h-4 text-red-400" />
                              <span>Tonton Video YouTube</span>
                            </div>
                            <span className="text-[10px] text-red-400">Putar →</span>
                          </button>
                        );
                      }
                      if (stype === "shopee") {
                        return (
                          <button
                            key={idx}
                            onClick={() => setScreen("shopee")}
                            className="w-full p-3 rounded-2xl bg-orange-950/40 border border-orange-500/40 text-orange-200 text-xs font-bold flex items-center justify-between gap-2 cursor-pointer shadow"
                          >
                            <div className="flex items-center gap-2">
                              <ShoppingBag className="w-4 h-4 text-orange-400" />
                              <span>Status Paket Shopee</span>
                            </div>
                            <span className="text-[10px] text-orange-400">Lacak →</span>
                          </button>
                        );
                      }
                      if (stype === "note_unlock") {
                        return (
                          <button
                            key={idx}
                            onClick={() => setScreen("notes")}
                            className="w-full p-3 rounded-2xl bg-amber-500/20 border border-amber-500/40 text-amber-300 text-xs font-bold flex items-center justify-center gap-2 cursor-pointer"
                          >
                            <IosRealIcon appKey="notes" size={20} />
                            <span>
                              {interpolate(sc.text) ||
                                `Catatan #${sc.note_id || 1} terbuka di Notes`}
                            </span>
                          </button>
                        );
                      }
                      if (stype === "blackout" || stype === "ending") {
                        return (
                          <button
                            key={idx}
                            onClick={() => setScreen("blackout")}
                            className="w-full p-3 rounded-xl bg-amber-950/60 border border-amber-500/40 text-amber-100 text-xs font-bold cursor-pointer"
                          >
                            Lihat Adegan Penutup (Blackout)
                          </button>
                        );
                      }

                      const isMe = Boolean(
                        sc.is_me || sc.side === "right" || sc.align === "right"
                      );
                      const rawChoices: any[] = Array.isArray(sc.choices)
                        ? sc.choices
                        : Array.isArray(sc.reply_choices)
                        ? sc.reply_choices
                        : [];
                      const options: string[] = rawChoices.length
                        ? rawChoices.map((c: any) =>
                            typeof c === "string"
                              ? c
                              : String(c?.text ?? c?.label ?? "")
                          )
                        : Array.isArray(sc.options)
                        ? sc.options
                        : [];

                      // Determine bubble styles according to real app
                      let bubbleStyle = "";
                      if (activeChatApp === "whatsapp") {
                        bubbleStyle = isMe
                          ? isDarkAppearance
                            ? "bg-[#005C4B] text-white rounded-br-xs"
                            : "bg-[#D9FDD3] text-[#111B21] rounded-br-xs"
                          : isDarkAppearance
                          ? "bg-[#202C33] text-white rounded-bl-xs"
                          : "bg-white text-[#111B21] rounded-bl-xs";
                      } else if (activeChatApp === "line") {
                        bubbleStyle = isMe
                          ? "bg-[#06C755] text-white rounded-br-xs"
                          : "bg-white text-zinc-900 rounded-bl-xs";
                      } else if (activeChatApp === "kakao") {
                        bubbleStyle = isMe
                          ? "bg-[#FEE500] text-[#3A1D1D] rounded-br-xs font-medium"
                          : "bg-white text-[#3A1D1D] rounded-bl-xs";
                      } else {
                        // iMessage
                        bubbleStyle = isMe
                          ? "bg-[#007AFF] text-white rounded-br-xs"
                          : isDarkAppearance
                          ? "bg-zinc-800 text-white rounded-bl-xs"
                          : "bg-[#E9E9EB] text-black rounded-bl-xs";
                      }

                      return (
                        <div
                          key={idx}
                          className={`flex flex-col ${
                            isMe ? "items-end" : "items-start"
                          }`}
                        >
                          {!isMe && sc.sender && (
                            <span className="text-[10px] font-bold text-emerald-400 mb-0.5 px-1">
                              {resolveCharacterName(sc.sender)}
                            </span>
                          )}
                          <div
                            className={`max-w-[84%] px-3.5 py-2.5 rounded-2xl text-xs leading-relaxed shadow-xs flex flex-wrap items-end gap-1.5 ${bubbleStyle}`}
                          >
                            <span>{interpolate(sc.text || sc.content)}</span>
                            {isMe && activeChatApp === "whatsapp" && (
                              <CheckCheck className="w-3.5 h-3.5 inline text-sky-400 ml-1 shrink-0 stroke-[2.5]" />
                            )}
                          </div>

                          {options.length > 0 && (
                            <div className="flex flex-wrap gap-1.5 mt-2">
                              {options.map((opt, oi) => {
                                const chosen = selectedReplyByScene[idx] === opt;
                                return (
                                  <button
                                    key={oi}
                                    type="button"
                                    onClick={() => {
                                      setSelectedReplyByScene((prev) => ({
                                        ...prev,
                                        [idx]: opt,
                                      }));
                                      if (hasFlow) {
                                        const picked = rawChoices[oi];
                                        flowRuntime.choose(oi);
                                        const responses: any[] =
                                          Array.isArray(picked?.responses)
                                            ? picked.responses
                                            : [];
                                        if (responses.length) {
                                          setFlowResponses(
                                            responses.map((r: any) => ({
                                              text: String(r?.text ?? ""),
                                              sender: String(r?.sender ?? "them"),
                                            }))
                                          );
                                        } else {
                                          setFlowResponses([]);
                                        }
                                        setRevealedCount(1);
                                        if (flowRuntime.current?.type === "ending") {
                                          setScreen("blackout");
                                        }
                                        return;
                                      }
                                      if (idx === revealedCount - 1) {
                                        advanceScene();
                                      }
                                    }}
                                    className={`px-3 py-1 rounded-full text-[11px] font-bold border cursor-pointer transition shadow-xs ${
                                      chosen
                                        ? "bg-emerald-500 text-white border-emerald-400"
                                        : "bg-emerald-500/15 text-emerald-300 border-emerald-500/30"
                                    }`}
                                  >
                                    {interpolate(opt)}
                                  </button>
                                );
                              })}
                            </div>
                          )}
                        </div>
                      );
                    })
                  )}

                  {/* Anxious / Hesitated Type-and-Erase Draft Indicator */}
                  {typeAndEraseText !== null && (
                    <div className="flex flex-col items-end animate-pulse">
                      <span className="text-[10px] text-zinc-400 italic mb-0.5">
                        {typeAndEraseText.length > 0
                          ? "sedang mengetik draft..."
                          : "menghapus pesan..."}
                      </span>
                      <div className="max-w-[82%] px-3.5 py-2.5 rounded-2xl rounded-br-xs text-xs bg-zinc-700/80 text-zinc-200 border border-dashed border-zinc-500 italic">
                        {typeAndEraseText || <span className="opacity-40">|</span>}
                      </div>
                    </div>
                  )}

                  {/* Balasan penulis untuk pilihan yang baru diambil. Hanya
                      muncul di mode flow dan hilang saat adegan berpindah. */}
                  {hasFlow &&
                    flowResponses.map((r, i) => (
                      <div
                        key={`flow-resp-${i}`}
                        className={`flex flex-col ${
                          r.sender === "me" ? "items-end" : "items-start"
                        }`}
                      >
                        <div
                          className={`max-w-[82%] px-3.5 py-2.5 rounded-2xl text-xs leading-relaxed shadow-xs ${
                            r.sender === "me"
                              ? "bg-[#005C4B] text-white rounded-br-xs"
                              : isDarkAppearance
                              ? "bg-zinc-800 text-zinc-100 rounded-bl-xs"
                              : "bg-white text-zinc-900 rounded-bl-xs"
                          }`}
                        >
                          {interpolate(r.text)}
                        </div>
                      </div>
                    ))}
                </div>

                {/* iOS 26 Frosted Chat Input Bar */}
                <div className="p-2.5 border-t border-white/10 bg-zinc-950/85 backdrop-blur-2xl flex items-center gap-2 select-none shrink-0 sticky bottom-0 z-20">
                  <button
                    type="button"
                    onClick={() => toast.info("Lampirkan media/dokumen")}
                    className="w-8 h-8 rounded-full bg-white/10 hover:bg-white/20 border border-white/15 flex items-center justify-center text-white shrink-0 cursor-pointer transition"
                    title="Lampiran"
                  >
                    <Plus className="w-4 h-4" />
                  </button>

                  <button
                    type="button"
                    onClick={advanceScene}
                    className="flex-1 py-2 px-3.5 rounded-full bg-zinc-800/80 hover:bg-zinc-800 border border-white/10 text-xs text-left text-zinc-300 hover:text-white cursor-pointer transition flex items-center justify-between truncate"
                  >
                    <span className="truncate">
                      {revealedCount < scenes.length
                        ? `Ketuk untuk pesan berikutnya (${revealedCount}/${scenes.length})`
                        : activeCheckpointIdx < checkpoints.length - 1
                        ? "Lanjut ke Checkpoint Berikutnya →"
                        : "Semua pesan terbaca ✓"}
                    </span>
                  </button>

                  <button
                    type="button"
                    onClick={() => toast.info("Buka Kamera")}
                    className="w-8 h-8 rounded-full bg-white/10 hover:bg-white/20 flex items-center justify-center text-zinc-300 hover:text-white shrink-0 cursor-pointer transition"
                    title="Kamera"
                  >
                    <Camera className="w-4 h-4" />
                  </button>

                  <button
                    type="button"
                    onClick={advanceScene}
                    className="w-8 h-8 rounded-full bg-[#25D366] text-black font-extrabold flex items-center justify-center shrink-0 cursor-pointer transition hover:scale-105 shadow-[0_0_10px_rgba(37,211,102,0.4)]"
                    title="Kirim / Lanjut"
                  >
                    {revealedCount < scenes.length ? (
                      <Send className="w-4 h-4 ml-0.5" />
                    ) : (
                      <Mic className="w-4 h-4" />
                    )}
                  </button>
                </div>
              </div>
            );

            if (activeChatApp === "whatsapp") {
              return (
                <WhatsAppBackground isDark={isDarkAppearance}>
                  {renderChatContent()}
                </WhatsAppBackground>
              );
            }
            if (activeChatApp === "line") {
              return (
                <LineBackground>
                  {renderChatContent()}
                </LineBackground>
              );
            }
            if (activeChatApp === "kakao") {
              return (
                <KakaoBackground>
                  {renderChatContent()}
                </KakaoBackground>
              );
            }
            return (
              <div
                className={`flex-1 flex flex-col ${
                  isDarkAppearance
                    ? "bg-zinc-950 text-white"
                    : "bg-[#FAF8F5] text-zinc-900"
                }`}
              >
                {renderChatContent()}
              </div>
            );
          })()}

          {/* 5. INSTAGRAM APP (Authentic iOS Dark Mode Instagram matching Screenshots 2, 3, 4) */}
          {screen === "instagram" && (() => {
            const displayPosts =
              instaPosts.length > 0
                ? instaPosts
                : [
                    {
                      id: "post-1",
                      handle: "park.jihoon",
                      avatar:
                        "https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=200&q=80",
                      image_url:
                        "https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=800&q=80",
                      likedBy: "lee.junyoung",
                      likes: 3127,
                      caption: "mood today. thank you everyone for the continuous support~",
                      timeAgo: "1 hour ago",
                    },
                    {
                      id: "post-2",
                      handle: "kimryul",
                      avatar:
                        "https://images.unsplash.com/photo-1500648767791-00dcc994a43e?auto=format&fit=crop&w=200&q=80",
                      image_url:
                        "https://images.unsplash.com/photo-1519085360753-af0119f7cbe7?auto=format&fit=crop&w=800&q=80",
                      likedBy: "jungwoojin",
                      likes: 533,
                      caption: "late night wanderer in the city lights.",
                      timeAgo: "2 hours ago",
                    },
                  ];

            const profilePhotos = [
              "https://images.unsplash.com/photo-1579783900882-c0d3dad7b119?auto=format&fit=crop&w=500&q=80",
              "https://images.unsplash.com/photo-1582562124811-c09040d0a901?auto=format&fit=crop&w=500&q=80",
              "https://images.unsplash.com/photo-1577083552431-6e5fd01aa342?auto=format&fit=crop&w=500&q=80",
              "https://images.unsplash.com/photo-1513364776144-60967b0f800f?auto=format&fit=crop&w=500&q=80",
              "https://images.unsplash.com/photo-1541701494587-cb58502866ab?auto=format&fit=crop&w=500&q=80",
              "https://images.unsplash.com/photo-1514888286974-6c03e2ca1dba?auto=format&fit=crop&w=500&q=80",
            ];

            const stories = [
              {
                name: "Your story",
                avatar:
                  "https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=200&q=80",
                isUser: true,
              },
              {
                name: "jungwoojin",
                avatar:
                  "https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?auto=format&fit=crop&w=200&q=80",
              },
              {
                name: "limlouis",
                avatar:
                  "https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=200&q=80",
              },
              {
                name: "park.jihoon",
                avatar:
                  "https://images.unsplash.com/photo-1500648767791-00dcc994a43e?auto=format&fit=crop&w=200&q=80",
              },
              {
                name: "kimryul",
                avatar:
                  "https://images.unsplash.com/photo-1492562080023-ab3db95bfbce?auto=format&fit=crop&w=200&q=80",
              },
            ];

            return (
              <div className="flex-1 flex flex-col bg-black text-white select-none relative">
                {/* ── Top Bar ── */}
                {instagramTab === "profile" ? (
                  /* Profile Header */
                  <div className="px-4 py-2.5 flex items-center justify-between border-b border-zinc-800/80 bg-zinc-950/90 backdrop-blur-xl shrink-0">
                    <div className="flex items-center gap-1.5 font-bold text-base tracking-tight">
                      <span>{phoneOwner?.toLowerCase().replace(/\s+/g, "_") || "kwonohyul"}</span>
                    </div>
                    <div className="flex items-center gap-4 text-white">
                      <button type="button" onClick={() => toast.info("Buat postingan")} className="cursor-pointer hover:opacity-80">
                        <Plus className="w-5 h-5" />
                      </button>
                      <button type="button" onClick={() => toast.info("Menu opsi")} className="cursor-pointer hover:opacity-80">
                        <Menu className="w-5 h-5" />
                      </button>
                    </div>
                  </div>
                ) : instagramTab === "direct" ? (
                  /* Direct Messages Header */
                  <div className="px-4 py-2.5 flex items-center justify-between border-b border-zinc-800/80 bg-zinc-950/90 backdrop-blur-xl shrink-0">
                    <button
                      type="button"
                      onClick={() => {
                        if (activeIgDmChat) {
                          setActiveIgDmChat(null);
                        } else {
                          setInstagramTab("feed");
                        }
                      }}
                      className="flex items-center gap-1 text-xs font-bold text-sky-400 hover:text-sky-300 cursor-pointer"
                    >
                      <ChevronLeft className="w-4 h-4" />
                      <span>{activeIgDmChat ? "Messages" : "Feed"}</span>
                    </button>
                    <div className="flex items-center gap-1.5 font-bold text-sm tracking-tight">
                      <span>
                        {activeIgDmChat
                          ? resolveCharacterName(scenes[0]?.sender) || phoneOwner || "Klara"
                          : phoneOwner?.toLowerCase().replace(/\s+/g, "_") || "kwonohyul"}
                      </span>
                    </div>
                    <button
                      type="button"
                      onClick={() => toast.info("Mulai percakapan baru di IG")}
                      className="text-zinc-300 hover:text-white cursor-pointer"
                    >
                      <Edit3 className="w-4 h-4" />
                    </button>
                  </div>
                ) : (
                  /* Feed Header (Authentic Instagram) */
                  <div className="px-4 py-2.5 flex items-center justify-between border-b border-zinc-800/80 bg-zinc-950/90 backdrop-blur-xl shrink-0">
                    <span className="font-serif italic text-2xl font-bold tracking-tight text-white select-none">
                      Instagram
                    </span>
                    <div className="flex items-center gap-3 text-white">
                      <button
                        type="button"
                        onClick={() => toast.info("Tidak ada notifikasi baru")}
                        className="cursor-pointer hover:opacity-80 relative p-1"
                        title="Aktivitas"
                      >
                        <Heart className="w-6 h-6 text-white" />
                        <span className="w-2 h-2 rounded-full bg-rose-500 absolute top-1 right-1" />
                      </button>
                      <button
                        type="button"
                        onClick={() => {
                          setInstagramTab("direct");
                          setActiveIgDmChat(null);
                        }}
                        className="cursor-pointer hover:opacity-80 relative p-1"
                        title="Direct Messages"
                      >
                        <Send className="w-6 h-6 text-white rotate-12" />
                        <span className="w-2.5 h-2.5 rounded-full bg-rose-500 absolute top-0.5 right-0.5 flex items-center justify-center text-[8px] font-bold text-white">
                          1
                        </span>
                      </button>
                    </div>
                  </div>
                )}

                {/* ── Content Viewport ── */}
                <div className="flex-1 overflow-y-auto">
                  {instagramTab === "direct" ? (
                    /* ── INSTAGRAM DIRECT (DM) INTERFACE ── */
                    activeIgDmChat ? (
                      /* Active DM Chat Conversation */
                      <div className="flex-1 flex flex-col h-full bg-zinc-950">
                        {/* Conversation Messages */}
                        <div className="flex-1 p-4 space-y-3 overflow-y-auto">
                          {/* Contact Hero Info */}
                          <div className="text-center py-4 space-y-2 border-b border-zinc-900">
                            <div className="w-16 h-16 rounded-full overflow-hidden bg-zinc-800 mx-auto border-2 border-zinc-700">
                              <img
                                src={
                                  resolveMediaUrl(scenes[0]?.avatar) ||
                                  "https://images.unsplash.com/photo-1544005313-94ddf0286df2?auto=format&fit=crop&w=200&q=80"
                                }
                                alt="Avatar"
                                className="w-full h-full object-cover"
                              />
                            </div>
                            <div className="font-extrabold text-sm text-white">
                              {resolveCharacterName(scenes[0]?.sender) || phoneOwner || "Klara"}
                            </div>
                            <div className="text-[11px] text-zinc-400">
                              Instagram · {phoneOwner?.toLowerCase().replace(/\s+/g, "_") || "user"}
                            </div>
                          </div>

                          {/* Render Story Dialogues in IG DM Acrylic Bubbles */}
                          {visibleScenes.map((sc: any, idx: number) => {
                            const isMe =
                              sc.sender === "me" ||
                              sc.is_me ||
                              sc.sender === phoneOwner;
                            return (
                              <div
                                key={idx}
                                className={`flex flex-col ${
                                  isMe ? "items-end" : "items-start"
                                }`}
                              >
                                <div
                                  className={`max-w-[82%] px-3.5 py-2.5 rounded-2xl text-xs leading-relaxed shadow-md ${
                                    isMe
                                      ? "bg-gradient-to-tr from-[#833AB4] via-[#FD1D1D] to-[#FCAF45] text-white rounded-br-xs"
                                      : "bg-zinc-800/85 backdrop-blur-md text-zinc-100 rounded-bl-xs border border-white/10"
                                  }`}
                                >
                                  {interpolate(sc.text || sc.content)}
                                </div>
                              </div>
                            );
                          })}
                        </div>

                        {/* Frosted IG DM Input Bar */}
                        <div className="p-3 border-t border-zinc-800 bg-zinc-900/90 backdrop-blur-xl flex items-center gap-2 shrink-0">
                          <button
                            type="button"
                            onClick={() => toast.info("Ambil foto untuk DM")}
                            className="w-8 h-8 rounded-full bg-sky-500 text-white flex items-center justify-center shrink-0 cursor-pointer"
                          >
                            <Camera className="w-4 h-4" />
                          </button>
                          <button
                            type="button"
                            onClick={advanceScene}
                            className="flex-1 py-2 px-3.5 rounded-full bg-zinc-800/80 border border-white/10 text-xs text-left text-zinc-300 hover:text-white cursor-pointer truncate"
                          >
                            {revealedCount < scenes.length
                              ? `Ketuk untuk pesan berikutnya (${revealedCount}/${scenes.length})`
                              : "Ketik pesan di Instagram..."}
                          </button>
                          <button
                            type="button"
                            onClick={advanceScene}
                            className="w-8 h-8 rounded-full bg-rose-500 text-white flex items-center justify-center shrink-0 cursor-pointer shadow"
                            title="Kirim / Lanjut"
                          >
                            <Send className="w-4 h-4" />
                          </button>
                        </div>
                      </div>
                    ) : (
                      /* DM Threads List */
                      <div className="divide-y divide-zinc-900/80">
                        {/* Search Bar */}
                        <div className="p-3">
                          <div className="flex items-center gap-2 px-3 py-1.5 rounded-xl bg-zinc-900 border border-zinc-800 text-xs text-zinc-400">
                            <Search className="w-3.5 h-3.5 text-zinc-500" />
                            <input
                              type="text"
                              placeholder="Search in messages"
                              className="bg-transparent text-white placeholder-zinc-500 focus:outline-none flex-1 text-xs"
                            />
                          </div>
                        </div>

                        {/* Primary DM Thread with Story Character */}
                        <div
                          onClick={() => setActiveIgDmChat("primary")}
                          className="px-4 py-3 flex items-center gap-3 hover:bg-zinc-900/50 active:bg-zinc-900 transition cursor-pointer"
                        >
                          <div className="relative shrink-0">
                            <div className="w-13 h-13 rounded-full overflow-hidden bg-zinc-800 border border-white/10">
                              <img
                                src={
                                  resolveMediaUrl(scenes[0]?.avatar) ||
                                  "https://images.unsplash.com/photo-1544005313-94ddf0286df2?auto=format&fit=crop&w=200&q=80"
                                }
                                alt="Avatar"
                                className="w-full h-full object-cover"
                              />
                            </div>
                            <span className="w-3.5 h-3.5 rounded-full bg-emerald-500 border-2 border-black absolute bottom-0 right-0" />
                          </div>

                          <div className="min-w-0 flex-1">
                            <div className="flex items-center justify-between">
                              <span className="text-xs font-bold text-white truncate">
                                {resolveCharacterName(scenes[0]?.sender) || phoneOwner || "Klara"}
                              </span>
                              <span className="text-[10px] text-zinc-400">Now</span>
                            </div>
                            <p className="text-xs text-zinc-300 truncate mt-0.5 leading-relaxed font-semibold">
                              {interpolate(
                                visibleScenes[visibleScenes.length - 1]?.text ||
                                  scenes[0]?.text ||
                                  "Malam ini suasananya aneh banget..."
                              )}
                            </p>
                          </div>

                          <button
                            type="button"
                            className="text-zinc-400 hover:text-white shrink-0 p-1"
                          >
                            <Camera className="w-5 h-5" />
                          </button>
                        </div>

                        {/* Secondary Mock IG Thread */}
                        <div
                          onClick={() => setActiveIgDmChat("secondary")}
                          className="px-4 py-3 flex items-center gap-3 hover:bg-zinc-900/50 active:bg-zinc-900 transition cursor-pointer"
                        >
                          <div className="w-13 h-13 rounded-full overflow-hidden bg-zinc-800 shrink-0 border border-white/10">
                            <img
                              src="https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=200&q=80"
                              alt="Avatar"
                              className="w-full h-full object-cover"
                            />
                          </div>

                          <div className="min-w-0 flex-1">
                            <div className="flex items-center justify-between">
                              <span className="text-xs font-bold text-white truncate">
                                lee.junyoung
                              </span>
                              <span className="text-[10px] text-zinc-500">2h ago</span>
                            </div>
                            <p className="text-xs text-zinc-400 truncate mt-0.5 leading-relaxed">
                              Sent a reel · Ketuk untuk melihat
                            </p>
                          </div>

                          <button
                            type="button"
                            className="text-zinc-400 hover:text-white shrink-0 p-1"
                          >
                            <Camera className="w-5 h-5" />
                          </button>
                        </div>
                      </div>
                    )
                  ) : instagramTab === "profile" ? (
                    /* ── PROFILE VIEW ── */
                    <div className="space-y-4 pt-3">
                      {/* Avatar & Stats Row */}
                      <div className="px-4 flex items-center justify-between gap-4">
                        <div className="w-18 h-18 rounded-full overflow-hidden bg-zinc-800 border-2 border-white/20 shrink-0">
                          <img
                            src="https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=300&q=80"
                            alt="avatar"
                            className="w-full h-full object-cover"
                          />
                        </div>
                        <div className="flex-1 flex items-center justify-around text-center">
                          <div>
                            <div className="font-bold text-sm text-white">6</div>
                            <div className="text-[11px] text-zinc-400">Posts</div>
                          </div>
                          <div>
                            <div className="font-bold text-sm text-white">1.204</div>
                            <div className="text-[11px] text-zinc-400">Followers</div>
                          </div>
                          <div>
                            <div className="font-bold text-sm text-white">389</div>
                            <div className="text-[11px] text-zinc-400">Following</div>
                          </div>
                        </div>
                      </div>

                      {/* Bio */}
                      <div className="px-4 text-xs space-y-0.5">
                        <div className="font-bold text-white">{phoneOwner || "kwon ohyul"}</div>
                        <div className="text-zinc-300">artist & creator · altverse official</div>
                      </div>

                      {/* Profile Buttons */}
                      <div className="px-4 flex items-center gap-2">
                        <button
                          type="button"
                          className="flex-1 py-1.5 rounded-lg bg-zinc-800 hover:bg-zinc-700 text-xs font-semibold text-white transition text-center"
                        >
                          Edit profile
                        </button>
                        <button
                          type="button"
                          className="flex-1 py-1.5 rounded-lg bg-zinc-800 hover:bg-zinc-700 text-xs font-semibold text-white transition text-center"
                        >
                          Share profile
                        </button>
                        <button
                          type="button"
                          className="px-2.5 py-1.5 rounded-lg bg-zinc-800 hover:bg-zinc-700 text-xs text-white transition flex items-center justify-center"
                        >
                          <Plus className="w-3.5 h-3.5" />
                        </button>
                      </div>

                      {/* Grid Tabs */}
                      <div className="flex border-b border-zinc-800 mt-2">
                        <button
                          type="button"
                          className="flex-1 py-2 flex justify-center border-b-2 border-white text-white cursor-pointer"
                        >
                          <Grid className="w-5 h-5" />
                        </button>
                        <button
                          type="button"
                          className="flex-1 py-2 flex justify-center text-zinc-500 cursor-pointer hover:text-zinc-300"
                        >
                          <Film className="w-5 h-5" />
                        </button>
                        <button
                          type="button"
                          className="flex-1 py-2 flex justify-center text-zinc-500 cursor-pointer hover:text-zinc-300"
                        >
                          <User className="w-5 h-5" />
                        </button>
                      </div>

                      {/* 3x3 Photo Grid with Liquid Glass rounded edges */}
                      <div className="grid grid-cols-3 gap-1 p-1">
                        {profilePhotos.map((photo, i) => (
                          <div
                            key={i}
                            onClick={() => setSelectedPhotoPreview(photo)}
                            className="aspect-square rounded-xl bg-zinc-900 overflow-hidden cursor-pointer group relative"
                          >
                            <img
                              src={photo}
                              alt={`Art ${i + 1}`}
                              className="w-full h-full object-cover group-hover:scale-105 transition duration-300"
                            />
                          </div>
                        ))}
                      </div>
                    </div>
                  ) : (
                    /* ── FEED VIEW ── */
                    <div>
                      {/* Integrated Stories Tray with Glowing Gradient Rings */}
                      <div className="flex items-center gap-3.5 px-3 py-3 border-b border-zinc-800/60 overflow-x-auto no-scrollbar">
                        {stories.map((st, i) => (
                          <div
                            key={i}
                            onClick={() =>
                              setActiveStoryModal({
                                name: st.name,
                                avatar: resolveMediaUrl(st.avatar) || st.avatar,
                                image:
                                  resolveMediaUrl(
                                    displayPosts[i % displayPosts.length]?.image_url ||
                                      displayPosts[i % displayPosts.length]?.image
                                  ) ||
                                  resolveMediaUrl(st.avatar) ||
                                  st.avatar,
                              })
                            }
                            className="flex flex-col items-center gap-1 shrink-0 cursor-pointer group"
                          >
                            <div className="relative shrink-0">
                              <div
                                className={`p-[2.5px] rounded-full shrink-0 ${
                                  st.isUser
                                    ? "bg-zinc-800"
                                    : "bg-gradient-to-tr from-[#FFDC80] via-[#FD1D1D] to-[#833AB4] shadow-[0_0_12px_rgba(253,29,29,0.35)]"
                                }`}
                              >
                                <div className="w-15 h-15 rounded-full overflow-hidden bg-black p-[2px] shrink-0 aspect-square">
                                  <img
                                    src={st.avatar}
                                    alt={st.name}
                                    className="w-full h-full rounded-full object-cover group-hover:scale-105 transition"
                                  />
                                </div>
                              </div>
                              {st.isUser && (
                                <div className="absolute bottom-0 right-0 w-4.5 h-4.5 rounded-full bg-sky-500 border-2 border-black flex items-center justify-center text-white text-[11px] font-bold">
                                  +
                                </div>
                              )}
                            </div>
                            <span className="text-[10px] text-white/90 truncate max-w-[64px] text-center font-medium">
                              {st.name}
                            </span>
                          </div>
                        ))}
                      </div>

                      {/* Feed Posts */}
                      <div className="divide-y divide-zinc-800/60">
                        {displayPosts.map((post: any, i: number) => {
                          const fallbackImgs = [
                            "https://images.unsplash.com/photo-1517841905240-472988babdf9?auto=format&fit=crop&w=800&q=80",
                            "https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=800&q=80",
                            "https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=800&q=80",
                            "https://images.unsplash.com/photo-1519085360753-af0119f7cbe7?auto=format&fit=crop&w=800&q=80",
                          ];
                          const img =
                            resolveMediaUrl(post.image_url || post.image) ||
                            fallbackImgs[i % fallbackImgs.length];
                          const handle =
                            post.handle || post.username || post.author || "karakter";
                          const isLiked = Boolean(likedPosts[post.id || i]);
                          const isBookmarked = Boolean(bookmarkedPosts[post.id || i]);
                          const currentLikes =
                            (post.likes ?? 248) + (isLiked ? 1 : 0);

                          return (
                            <div key={i} className="py-2.5 space-y-2">
                              {/* Post Header */}
                              <div className="px-3 flex items-center justify-between">
                                <div
                                  onClick={() => setInstagramTab("profile")}
                                  className="flex items-center gap-2.5 cursor-pointer"
                                >
                                  <div className="w-8 h-8 rounded-full overflow-hidden bg-zinc-800 border border-white/10 shrink-0">
                                    <img
                                      src={
                                        resolveMediaUrl(post.avatar) ||
                                        "https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=200&q=80"
                                      }
                                      alt={handle}
                                      className="w-full h-full object-cover"
                                    />
                                  </div>
                                  <span className="text-xs font-bold text-white">
                                    {handle}
                                  </span>
                                </div>
                                <button
                                  type="button"
                                  className="text-zinc-400 hover:text-white"
                                >
                                  <MoreHorizontal className="w-4 h-4" />
                                </button>
                              </div>

                              {/* Guaranteed Post Photo (Never Empty!) */}
                              <div
                                onDoubleClick={() => {
                                  setLikedPosts((prev) => ({
                                    ...prev,
                                    [post.id || i]: true,
                                  }));
                                  playBuiltInSound("ping");
                                }}
                                className="w-full aspect-square bg-zinc-950 overflow-hidden cursor-pointer select-none"
                              >
                                <img
                                  src={img}
                                  alt={post.caption || "Instagram post"}
                                  className="w-full h-full object-cover hover:scale-[1.01] transition duration-300"
                                />
                              </div>

                              {/* Action Bar (Heart, Comment, Repost, DM, Bookmark) */}
                              <div className="px-3 flex items-center justify-between pt-1">
                                <div className="flex items-center gap-4 text-white">
                                  <button
                                    type="button"
                                    onClick={() => {
                                      setLikedPosts((prev) => ({
                                        ...prev,
                                        [post.id || i]: !isLiked,
                                      }));
                                      playBuiltInSound("ping");
                                    }}
                                    className="cursor-pointer transition active:scale-125"
                                  >
                                    <Heart
                                      className={`w-6 h-6 ${
                                        isLiked
                                          ? "text-rose-500 fill-rose-500"
                                          : "text-white"
                                      }`}
                                    />
                                  </button>
                                  <button
                                    type="button"
                                    onClick={() => {
                                      setInstagramTab("direct");
                                      setActiveIgDmChat("primary");
                                    }}
                                    className="cursor-pointer hover:opacity-80"
                                    title="Komentar / Kirim DM"
                                  >
                                    <MessageCircle className="w-6 h-6 text-white" />
                                  </button>
                                  <button
                                    type="button"
                                    onClick={() => toast.info("Repost berhasil")}
                                    className="cursor-pointer hover:opacity-80"
                                  >
                                    <Repeat className="w-5 h-5 text-white" />
                                  </button>
                                  <button
                                    type="button"
                                    onClick={() => {
                                      setInstagramTab("direct");
                                      setActiveIgDmChat("primary");
                                    }}
                                    className="cursor-pointer hover:opacity-80"
                                    title="Kirim ke DM"
                                  >
                                    <Send className="w-5 h-5 text-white rotate-12" />
                                  </button>
                                </div>

                                <button
                                  type="button"
                                  onClick={() => {
                                    setBookmarkedPosts((prev) => ({
                                      ...prev,
                                      [post.id || i]: !isBookmarked,
                                    }));
                                  }}
                                  className="cursor-pointer hover:opacity-80"
                                >
                                  <Bookmark
                                    className={`w-5 h-5 ${
                                      isBookmarked
                                        ? "text-white fill-white"
                                        : "text-white"
                                    }`}
                                  />
                                </button>
                              </div>

                              {/* Like Counter */}
                              <div className="px-3 text-xs text-white">
                                <span>
                                  Liked by{" "}
                                  <strong>{post.likedBy || "lee.junyoung"}</strong>{" "}
                                  and{" "}
                                  <strong>
                                    {currentLikes.toLocaleString()} others
                                  </strong>
                                </span>
                              </div>

                              {/* Caption */}
                              <div className="px-3 text-xs text-zinc-200 leading-relaxed">
                                <strong className="mr-1.5 text-white">
                                  {handle}
                                </strong>
                                {post.caption || post.text}
                              </div>

                              {/* Timestamp */}
                              <div className="px-3 text-[10px] text-zinc-500 uppercase tracking-tight">
                                {post.timeAgo || "1 hour ago"}
                              </div>
                            </div>
                          );
                        })}
                      </div>
                    </div>
                  )}
                </div>

                {/* ── Instagram Bottom Tab Bar (Fixed & Correctly Routed) ── */}
                <div className="px-6 py-2.5 border-t border-zinc-800/80 bg-zinc-950/90 backdrop-blur-xl flex items-center justify-between text-white shrink-0">
                  <button
                    type="button"
                    onClick={() => {
                      setInstagramTab("feed");
                      setActiveIgDmChat(null);
                    }}
                    className={`cursor-pointer transition ${
                      instagramTab === "feed" ? "opacity-100 scale-105" : "opacity-60"
                    }`}
                  >
                    <Home className="w-6 h-6 fill-current" />
                  </button>
                  <button
                    type="button"
                    onClick={() => toast.info("Reels")}
                    className="cursor-pointer opacity-60 hover:opacity-100 transition"
                  >
                    <Film className="w-6 h-6" />
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setInstagramTab("direct");
                      setActiveIgDmChat(null);
                    }}
                    className={`cursor-pointer transition relative ${
                      instagramTab === "direct" ? "opacity-100 scale-105 text-sky-400" : "opacity-60 hover:opacity-100"
                    }`}
                    title="Direct Messages"
                  >
                    <Send className="w-5 h-5 rotate-12" />
                    <span className="w-2 h-2 rounded-full bg-rose-500 absolute -top-1 -right-1" />
                  </button>
                  <button
                    type="button"
                    onClick={() => toast.info("Explore / Search")}
                    className="cursor-pointer opacity-60 hover:opacity-100 transition"
                  >
                    <Search className="w-6 h-6" />
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setInstagramTab("profile");
                      setActiveIgDmChat(null);
                    }}
                    className={`cursor-pointer transition rounded-full ${
                      instagramTab === "profile"
                        ? "ring-2 ring-white scale-105"
                        : "opacity-60"
                    }`}
                  >
                    <div className="w-6 h-6 rounded-full overflow-hidden bg-zinc-800">
                      <img
                        src="https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=200&q=80"
                        alt="Profile"
                        className="w-full h-full object-cover"
                      />
                    </div>
                  </button>
                </div>
              </div>
            );
          })()}

          {/* 6. X / TWITTER APP (iOS 26 Liquid Glass Borderless Feed & Dynamic FAB) */}
          {screen === "x" && (
            <div className="flex-1 flex flex-col bg-zinc-950 text-white select-none relative">
              {/* Translucent Smoky Header */}
              <div className="px-4 py-2.5 border-b border-white/10 flex items-center justify-between bg-zinc-950/80 backdrop-blur-2xl shrink-0 sticky top-0 z-20">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-sky-400 hover:text-sky-300 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <div className="flex items-center gap-2">
                  <IosRealIcon appKey="x" size={22} />
                  <span className="text-xs font-black tracking-tight">Timeline 𝕏</span>
                </div>
                <button
                  onClick={() => {
                    advanceScene();
                    setScreen("messages");
                  }}
                  className="text-[11px] text-sky-400 font-bold hover:underline cursor-pointer"
                >
                  Ke Chat →
                </button>
              </div>

              {/* Interactive Post on X Composer Card */}
              <div className="p-3.5 m-3 rounded-2xl bg-zinc-900/60 backdrop-blur-xl border border-white/10 shadow-xl space-y-2.5">
                <div className="flex items-center justify-between">
                  <div className="flex items-center gap-2">
                    <div className="w-8 h-8 rounded-full bg-zinc-800 text-zinc-200 flex items-center justify-center font-bold text-xs border border-white/20">
                      {readerName[0]?.toUpperCase() || "U"}
                    </div>
                    <span className="px-2.5 py-0.5 rounded-full bg-sky-500/10 border border-sky-400/30 text-[10px] text-sky-400 font-bold">
                      Everyone · AU
                    </span>
                  </div>
                  <button
                    type="button"
                    onClick={() => {
                      if (!postComposerText.trim()) return;
                      const newTw = {
                        name: readerName,
                        sender: readerName,
                        handle: readerName.toLowerCase().replace(/\s+/g, "_"),
                        text: postComposerText.trim(),
                        time: "Baru saja",
                        retweets: 1,
                        likes: 12,
                      };
                      setLiveXPosts((prev) => [newTw, ...prev]);
                      setPostComposerText("");
                      playBuiltInSound("ping");
                      toast.success("Cuitan berhasil dikirim ke X!");
                      advanceScene();
                    }}
                    className="px-4 py-1.5 rounded-full bg-white text-black text-xs font-black hover:bg-zinc-200 transition cursor-pointer shadow-md"
                  >
                    Post
                  </button>
                </div>
                <textarea
                  value={postComposerText}
                  onChange={(e) => setPostComposerText(e.target.value)}
                  placeholder="Apa yang sedang terjadi? Tulis cuitanmu..."
                  rows={2}
                  className="w-full bg-transparent border-0 text-xs text-white placeholder-zinc-500 focus:outline-none resize-none leading-relaxed"
                />
              </div>

              {/* Borderless Smoky Liquid Glass Feed */}
              <div className="flex-1 overflow-y-auto pb-16 space-y-2">
                {liveXPosts.length === 0 ? (
                  <div className="text-center text-xs text-zinc-500 py-12 px-4">
                    Belum ada cuitan X / Twitter di HP ini.
                  </div>
                ) : (
                  liveXPosts.map((tw: any, i: number) => (
                    <div
                      key={i}
                      className="mx-3 p-3.5 rounded-2xl bg-zinc-900/40 backdrop-blur-md border border-white/8 hover:border-white/15 transition shadow-lg space-y-2"
                    >
                      <div className="flex items-center justify-between text-xs">
                        <div className="flex items-center gap-1.5">
                          <div className="w-7 h-7 rounded-full bg-zinc-800 border border-white/10 flex items-center justify-center text-[11px] font-bold text-white">
                            {(tw.name || tw.sender || "K")[0]}
                          </div>
                          <div>
                            <span className="font-extrabold mr-1 text-white">
                              {interpolate(tw.name || tw.sender || "Karakter")}
                            </span>
                            <span className="text-[11px] text-zinc-500">
                              @{tw.handle || "user"}
                            </span>
                          </div>
                        </div>
                        <span className="text-[10px] text-zinc-500 font-medium">
                          {tw.time || "Baru saja"}
                        </span>
                      </div>
                      <p className="text-xs text-zinc-100 leading-relaxed whitespace-pre-line tracking-wide pl-8">
                        {interpolate(tw.text || tw.content)}
                      </p>
                      <div className="flex items-center gap-6 pt-1 text-[11px] text-zinc-400 pl-8">
                        <button type="button" onClick={() => toast.info("Komentar")} className="flex items-center gap-1 hover:text-sky-400 cursor-pointer">
                          <MessageCircle className="w-3.5 h-3.5" />
                          <span>4</span>
                        </button>
                        <button type="button" onClick={() => toast.info("Repost")} className="flex items-center gap-1 hover:text-emerald-400 cursor-pointer">
                          <Repeat className="w-3.5 h-3.5" />
                          <span>{tw.retweets ?? 18}</span>
                        </button>
                        <button type="button" onClick={() => toast.info("Disukai")} className="flex items-center gap-1 hover:text-rose-400 cursor-pointer">
                          <Heart className="w-3.5 h-3.5" />
                          <span>{tw.likes ?? 142}</span>
                        </button>
                      </div>
                    </div>
                  ))
                )}
              </div>

              {/* Floating Dynamic FAB (New Post Button) */}
              <button
                type="button"
                onClick={() => {
                  window.scrollTo({ top: 0, behavior: "smooth" });
                  toast.info("Tulis cuitan baru di atas");
                }}
                className="absolute bottom-4 right-4 px-4 py-2.5 rounded-full bg-white text-black font-extrabold text-xs shadow-2xl backdrop-blur-xl flex items-center gap-1.5 active:scale-95 transition cursor-pointer hover:bg-zinc-100 z-30"
              >
                <Plus className="w-4 h-4 stroke-[3]" />
                <span>Post</span>
              </button>
            </div>
          )}

          {/* DEDICATED SCREEN: BANK / E-WALLET TRANSFER */}
          {screen === "bank" && (
            <div className="flex-1 flex flex-col bg-zinc-950 text-white">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-sky-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <div className="flex items-center gap-1.5">
                  <CreditCard className="w-4 h-4 text-sky-400" />
                  <span className="text-xs font-extrabold">AltBank Mobile</span>
                </div>
                <span />
              </div>

              <div className="flex-1 p-6 flex flex-col items-center justify-center text-center space-y-5">
                <div className="w-16 h-16 rounded-full bg-emerald-500/20 text-emerald-400 border border-emerald-500/30 flex items-center justify-center shadow-lg">
                  <Check className="w-8 h-8 stroke-[3]" />
                </div>

                <div className="space-y-1">
                  <span className="text-[11px] font-extrabold text-emerald-400 uppercase tracking-wider">
                    Transfer Berhasil
                  </span>
                  <div className="text-2xl font-black text-white">
                    {interpolate(visibleScenes[visibleScenes.length - 1]?.text) || "Rp 500.000"}
                  </div>
                </div>

                <div className="w-full max-w-[270px] p-4 rounded-2xl bg-zinc-900 border border-zinc-800 text-xs text-left space-y-2">
                  <div className="flex justify-between text-zinc-400">
                    <span>Penerima</span>
                    <strong className="text-zinc-200">
                      {visibleScenes[visibleScenes.length - 1]?.contact ||
                        visibleScenes[visibleScenes.length - 1]?.sender ||
                        phoneOwner}
                    </strong>
                  </div>
                  <div className="flex justify-between text-zinc-400">
                    <span>Waktu</span>
                    <span className="text-zinc-200">{storyClock} WIB</span>
                  </div>
                  <div className="flex justify-between text-zinc-400">
                    <span>No. Referensi</span>
                    <span className="font-mono text-[10px] text-zinc-300">
                      TRX-2026-94819
                    </span>
                  </div>
                </div>

                <button
                  type="button"
                  onClick={() => {
                    advanceScene();
                    setScreen("messages");
                  }}
                  className="w-full max-w-[270px] py-3 rounded-full bg-sky-600 hover:bg-sky-500 text-xs font-extrabold text-white cursor-pointer transition shadow"
                >
                  Selesai & Lanjut Cerita →
                </button>
              </div>
            </div>
          )}

          {/* DEDICATED SCREEN: YOUTUBE PLAYER */}
          {screen === "youtube" && (
            <div className="flex-1 flex flex-col bg-zinc-950 text-white">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-red-500 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <div className="flex items-center gap-1.5">
                  <IosRealIcon appKey="youtube" size={20} />
                  <span className="text-xs font-extrabold">YouTube</span>
                </div>
                <span />
              </div>

              <div className="flex-1 p-4 space-y-4 overflow-y-auto">
                <div className="w-full aspect-video rounded-2xl bg-zinc-900 border border-zinc-800 flex items-center justify-center relative overflow-hidden group">
                  <Play className="w-12 h-12 text-white/90 group-hover:scale-110 transition drop-shadow-md" />
                  <span className="absolute bottom-2 right-2 px-1.5 py-0.5 rounded bg-black/80 text-[10px] font-bold">
                    14:20
                  </span>
                </div>

                <div className="space-y-2">
                  <h3 className="text-xs font-extrabold leading-snug">
                    {interpolate(visibleScenes[visibleScenes.length - 1]?.text) ||
                      "VLOG: Rahasia yang Tak Boleh Terungkap"}
                  </h3>
                  <div className="flex items-center justify-between text-[11px] text-zinc-400">
                    <span>128 rb x ditonton · 2 hari lalu</span>
                    <button className="px-3 py-1 rounded-full bg-white text-black font-extrabold text-[10px]">
                      Subscribe
                    </button>
                  </div>
                </div>

                <button
                  type="button"
                  onClick={() => {
                    advanceScene();
                    setScreen("messages");
                  }}
                  className="w-full py-2.5 rounded-full bg-red-600 hover:bg-red-500 text-xs font-extrabold text-white cursor-pointer transition shadow"
                >
                  Lanjut Cerita →
                </button>
              </div>
            </div>
          )}

          {/* DEDICATED SCREEN: SHOPEE DELIVERY */}
          {screen === "shopee" && (
            <div className="flex-1 flex flex-col bg-zinc-950 text-white">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-orange-950/80">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-orange-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <div className="flex items-center gap-1.5">
                  <IosRealIcon appKey="shopee" size={20} />
                  <span className="text-xs font-extrabold text-orange-400">Shopee Express</span>
                </div>
                <span />
              </div>

              <div className="flex-1 p-5 space-y-4 overflow-y-auto">
                <div className="p-4 rounded-2xl bg-zinc-900 border border-zinc-800 space-y-3">
                  <div className="flex items-center gap-2 text-xs font-extrabold text-orange-400">
                    <ShoppingBag className="w-4 h-4" />
                    <span>Paket Dalam Pengantaran</span>
                  </div>
                  <p className="text-xs text-zinc-300 leading-relaxed">
                    {interpolate(visibleScenes[visibleScenes.length - 1]?.text) ||
                      "Kurir sedang menuju ke lokasi pengantaran Anda..."}
                  </p>
                  <div className="text-[10px] text-zinc-500">No. Resi: SPXID048194819</div>
                </div>

                <button
                  type="button"
                  onClick={() => {
                    advanceScene();
                    setScreen("messages");
                  }}
                  className="w-full py-2.5 rounded-full bg-orange-600 hover:bg-orange-500 text-xs font-extrabold text-white cursor-pointer transition shadow"
                >
                  Lanjut Cerita →
                </button>
              </div>
            </div>
          )}

          {/* DEDICATED SCREEN: FACETIME VIDEO CALL */}
          {screen === "facetime" && (
            <div className="flex-1 flex flex-col justify-between p-6 bg-gradient-to-b from-zinc-900 via-zinc-950 to-black text-center relative overflow-hidden">
              <div className="mt-8 space-y-2 z-10">
                <div className="text-xs uppercase tracking-widest text-emerald-400 font-bold">
                  {callAccepted ? "FaceTime Terhubung" : "FaceTime Video Masuk..."}
                </div>
                <div className="text-2xl font-black text-white">
                  {resolveCharacterName(callScene?.caller || callScene?.sender) || phoneOwner}
                </div>
              </div>

              <div className="my-auto p-4 rounded-3xl bg-zinc-900/80 border border-white/10 backdrop-blur-md z-10 space-y-3">
                <div className="w-20 h-20 rounded-full bg-emerald-500/20 text-emerald-400 mx-auto flex items-center justify-center">
                  <Video className="w-10 h-10" />
                </div>
                {callAccepted && (
                  <p className="text-xs text-zinc-200 leading-relaxed italic">
                    &ldquo;{interpolate(callScene?.transcript || callScene?.text || "Hai, bisa bicara sebentar?")}&rdquo;
                  </p>
                )}
              </div>

              <div className="flex items-center justify-around pb-6 z-10">
                {!callAccepted && (
                  <button
                    onClick={() => {
                      setCallAccepted(true);
                      playBuiltInSound("chime");
                    }}
                    className="w-16 h-16 rounded-full bg-emerald-500 text-white flex items-center justify-center shadow-lg cursor-pointer"
                  >
                    <Phone className="w-7 h-7" />
                  </button>
                )}
                <button
                  onClick={() => setScreen("messages")}
                  className="w-16 h-16 rounded-full bg-rose-600 text-white flex items-center justify-center shadow-lg cursor-pointer"
                >
                  <PhoneOff className="w-7 h-7" />
                </button>
              </div>
            </div>
          )}

          {/* 7. NOTES APP */}
          {screen === "notes" && (
            <div className="flex-1 flex flex-col bg-zinc-950">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-amber-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <div className="flex items-center gap-2">
                  <IosRealIcon appKey="notes" size={22} />
                  <span className="text-xs font-extrabold">Notes</span>
                </div>
                <span className="text-[10px] text-zinc-400">{notes.length}</span>
              </div>

              <div className="flex-1 p-4 space-y-3 overflow-y-auto">
                {notes.length === 0 ? (
                  <div className="text-center text-xs text-zinc-500 py-12">
                    Belum ada catatan tersimpan.
                  </div>
                ) : (
                  notes.map((n: any, idx: number) => {
                    const nid = String(n.id || idx + 1);
                    const isLockedNote =
                      Boolean(n.locked) && !unlockedNotes.includes(nid);
                    return (
                      <div
                        key={idx}
                        className="p-3.5 rounded-2xl bg-amber-500/10 border border-amber-400/25 space-y-1"
                      >
                        <div className="flex items-center justify-between">
                          <span className="text-xs font-extrabold text-amber-300">
                            {n.title || `Catatan #${idx + 1}`}
                          </span>
                          {isLockedNote && (
                            <Lock className="w-3.5 h-3.5 text-amber-400" />
                          )}
                        </div>
                        <p className="text-xs text-zinc-200 whitespace-pre-line leading-relaxed">
                          {isLockedNote
                            ? "🔒 Catatan ini masih terkunci. Baca percakapan lebih lanjut untuk membukanya."
                            : n.content || n.body || n.text}
                        </p>
                      </div>
                    );
                  })
                )}
              </div>
            </div>
          )}

          {/* 8. PHOTOS APP */}
          {screen === "photos" && (
            <div className="flex-1 flex flex-col bg-zinc-950">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-sky-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <div className="flex items-center gap-2">
                  <IosRealIcon appKey="photos" size={22} />
                  <span className="text-xs font-extrabold">Photos</span>
                </div>
                <span className="text-[10px] text-zinc-400">
                  {photos.length}
                </span>
              </div>

              <div className="flex-1 p-3 grid grid-cols-2 gap-2.5 overflow-y-auto">
                {photos.length === 0 ? (
                  <div className="col-span-2 text-center text-xs text-zinc-500 py-12">
                    Belum ada foto di galeri HP ini.
                  </div>
                ) : (
                  photos.map((ph: any, idx: number) => {
                    const url = resolveMediaUrl(ph.url || ph.image_url || ph);
                    return (
                      <div
                        key={idx}
                        className="rounded-xl overflow-hidden border border-zinc-800 bg-zinc-900 flex flex-col"
                      >
                        {url && (
                          <img
                            src={url}
                            alt={ph.caption || "Foto"}
                            className="w-full aspect-square object-cover"
                          />
                        )}
                        {ph.caption && (
                          <div className="p-2 text-[11px] text-zinc-300">
                            {ph.caption}
                          </div>
                        )}
                      </div>
                    );
                  })
                )}
              </div>
            </div>
          )}

          {/* 9. SAFARI / CHECKPOINT SWITCHER */}
          {screen === "safari" && (
            <div className="flex-1 flex flex-col bg-zinc-950">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-indigo-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <div className="flex items-center gap-2">
                  <IosRealIcon appKey="safari" size={22} />
                  <span className="text-xs font-extrabold">
                    Pilih Checkpoint Alur
                  </span>
                </div>
                <span />
              </div>

              <div className="p-4 space-y-2.5">
                {checkpoints.length === 0 ? (
                  <div className="text-center text-xs text-zinc-500 py-8">
                    Hanya ada 1 checkpoint utama pada episode ini.
                  </div>
                ) : (
                  checkpoints.map((cp: any, idx: number) => (
                    <button
                      key={idx}
                      onClick={() => {
                        setActiveCheckpointIdx(idx);
                        setRevealedCount(1);
                        setScreen("messages");
                      }}
                      className={`w-full p-3.5 rounded-2xl border text-left text-xs font-bold flex items-center justify-between cursor-pointer ${
                        activeCheckpointIdx === idx
                          ? "bg-indigo-600/30 border-indigo-400 text-white"
                          : "bg-zinc-900 border-zinc-800 text-zinc-300"
                      }`}
                    >
                      <span>{cp.title || `Checkpoint #${idx + 1}`}</span>
                      <span className="text-[10px] opacity-75">
                        {Array.isArray(cp.scenes) ? cp.scenes.length : 0} adegan
                      </span>
                    </button>
                  ))
                )}
              </div>
            </div>
          )}

          {/* 10. PHONE DIALER / CONTACTS */}
          {screen === "phone" && (
            <div className="flex-1 flex flex-col bg-zinc-950 p-4 space-y-4">
              <div className="flex items-center justify-between border-b border-zinc-800 pb-3">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-emerald-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-extrabold">Panggilan & Kontak</span>
                <span />
              </div>
              {callScene ? (
                <button
                  onClick={() => {
                    setCallAccepted(false);
                    setScreen("call");
                  }}
                  className="w-full p-4 rounded-2xl bg-emerald-500/20 border border-emerald-500/40 flex items-center justify-between text-xs font-bold text-emerald-300 cursor-pointer"
                >
                  <span>
                    Panggilan Masuk: {resolveCharacterName(callScene.caller || callScene.sender) || "Misterius"}
                  </span>
                  <Phone className="w-4 h-4" />
                </button>
              ) : (
                <div className="text-center text-xs text-zinc-500 py-10">
                  Tidak ada panggilan aktif saat ini.
                </div>
              )}
            </div>
          )}

          {/* 11. WEATHER APP */}
          {screen === "weather" && (
            <div className="flex-1 flex flex-col justify-between p-6 bg-gradient-to-b from-sky-900 via-indigo-950 to-zinc-950 text-center">
              <div className="flex items-center justify-between">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-sky-300 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-bold">Cuaca Kota</span>
                <span />
              </div>
              <div className="my-auto space-y-2">
                <div className="text-sm font-bold uppercase tracking-widest text-sky-300">
                  {city}
                </div>
                <div className="text-6xl font-black">{formatTemp(weatherTemp)}</div>
                <div className="text-sm font-semibold text-zinc-200">
                  {weatherCond}
                </div>
              </div>
              <div className="text-[11px] text-zinc-400">
                Diperbarui untuk waktu cerita {storyClock}
              </div>
            </div>
          )}

          {/* 12. CALENDAR APP */}
          {screen === "calendar" && (
            <div className="flex-1 flex flex-col bg-zinc-950 p-4 space-y-4">
              <div className="flex items-center justify-between border-b border-zinc-800 pb-3">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-rose-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-extrabold">Kalender Cerita</span>
                <span />
              </div>
              <div className="p-4 rounded-2xl bg-zinc-900 border border-zinc-800 space-y-1">
                <div className="text-xs font-extrabold text-rose-400">
                  {storyDate}
                </div>
                <div className="text-sm font-bold">
                  {currentCheckpoint?.title || "Hari Kejadian Utama"}
                </div>
                <p className="text-xs text-zinc-400">
                  Semua pesan dan catatan pada HP {phoneOwner} tercatat pada
                  tanggal ini.
                </p>
              </div>
            </div>
          )}

          {/* 13. MUSIC APP */}
          {screen === "music" && (
            <div className="flex-1 flex flex-col justify-between p-6 bg-gradient-to-b from-rose-950 via-zinc-950 to-black text-center">
              <div className="flex items-center justify-between">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-rose-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-extrabold">Apple Music</span>
                <span />
              </div>
              <div className="my-auto space-y-4 flex flex-col items-center">
                <IosRealIcon appKey="music" size={88} />
                <div>
                  <div className="text-base font-extrabold">
                    Soundtrack Cerita {phoneOwner}
                  </div>
                  <div className="text-xs text-zinc-400">
                    AltVerse Original Ambience
                  </div>
                </div>
              </div>
              <div className="text-[11px] text-zinc-500">
                Gunakan tombol BGM di bar atas halaman jika penulis menyertakan
                musik latar.
              </div>
            </div>
          )}

          {/* 14. SETTINGS APP */}
          {screen === "settings" && (
            <div className="flex-1 flex flex-col bg-zinc-950 p-4 space-y-4">
              <div className="flex items-center justify-between border-b border-zinc-800 pb-3">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-sky-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-extrabold">Pengaturan iPhone</span>
                <span />
              </div>

              <div className="p-4 rounded-2xl bg-zinc-900 border border-zinc-800 flex items-center justify-between">
                <div className="space-y-0.5">
                  <div className="text-xs font-extrabold">
                    Tampilan Aplikasi Pesan
                  </div>
                  <div className="text-[11px] text-zinc-400">
                    {isDarkAppearance ? "Mode Gelap (Dark)" : "Mode Terang (Light)"}
                  </div>
                </div>
                <button
                  type="button"
                  onClick={() => setIsDarkAppearance((v) => !v)}
                  className="p-2.5 rounded-xl bg-zinc-800 text-amber-400 cursor-pointer"
                >
                  {isDarkAppearance ? (
                    <Sun className="w-4 h-4" />
                  ) : (
                    <Moon className="w-4 h-4 text-indigo-400" />
                  )}
                </button>
              </div>

              <button
                type="button"
                onClick={() => setShowRestartConfirm(true)}
                className="w-full p-3.5 rounded-2xl bg-rose-500/15 border border-rose-500/30 text-rose-400 text-xs font-extrabold flex items-center justify-center gap-2 cursor-pointer"
              >
                <RotateCcw className="w-4 h-4" />
                <span>Ulangi Bacaan HP dari Awal</span>
              </button>
            </div>
          )}

          {/* 15. INCOMING CALL OVERLAY */}
          {screen === "call" && (
            <div className="flex-1 flex flex-col justify-between p-6 bg-gradient-to-b from-emerald-950 via-zinc-950 to-black text-center">
              <div className="mt-10 space-y-2">
                <div className="text-xs uppercase tracking-widest text-emerald-400 font-bold">
                  {callAccepted ? "Panggilan Terhubung" : "Panggilan Masuk..."}
                </div>
                <div className="text-2xl font-black">
                  {resolveCharacterName(callScene?.caller || callScene?.sender) ||
                    "Nomor Tak Dikenal"}
                </div>
              </div>

              {callAccepted && (
                <div className="p-4 rounded-2xl bg-white/10 border border-white/15 text-xs leading-relaxed">
                  {callScene?.transcript ||
                    callScene?.dialogue ||
                    callScene?.text ||
                    "Halo? Jangan percaya siapa pun malam ini..."}
                </div>
              )}

              <div className="flex items-center justify-around pb-6">
                {!callAccepted && (
                  <button
                    onClick={() => setCallAccepted(true)}
                    className="w-16 h-16 rounded-full bg-emerald-500 text-white flex items-center justify-center shadow-lg cursor-pointer"
                  >
                    <Phone className="w-7 h-7" />
                  </button>
                )}
                <button
                  onClick={() => setScreen("messages")}
                  className="w-16 h-16 rounded-full bg-rose-600 text-white flex items-center justify-center shadow-lg cursor-pointer"
                >
                  <PhoneOff className="w-7 h-7" />
                </button>
              </div>
            </div>
          )}

          {/* 16. ENDING BLACKOUT */}
          {screen === "blackout" && (
            <div className="flex-1 flex flex-col items-center justify-center p-8 bg-black text-center space-y-6">
              <p className="font-display text-base italic text-zinc-200 leading-relaxed">
                {blackoutScene?.text ||
                  blackoutScene?.content ||
                  "Layar HP tiba-tiba mati... Bersambung ke episode berikutnya."}
              </p>
              <button
                onClick={() => setScreen("homescreen")}
                className="px-4 py-2 rounded-xl border border-zinc-700 text-xs font-bold text-zinc-300 cursor-pointer"
              >
                Kembali ke Homescreen
              </button>
            </div>
          )}
        </div>

        {/* Bottom Home Indicator Bar (Authentic iOS Swipe-up Bar) + Fiction Watermark */}
        <div
          onClick={() => {
            if (screen === "lockscreen") {
              setScreen(hasPasscode && !unlockedPin ? "passcode" : "homescreen");
            } else if (screen !== "homescreen") {
              setScreen("homescreen");
            }
          }}
          className="pt-1.5 pb-2 bg-black/95 flex flex-col items-center gap-1 border-t border-zinc-800/80 cursor-pointer group select-none shrink-0"
        >
          <span className="text-[9px] leading-none tracking-wide font-medium text-white/35 pointer-events-none">
            Altverse · Cerita Fiksi
          </span>
          <div className="w-36 h-1.5 rounded-full bg-white shadow-[0_0_8px_rgba(255,255,255,0.7)] group-hover:scale-105 group-active:scale-95 transition-all" />
        </div>

        {/* Instagram Story Viewer Modal */}
        {activeStoryModal && (
          <div
            onClick={() => setActiveStoryModal(null)}
            className="absolute inset-0 z-50 bg-black/95 flex flex-col justify-between p-4 animate-fade-in cursor-pointer select-none"
          >
            {/* Story Top Progress Bar */}
            <div className="space-y-2">
              <div className="w-full h-1 bg-white/30 rounded-full overflow-hidden">
                <div className="h-full bg-white rounded-full animate-pulse" />
              </div>
              <div className="flex items-center justify-between text-white">
                <div className="flex items-center gap-2">
                  <div className="w-8 h-8 rounded-full overflow-hidden bg-zinc-800 border border-white/20">
                    <img
                      src={resolveMediaUrl(activeStoryModal.avatar) || activeStoryModal.avatar}
                      alt={activeStoryModal.name}
                      className="w-full h-full object-cover"
                    />
                  </div>
                  <span className="text-xs font-bold">{activeStoryModal.name}</span>
                  <span className="text-[10px] text-zinc-400">Baru saja</span>
                </div>
                <button
                  type="button"
                  onClick={() => setActiveStoryModal(null)}
                  className="w-7 h-7 rounded-full bg-white/10 flex items-center justify-center text-xs text-white"
                >
                  ✕
                </button>
              </div>
            </div>

            {/* Story Content Image */}
            <div className="my-auto max-h-[75%] rounded-2xl overflow-hidden shadow-2xl flex items-center justify-center">
              <img
                src={resolveMediaUrl(activeStoryModal.image || activeStoryModal.avatar) || activeStoryModal.avatar}
                alt="Story"
                className="w-full h-auto max-h-full object-contain rounded-2xl"
              />
            </div>

            {/* Reply pill */}
            <div className="w-full py-2.5 px-4 rounded-full bg-white/10 border border-white/20 text-xs text-white/60 text-center">
              Kirim pesan ke {activeStoryModal.name}...
            </div>
          </div>
        )}

        {/* Photo Lightbox Preview */}
        {selectedPhotoPreview && (
          <div
            onClick={() => setSelectedPhotoPreview(null)}
            className="absolute inset-0 z-50 bg-black/95 flex flex-col items-center justify-center p-4 animate-fade-in cursor-pointer select-none"
          >
            <button
              type="button"
              onClick={() => setSelectedPhotoPreview(null)}
              className="absolute top-4 right-4 w-8 h-8 rounded-full bg-white/10 flex items-center justify-center text-sm text-white"
            >
              ✕
            </button>
            <img
              src={selectedPhotoPreview}
              alt="Photo preview"
              className="w-full max-h-[80%] object-contain rounded-2xl shadow-2xl"
            />
          </div>
        )}

        {/* Atmosphere Transition Note Overlay */}
        {atmosphereActive && (
          <div
            onClick={() => setAtmosphereActive(null)}
            className="absolute inset-0 z-40 bg-black/95 flex flex-col items-center justify-center p-8 text-center animate-fade-in cursor-pointer"
          >
            <div className="w-12 h-1 rounded-full bg-white/30 mb-8" />
            <p className="font-display text-lg sm:text-xl font-medium tracking-wide text-zinc-100 italic leading-relaxed max-w-xs">
              &ldquo;{atmosphereActive.transitionText}&rdquo;
            </p>
            <div className="mt-8 text-[11px] text-zinc-500 uppercase tracking-widest font-semibold flex items-center gap-2">
              <span>Ketuk untuk melanjutkan</span>
            </div>
          </div>
        )}

        {/* Reader Name Persona Modal */}
        {showReaderNameModal && (
          <div className="absolute inset-0 z-50 bg-black/80 backdrop-blur-md flex items-center justify-center p-6">
            <div className="w-full max-w-[300px] rounded-3xl bg-zinc-900 border border-white/15 p-5 text-center space-y-4 shadow-2xl">
              <div className="w-11 h-11 rounded-full bg-sky-500/20 text-sky-400 mx-auto flex items-center justify-center">
                <User className="w-5 h-5" />
              </div>
              <div className="space-y-1">
                <div className="text-sm font-extrabold text-white">
                  Nama Persona Pembaca
                </div>
                <p className="text-xs text-zinc-400 leading-relaxed">
                  Karakter dalam AU ini akan memanggilmu dengan nama ini:
                </p>
              </div>
              <input
                type="text"
                value={readerName}
                onChange={(e) => setReaderName(e.target.value)}
                placeholder="Ketik namamu..."
                className="w-full px-3 py-2.5 rounded-xl bg-zinc-800 border border-zinc-700 text-xs text-white text-center font-bold focus:outline-none focus:border-sky-500"
              />
              <div className="grid grid-cols-2 gap-2 pt-1">
                <button
                  type="button"
                  onClick={() => setShowReaderNameModal(false)}
                  className="py-2.5 rounded-xl bg-zinc-800 hover:bg-zinc-700 text-xs font-bold text-zinc-300 cursor-pointer"
                >
                  Batal
                </button>
                <button
                  type="button"
                  onClick={() => {
                    if (typeof window !== "undefined") {
                      localStorage.setItem("altverse_reader_name", readerName);
                    }
                    setShowReaderNameModal(false);
                    toast.success(`Halo, ${readerName}!`);
                  }}
                  className="py-2.5 rounded-xl bg-sky-600 hover:bg-sky-500 text-xs font-extrabold text-white cursor-pointer shadow"
                >
                  Gunakan
                </button>
              </div>
            </div>
          </div>
        )}

        {/* Restart Confirmation Modal Overlay */}
        {showRestartConfirm && (
          <div className="absolute inset-0 z-50 bg-black/75 backdrop-blur-md flex items-center justify-center p-6">
            <div className="w-full max-w-[300px] rounded-3xl bg-zinc-900 border border-white/15 p-5 text-center space-y-4 shadow-2xl">
              <div className="w-11 h-11 rounded-full bg-rose-500/20 text-rose-400 mx-auto flex items-center justify-center">
                <RotateCcw className="w-5 h-5" />
              </div>
              <div className="space-y-1">
                <div className="text-sm font-extrabold text-white">
                  Ulangi dari Awal?
                </div>
                <p className="text-xs text-zinc-400 leading-relaxed">
                  Seluruh progres percakapan, catatan terbuka, dan PIN pada
                  simulasi HP ini akan diulang kembali dari awal.
                </p>
              </div>
              <div className="grid grid-cols-2 gap-2 pt-1">
                <button
                  type="button"
                  onClick={() => setShowRestartConfirm(false)}
                  className="py-2.5 rounded-xl bg-zinc-800 hover:bg-zinc-700 text-xs font-bold text-zinc-200 cursor-pointer"
                >
                  Batal
                </button>
                <button
                  type="button"
                  onClick={handleRestartFromBeginning}
                  className="py-2.5 rounded-xl bg-rose-600 hover:bg-rose-500 text-xs font-extrabold text-white cursor-pointer"
                >
                  Ulangi
                </button>
              </div>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
