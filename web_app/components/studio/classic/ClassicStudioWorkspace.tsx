"use client";

import React, { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useParams, useRouter, useSearchParams } from "next/navigation";
import {
  ArrowDown,
  ArrowLeft,
  ArrowUp,
  CheckCircle2,
  Copy,
  Download,
  FileText,
  ImagePlus,
  Moon,
  Pencil,
  Plus,
  Redo2,
  Save,
  Scissors,
  Send,
  Sparkles,
  Sun,
  Trash2,
  Undo2,
  UserPlus,
  Wand2,
  Eye,
  ChevronLeft,
  ChevronRight,
  X,
  BookmarkPlus,
  Package,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { useAuthStore } from "@/lib/auth-store";
import {
  apiGet,
  apiPost,
  apiUploadMedia,
  parseJsonSafe,
  resolveMediaUrl,
} from "@/lib/api-client";
import {
  CLASSIC_ASPECT_RATIOS,
  CLASSIC_DEFAULT_WATERMARK,
  captureClassicSlideNode,
  clampWatermarkText,
  type ClassicAspectRatio,
} from "@/lib/classic-render-engine";
import {
  buildSettingsClonePatch,
  createClassicUndoHistory,
  duplicateClassicPanel,
  findDirtyPanels,
  fromServerClassicCharacter,
  fromServerClassicPanel,
  makeClassicUid,
  parseOutlineDialogueLines,
  REACTION_CHOICES,
  resolvePanelParticipant,
  splitMessagesToNewSlide,
  STATUS_BAR_PRESETS,
  type ClassicCastMember,
  type ClassicChatBubbleKind,
  type ClassicChatMessage,
  type ClassicPanelRecord,
} from "@/lib/classic-studio-logic";
import {
  clearLocalClassicDraft,
  loadLocalClassicDraft,
  saveLocalClassicDraft,
} from "@/lib/classic-local-draft";
import {
  deleteClassicCastCharacter,
  deleteClassicPanelOnServer,
  fetchClassicStudioSession,
  getClassicEpisodeZipUrl,
  reorderClassicPanelsOnServer,
  saveClassicEpisodeSettings,
  saveClassicPanelToServer,
  updateClassicCastCharacter,
  uploadRenderedPanelSlide,
  upsertClassicCastCharacter,
} from "@/lib/classic-studio-api";
import {
  CLASSIC_POST_SKINS,
  createStarterPostPanel,
  switchPanelModeOrSkin,
} from "@/lib/classic-post-logic";
import {
  CLASSIC_CALL_SKINS,
  CLASSIC_NARRATION_SKINS,
  createStarterCallPanel,
  createStarterLockscreenPanel,
  createStarterNarrationPanel,
} from "@/lib/classic-fase3-logic";
import {
  CLASSIC_IMAGE_SKINS,
  createStarterCoverPanel,
  createStarterImagePanel,
} from "@/lib/classic-fase4-logic";
import { ClassicFase3Inspector } from "./ClassicFase3Inspector";
import { ClassicFase4Inspector } from "./ClassicFase4Inspector";
import { ClassicFase6Inspector } from "./ClassicFase6Inspector";
import { ClassicPostInspector } from "./ClassicPostInspector";
import { ClassicSlideCanvas } from "./ClassicSlideCanvas";
import {
  CLASSIC_FASE6_MODE_META,
  CLASSIC_FASE6_SKINS,
  buildPromoCaption,
  buildPromoPackZip,
  convertLegacyAuScriptToClassicPanels,
  createStarterFase6Panel,
  defaultModeForFase6Skin,
  deleteSeriesTemplateFromSettings,
  extractSeriesTemplatesFromSettings,
  instantiatePanelFromTemplate,
  savePanelAsSeriesTemplate,
  type ClassicFase6Mode,
  type ClassicSeriesPanelTemplate,
} from "@/lib/classic-fase6-logic";

const FASE1_SKINS = [
  { id: "imessage_glass", label: "iMessage Glass" },
  { id: "imessage", label: "iMessage Classic" },
  { id: "whatsapp", label: "WhatsApp iOS" },
  { id: "ig_dm", label: "Instagram DM" },
  { id: "line", label: "LINE" },
  { id: "telegram", label: "Telegram" },
  { id: "messenger", label: "Messenger" },
  { id: "tiktok_dm", label: "TikTok DM" },
  { id: "discord", label: "Discord" },
  { id: "kakao", label: "KakaoTalk" },
] as const;

function makeStarterPanel(
  cast: ClassicCastMember[],
  ratio: ClassicAspectRatio,
  watermarkText: string,
  withSampleMessages = false
): ClassicPanelRecord {
  const first = cast[0] || {
    char_key: "c_lead",
    display_name: "Tokoh A",
  };
  return {
    client_uid: makeClassicUid("slide"),
    sort_order: 1,
    mode: "chat",
    skin: "imessage_glass",
    theme: "light",
    aspect_ratio: ratio,
    needs_rerender: true,
    doc_json: {
      contactId: first.char_key,
      statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
      watermarkText: clampWatermarkText(watermarkText),
      messages: withSampleMessages
        ? [
            {
              id: makeClassicUid("m"),
              kind: "text",
              senderId: first.char_key,
              sender: first.display_name,
              text: "Halo, kamu masih di kampus?",
              time: "21:14",
              isMe: false,
            },
            {
              id: makeClassicUid("m"),
              kind: "text",
              senderId: "me",
              sender: "Kamu",
              text: "Masih, sebentar lagi selesai kok.",
              time: "21:15",
              isMe: true,
              status: "read",
            },
          ]
        : [],
    },
  };
}

export function ClassicStudioWorkspace() {
  const params = useParams();
  const searchParams = useSearchParams();
  const router = useRouter();
  const { user, isInitialized } = useAuthStore();
  const episodeId = Number(params?.id);
  const seriesIdParam = Number(searchParams.get("seriesId") || 0);

  const [seriesId, setSeriesId] = useState<number>(seriesIdParam);
  const [episodeTitle, setEpisodeTitle] = useState("AU Classic Studio");
  const [aspectRatio, setAspectRatio] = useState<ClassicAspectRatio>("4:5");
  const [watermarkText, setWatermarkText] = useState(CLASSIC_DEFAULT_WATERMARK);
  const [characters, setCharacters] = useState<ClassicCastMember[]>([]);

  const [history, setHistory] = useState(() =>
    createClassicUndoHistory<ClassicPanelRecord[]>([], 25)
  );
  const panels = history.present;
  const [selectedIdx, setSelectedIdx] = useState(0);
  const [showQcCarousel, setShowQcCarousel] = useState(false);
  const [qcIdx, setQcIdx] = useState(0);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [renderingProgress, setRenderingProgress] = useState<string | null>(null);
  const [lastSavedAt, setLastSavedAt] = useState<string | null>(null);
  const [panelErrors, setPanelErrors] = useState<Record<string, string>>({});
  const [classicSettings, setClassicSettings] = useState<Record<string, any>>({});
  const [panelTemplates, setPanelTemplates] = useState<ClassicSeriesPanelTemplate[]>([]);
  const [templateNameInput, setTemplateNameInput] = useState("");
  const [legacyScriptRaw, setLegacyScriptRaw] = useState<unknown>(null);
  const [seriesTitle, setSeriesTitle] = useState("AU Classic");

  // Speaker & Quick Bubble Composer
  const [activeSpeakerKey, setActiveSpeakerKey] = useState<string>("me");
  const [msgText, setMsgText] = useState("");
  const [msgKind, setMsgKind] = useState<ClassicChatBubbleKind>("text");
  const [msgTime, setMsgTime] = useState("21:15");
  const [msgBubbleColor, setMsgBubbleColor] = useState<"auto" | "blue" | "green" | "gray">("auto");
  const [voiceDur, setVoiceDur] = useState("0:14");
  const [replyTargetIdx, setReplyTargetIdx] = useState<number | null>(null);
  const [editingMsgIdx, setEditingMsgIdx] = useState<number | null>(null);
  const [msgPhotos, setMsgPhotos] = useState<string[]>([]);
  const [isUploadingPhoto, setIsUploadingPhoto] = useState(false);

  // Modals / Drawers
  const [showCastModal, setShowCastModal] = useState(false);
  const [castFormKey, setCastFormKey] = useState<string | null>(null);
  const [castName, setCastName] = useState("");
  const [castHandle, setCastHandle] = useState("");
  const [castColor, setCastColor] = useState("#6366F1");
  const [castAvatarUrl, setCastAvatarUrl] = useState("");
  const [castVerified, setCastVerified] = useState<"none" | "blue" | "gold" | "grey">("blue");
  const [isUploadingCastAvatar, setIsUploadingCastAvatar] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState<{
    kind: "slide" | "message";
    index: number;
    label: string;
  } | null>(null);

  const [showOutlineDrawer, setShowOutlineDrawer] = useState(false);
  const [outlineDraft, setOutlineDraft] = useState("");
  const [outlineChunkSize, setOutlineChunkSize] = useState(6);
  const [carrySplitContext, setCarrySplitContext] = useState(false);

  const [nicknameInput, setNicknameInput] = useState("");

  // Hidden 1:1 capture target used during render-upload batch
  const [captureTarget, setCaptureTarget] = useState<ClassicPanelRecord | null>(null);
  const captureNodeRef = useRef<HTMLDivElement | null>(null);
  const knownServerUidsRef = useRef<Set<string>>(new Set());

  const selectedPanel = panels[selectedIdx] ?? panels[0] ?? null;

  const commitPanels = useCallback((next: ClassicPanelRecord[]) => {
    const normalized = next.map((p, idx) => ({
      ...p,
      sort_order: idx + 1,
      position: idx + 1,
    }));
    setHistory((prev) => prev.push(normalized));
  }, []);

  // Require authenticated author session before initializing Classic Studio
  useEffect(() => {
    if (isInitialized && !user) {
      const nextUrl = `/author/episodes/${episodeId}/classic-studio${
        seriesIdParam ? `?seriesId=${seriesIdParam}` : ""
      }`;
      router.replace(`/login?next=${encodeURIComponent(nextUrl)}`);
    }
  }, [isInitialized, user, episodeId, seriesIdParam, router]);

  // Load studio session from Go backend
  useEffect(() => {
    if (!episodeId || !isInitialized || !user) return;
    let cancelled = false;
    (async () => {
      setLoading(true);
      const session = await fetchClassicStudioSession(episodeId);
      const epRes = await apiGet<any>(`author/episodes/${episodeId}`);
      if (cancelled) return;

      const ep = epRes.data?.episode ?? epRes.data;
      if (ep?.title) setEpisodeTitle(String(ep.title));
      if (ep?.series_title || ep?.series?.title) {
        setSeriesTitle(String(ep.series_title || ep.series.title));
      }
      if (ep?.au_script) {
        setLegacyScriptRaw(ep.au_script);
      }

      if (session) {
        if (session.seriesId) setSeriesId(session.seriesId);
        setAspectRatio(session.aspectRatio);
        setWatermarkText(session.watermarkText);
        if (session.classicSettings) {
          setClassicSettings(session.classicSettings);
          setPanelTemplates(extractSeriesTemplatesFromSettings(session.classicSettings));
        }
        if (session.characters.length > 0) {
          setCharacters(session.characters);
          setActiveSpeakerKey(session.characters[0].char_key);
        }
        if (session.panels.length > 0) {
          knownServerUidsRef.current = new Set(
            session.panels.map((p) => p.panel_uid).filter((u): u is string => Boolean(u))
          );
          setHistory(createClassicUndoHistory(session.panels, 25));
          const allRendered = session.panels.every(
            (p) => findDirtyPanels([p]).length === 0
          );
          setLastSavedAt(allRendered ? "Tersimpan & sinkron" : null);
          setLoading(false);
          return;
        }
      }

      // Legacy fallback: migrate old au_script blocks cleanly into editable chat slides
      const sId = Number(ep?.series_id || seriesIdParam || 0);
      let loadedCast: ClassicCastMember[] = session?.characters || [];
      if (loadedCast.length === 0 && sId) {
        setSeriesId(sId);
        const sRes = await apiGet<any>(`author/series/${sId}`);
        const rawChars = parseJsonSafe<any[]>(
          sRes.data?.series?.characters ?? sRes.data?.characters,
          []
        );
        if (Array.isArray(rawChars) && rawChars.length > 0) {
          loadedCast = rawChars.map(fromServerClassicCharacter);
          setCharacters(loadedCast);
          setActiveSpeakerKey(loadedCast[0].char_key);
        }
      }

      const legacyConverted = ep?.au_script
        ? convertLegacyAuScriptToClassicPanels(ep.au_script, loadedCast, {
            watermarkText: session?.watermarkText || CLASSIC_DEFAULT_WATERMARK,
          })
        : [];

      if (legacyConverted.length > 0) {
        setHistory(createClassicUndoHistory(legacyConverted, 25));
      } else {
        const draftStorage =
          typeof window !== "undefined"
            ? {
                getItem: (k: string) =>
                  window.localStorage.getItem(`${k}_ep_${episodeId}`),
                setItem: (k: string, v: string) =>
                  window.localStorage.setItem(`${k}_ep_${episodeId}`, v),
                removeItem: (k: string) =>
                  window.localStorage.removeItem(`${k}_ep_${episodeId}`),
              }
            : undefined;
        const localSaved = loadLocalClassicDraft(draftStorage);
        if (localSaved && localSaved.panels.length > 0) {
          setHistory(
            createClassicUndoHistory(
              localSaved.panels as unknown as ClassicPanelRecord[],
              25
            )
          );
          toast.info("Draf lokal studio sebelumnya dipulihkan.");
        } else {
          const starter = makeStarterPanel(
            loadedCast,
            session?.aspectRatio || "4:5",
            session?.watermarkText || CLASSIC_DEFAULT_WATERMARK,
            false
          );
          setHistory(createClassicUndoHistory([starter], 25));
        }
      }
      setLoading(false);
    })();
    return () => {
      cancelled = true;
    };
  }, [episodeId, seriesIdParam, isInitialized, user]);

  // Auto-save local draft per episode so reload never loses edits
  useEffect(() => {
    if (loading || !episodeId || panels.length === 0 || typeof window === "undefined") {
      return;
    }
    const timer = window.setTimeout(() => {
      saveLocalClassicDraft(
        {
          version: 2,
          title: episodeTitle,
          aspectRatio,
          watermarkText,
          characters: characters as any[],
          panels: panels as any[],
          updatedAt: new Date().toISOString(),
        },
        {
          getItem: (k: string) => window.localStorage.getItem(`${k}_ep_${episodeId}`),
          setItem: (k: string, v: string) =>
            window.localStorage.setItem(`${k}_ep_${episodeId}`, v),
          removeItem: (k: string) =>
            window.localStorage.removeItem(`${k}_ep_${episodeId}`),
        }
      );
    }, 600);
    return () => window.clearTimeout(timer);
  }, [loading, episodeId, episodeTitle, aspectRatio, watermarkText, characters, panels]);

  // Keyboard shortcuts Undo/Redo
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      const mod = e.metaKey || e.ctrlKey;
      if (!mod) return;
      if (e.key.toLowerCase() === "z" && !e.shiftKey) {
        e.preventDefault();
        setHistory((h) => h.undo());
      } else if (
        (e.key.toLowerCase() === "z" && e.shiftKey) ||
        e.key.toLowerCase() === "y"
      ) {
        e.preventDefault();
        setHistory((h) => h.redo());
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const dirtyCount = useMemo(() => findDirtyPanels(panels).length, [panels]);

  const patchSelectedPanel = (patch: Partial<ClassicPanelRecord>) => {
    if (!selectedPanel) return;
    const next = panels.map((p, i) =>
      i === selectedIdx
        ? {
            ...p,
            ...patch,
            needs_rerender: true,
          }
        : p
    );
    commitPanels(next);
  };

  const patchSelectedDoc = (docPatch: Record<string, unknown>) => {
    if (!selectedPanel) return;
    patchSelectedPanel({
      doc_json: {
        ...selectedPanel.doc_json,
        ...docPatch,
      },
    });
  };

  const handleAddMessage = (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedPanel) return;
    const clean = msgText.trim();
    if (
      !clean &&
      msgKind === "text" &&
      msgPhotos.length === 0
    ) {
      toast.error("Tulis dialog atau lampirkan foto.");
      return;
    }

    const existingMsgs = Array.isArray(selectedPanel.doc_json.messages)
      ? selectedPanel.doc_json.messages
      : [];
    if (editingMsgIdx === null && existingMsgs.length >= 40) {
      toast.error("Maksimal 40 bubble per slide. Gunakan 'Pindah ke Slide Baru'.");
      return;
    }

    const isMe = activeSpeakerKey === "me";
    const speakerChar = characters.find((c) => c.char_key === activeSpeakerKey);
    const replySrc =
      replyTargetIdx !== null ? existingMsgs[replyTargetIdx] : undefined;

    const existingTarget = editingMsgIdx !== null ? existingMsgs[editingMsgIdx] : undefined;

    const newMsg: ClassicChatMessage = {
      id: existingTarget?.id || makeClassicUid("msg"),
      kind: msgKind,
      senderId: isMe ? "me" : speakerChar?.char_key || activeSpeakerKey,
      sender: isMe ? "Kamu" : speakerChar?.display_name || "Karakter",
      text:
        msgKind === "unsent" && !clean
          ? "Pesan telah ditarik"
          : msgKind === "typing"
            ? "..."
            : clean,
      time: msgTime,
      isMe,
      bubbleColor: msgBubbleColor,
      edited: existingTarget ? true : undefined,
      status: existingTarget?.status || "read",
      reaction: existingTarget?.reaction,
      photos: msgPhotos.length > 0 ? msgPhotos : undefined,
      voiceDuration: msgKind === "voice" ? voiceDur : undefined,
      replyToSender: replySrc
        ? replySrc.isMe
          ? "Kamu"
          : replySrc.sender
        : existingTarget?.replyToSender,
      replyToText: replySrc ? replySrc.text : existingTarget?.replyToText,
    };

    const nextMessages =
      editingMsgIdx !== null
        ? existingMsgs.map((item, i) => (i === editingMsgIdx ? newMsg : item))
        : [...existingMsgs, newMsg];

    patchSelectedDoc({
      contactId: !isMe && speakerChar ? speakerChar.char_key : selectedPanel.doc_json.contactId,
      messages: nextMessages,
    });

    setMsgText("");
    setMsgPhotos([]);
    setReplyTargetIdx(null);
    setEditingMsgIdx(null);
    setMsgBubbleColor("auto");
    if (msgKind !== "text") setMsgKind("text");
  };

  const handleStartEditMessage = (mIdx: number) => {
    if (!selectedPanel) return;
    const msg = (selectedPanel.doc_json.messages || [])[mIdx];
    if (!msg) return;
    setEditingMsgIdx(mIdx);
    setActiveSpeakerKey(msg.isMe ? "me" : msg.senderId || characters[0]?.char_key || "me");
    setMsgKind(msg.kind || "text");
    setMsgText(msg.text || "");
    setMsgTime(msg.time || "21:15");
    setMsgBubbleColor(msg.bubbleColor || "auto");
    setVoiceDur(msg.voiceDuration || "0:14");
    setMsgPhotos(Array.isArray(msg.photos) ? msg.photos : []);
    setReplyTargetIdx(null);
  };

  const handleMoveMessage = (mIdx: number, delta: -1 | 1) => {
    if (!selectedPanel) return;
    const msgs = [...(selectedPanel.doc_json.messages || [])];
    const target = mIdx + delta;
    if (target < 0 || target >= msgs.length) return;
    const [moved] = msgs.splice(mIdx, 1);
    msgs.splice(target, 0, moved);
    patchSelectedDoc({ messages: msgs });
    if (editingMsgIdx === mIdx) {
      setEditingMsgIdx(target);
    }
  };

  const handleCancelEditMessage = () => {
    setEditingMsgIdx(null);
    setMsgText("");
    setMsgPhotos([]);
    setMsgBubbleColor("auto");
    setMsgKind("text");
  };

  const handleSplitSlideAt = (splitIndex: number) => {
    if (!selectedPanel) return;
    const { currentUpdated, nextSlide } = splitMessagesToNewSlide(
      selectedPanel,
      splitIndex,
      { carryLastContext: carrySplitContext }
    );
    const next = [...panels];
    next[selectedIdx] = currentUpdated;
    next.splice(selectedIdx + 1, 0, nextSlide);
    commitPanels(next);
    setSelectedIdx(selectedIdx + 1);
    toast.success("Slide dipotong ke part berikutnya (gaya & karakter terbawa).");
  };

  const handleDuplicateSlide = (idx: number) => {
    const src = panels[idx];
    if (!src) return;
    const copy = duplicateClassicPanel(src);
    const next = [...panels];
    next.splice(idx + 1, 0, copy);
    commitPanels(next);
    setSelectedIdx(idx + 1);
    toast.success(`Slide #${idx + 1} diduplikasi.`);
  };

  const handleInsertEmptyAfter = (
    idx: number,
    mode:
      | "chat"
      | "post"
      | "narration"
      | "lockscreen"
      | "call"
      | "image"
      | "cover"
      | ClassicFase6Mode = "chat"
  ) => {
    const base = panels[idx];
    const isFase6Mode =
      mode === "profile" ||
      mode === "story" ||
      mode === "story_notes" ||
      mode === "live" ||
      mode === "inbox" ||
      mode === "corpo";
    const nextSlide = isFase6Mode
      ? createStarterFase6Panel(
          mode,
          undefined,
          characters,
          base?.theme || "light",
          watermarkText,
          panels.length + 1
        )
      : mode === "post"
        ? createStarterPostPanel(characters, "twitter", aspectRatio, watermarkText)
        : mode === "narration"
        ? createStarterNarrationPanel("paper", aspectRatio, watermarkText)
        : mode === "lockscreen"
        ? createStarterLockscreenPanel(characters, aspectRatio, watermarkText)
        : mode === "call"
        ? createStarterCallPanel(characters, "ios_audio", aspectRatio, watermarkText)
        : mode === "cover"
        ? createStarterCoverPanel("PART 01", episodeTitle, aspectRatio, watermarkText)
        : mode === "image"
        ? createStarterImagePanel("", aspectRatio, watermarkText)
        : makeStarterPanel(characters, aspectRatio, watermarkText);
    if (base) {
      const cloned = buildSettingsClonePatch(base);
      nextSlide.theme = cloned.theme;
      if (mode !== "story" && mode !== "live") {
        nextSlide.aspect_ratio = cloned.aspect_ratio;
      }
      nextSlide.doc_json = {
        ...nextSlide.doc_json,
        contactId: base.doc_json.contactId || nextSlide.doc_json.contactId,
        statusBar: cloned.statusBar,
        watermarkText: cloned.watermarkText,
        ...(mode === "chat"
          ? {
              isGroup: base.doc_json.isGroup,
              groupName: base.doc_json.groupName,
              messages: [],
            }
          : {}),
      };
      if (mode === "chat" && base.mode === "chat") {
        nextSlide.skin = cloned.skin;
      } else if (mode === "post" && base.mode === "post") {
        nextSlide.skin = base.skin;
      }
    }
    const next = [...panels];
    next.splice(idx + 1, 0, nextSlide);
    commitPanels(next);
    setSelectedIdx(idx + 1);
  };

  const handleDeleteSlide = (idx: number) => {
    if (panels.length <= 1) {
      toast.error("Minimal harus ada 1 slide pada episode.");
      return;
    }
    const next = panels.filter((_, i) => i !== idx);
    commitPanels(next);
    setSelectedIdx(Math.max(0, Math.min(idx, next.length - 1)));
  };

  const handleMoveSlide = (idx: number, delta: -1 | 1) => {
    const target = idx + delta;
    if (target < 0 || target >= panels.length) return;
    const next = [...panels];
    const [moved] = next.splice(idx, 1);
    next.splice(target, 0, moved);
    commitPanels(next);
    setSelectedIdx(target);
  };

  const handleApplyCloneFromPrevSlide = () => {
    if (!selectedPanel || selectedIdx === 0) {
      toast.info("Pilih slide ke-2 atau seterusnya untuk menyalin setting dari slide sebelumnya.");
      return;
    }
    const prev = panels[selectedIdx - 1];
    const patch = buildSettingsClonePatch(prev);
    patchSelectedPanel({
      skin: patch.skin,
      theme: patch.theme,
      aspect_ratio: patch.aspect_ratio,
      doc_json: {
        ...selectedPanel.doc_json,
        statusBar: patch.statusBar,
        watermarkText: patch.watermarkText,
      },
    });
    toast.success("Setting skin, rasio & status bar disalin dari slide sebelumnya.");
  };

  const handleSaveCharacterModal = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!castName.trim()) {
      toast.error("Nama tokoh wajib diisi.");
      return;
    }
    const key = castFormKey || makeClassicUid("c");
    const entry: ClassicCastMember = {
      char_key: key,
      display_name: castName.trim(),
      handle: (castHandle.trim() || castName.trim().toLowerCase().replace(/\s+/g, "_")).replace(/^@/, ""),
      avatar_color: castColor,
      avatar_url: castAvatarUrl,
      verified_tier: castVerified,
      role_color: castColor,
    };

    if (seriesId) {
      if (castFormKey) {
        const res = await updateClassicCastCharacter(seriesId, key, entry, characters.length);
        if (!res.success) {
          toast.error(res.message || "Gagal memperbarui karakter.");
          return;
        }
      } else {
        const res = await upsertClassicCastCharacter(seriesId, entry, characters.length);
        if (!res.success) {
          toast.error(res.message || "Gagal menambah karakter.");
          return;
        }
      }
    }

    setCharacters((prev) =>
      castFormKey ? prev.map((c) => (c.char_key === key ? entry : c)) : [...prev, entry]
    );
    setActiveSpeakerKey(key);
    setShowCastModal(false);
    setCastFormKey(null);
    setCastName("");
    setCastHandle("");
    setCastAvatarUrl("");
    toast.success("Cast tersinkron live ke seluruh slide!");
  };

  const handleDeleteCast = async (charKey: string) => {
    if (seriesId) {
      await deleteClassicCastCharacter(seriesId, charKey);
    }
    setCharacters((prev) => prev.filter((c) => c.char_key !== charKey));
    if (activeSpeakerKey === charKey) setActiveSpeakerKey("me");
  };

  const handleImportOutline = () => {
    const generated = parseOutlineDialogueLines(outlineDraft, characters, {
      messagesPerSlide: outlineChunkSize,
      defaultSkin: selectedPanel?.skin || "imessage_glass",
      theme: selectedPanel?.theme || "light",
      aspectRatio,
      watermarkText,
    });
    if (generated.length === 0) {
      toast.error("Isi naskah terlebih dahulu (contoh: Haechan: Halo)");
      return;
    }
    commitPanels([...panels, ...generated]);
    setOutlineDraft("");
    setShowOutlineDrawer(false);
    setSelectedIdx(panels.length);
    toast.success(`${generated.length} slide baru dibuat dari outline!`);
  };

  const handleUploadPhotoBubble = async (file: File | undefined) => {
    if (!file) return;
    setIsUploadingPhoto(true);
    try {
      const res = await apiUploadMedia(file, "page");
      const uploaded = res.data?.path || res.data?.public_url || res.data?.url || "";
      if (res.success && uploaded) {
        setMsgPhotos((prev) => [...prev.slice(0, 5), uploaded]);
        toast.success("Foto dilampirkan ke pesan.");
      } else {
        toast.error(res.message || "Gagal mengunggah foto.");
      }
    } finally {
      setIsUploadingPhoto(false);
    }
  };

  const handleUploadCastAvatar = async (file: File | undefined) => {
    if (!file) return;
    setIsUploadingCastAvatar(true);
    try {
      const res = await apiUploadMedia(file, "avatar");
      const uploaded = res.data?.path || res.data?.public_url || res.data?.url || "";
      if (res.success && uploaded) {
        setCastAvatarUrl(uploaded);
        toast.success("Foto profil tokoh terunggah.");
      } else {
        toast.error(res.message || "Gagal mengunggah avatar.");
      }
    } finally {
      setIsUploadingCastAvatar(false);
    }
  };

  const handleDownloadSinglePng = async () => {
    if (!selectedPanel || saving) return;
    setSaving(true);
    setRenderingProgress(`Menyiapkan PNG Slide #${selectedIdx + 1}...`);
    try {
      setCaptureTarget(selectedPanel);
      await new Promise<void>((resolve) =>
        requestAnimationFrame(() => requestAnimationFrame(() => resolve()))
      );
      if (!captureNodeRef.current) {
        toast.error("Canvas pratinjau belum siap.");
        return;
      }
      const shot = await captureClassicSlideNode(
        captureNodeRef.current,
        ((selectedPanel as any).aspect_ratio || aspectRatio || "4:5") as ClassicAspectRatio
      );
      const url = URL.createObjectURL(shot.blob);
      const a = document.createElement("a");
      const ext =
        shot.mimeType === "image/png"
          ? "png"
          : shot.mimeType === "image/webp"
          ? "webp"
          : "jpg";
      a.href = url;
      a.download = `altverse-slide-${selectedIdx + 1}.${ext}`;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      URL.revokeObjectURL(url);
      toast.success(`Slide #${selectedIdx + 1} berhasil diunduh!`);
    } catch (err: any) {
      toast.error(err?.message || "Gagal mengunduh gambar slide.");
    } finally {
      setCaptureTarget(null);
      setRenderingProgress(null);
      setSaving(false);
    }
  };

  /**
   * 1) Saves episode settings & all panels metadata to Postgres (`classic_panels`)
   * 2) Reorders `panel_uids` 1:1
   * 3) Renders ONLY dirty slides at exact 540xH * 2x (1080px) -> `/render-upload` (writes `cnt_pages`)
   */
  const handleSaveAsTemplate = async () => {
    if (!selectedPanel) return;
    const label = templateNameInput.trim() || `${selectedPanel.skin} #${selectedIdx + 1}`;
    const updatedSettings = savePanelAsSeriesTemplate(
      { ...classicSettings, watermark_text: watermarkText },
      label,
      selectedPanel
    );
    const nextTemplates = extractSeriesTemplatesFromSettings(updatedSettings);
    setClassicSettings(updatedSettings);
    setPanelTemplates(nextTemplates);
    setTemplateNameInput("");
    if (episodeId) {
      await saveClassicEpisodeSettings(episodeId, aspectRatio, {
        ...updatedSettings,
        watermark_text: watermarkText,
        default_status_bar: selectedPanel?.doc_json?.statusBar,
        default_skin: selectedPanel?.skin,
        theme: selectedPanel?.theme,
        panel_templates: nextTemplates,
      });
    }
    toast.success(`Template "${label}" disimpan (maks 12 template).`);
  };

  const handleApplyTemplate = (tpl: ClassicSeriesPanelTemplate) => {
    const newPanel = instantiatePanelFromTemplate(tpl, selectedIdx + 2);
    const next = [...panels];
    next.splice(selectedIdx + 1, 0, newPanel);
    commitPanels(next);
    setSelectedIdx(selectedIdx + 1);
    toast.success(`Template "${tpl.name}" ditambahkan ke slide.`);
  };

  const handleDeleteTemplate = async (templateId: string) => {
    const updatedSettings = deleteSeriesTemplateFromSettings(classicSettings, templateId);
    const nextTemplates = extractSeriesTemplatesFromSettings(updatedSettings);
    setClassicSettings(updatedSettings);
    setPanelTemplates(nextTemplates);
    if (episodeId) {
      await saveClassicEpisodeSettings(episodeId, aspectRatio, {
        ...updatedSettings,
        watermark_text: watermarkText,
        panel_templates: nextTemplates,
      });
    }
  };

  const handleConvertLegacyScript = () => {
    if (!legacyScriptRaw) {
      toast.info("Episode ini tidak memiliki naskah au_script lama.");
      return;
    }
    const converted = convertLegacyAuScriptToClassicPanels(legacyScriptRaw, characters, {
      watermarkText,
    });
    if (converted.length === 0) {
      toast.error("Format naskah au_script lama kosong atau tidak dapat dikonversi.");
      return;
    }
    commitPanels(converted);
    setSelectedIdx(0);
    toast.success(`${converted.length} panel berhasil dikonversi dari naskah AU lama!`);
  };

  const handleExportPromoPack = async () => {
    if (panels.length === 0 || saving) return;
    setSaving(true);
    try {
      const capturedSlides: Array<{ index: number; mimeType: string; blob: Blob }> = [];
      for (let i = 0; i < panels.length; i++) {
        const panel = panels[i];
        setRenderingProgress(`Menyiapkan Promo ZIP (${i + 1}/${panels.length})...`);
        setCaptureTarget(panel);
        await new Promise<void>((resolve) =>
          requestAnimationFrame(() => requestAnimationFrame(() => resolve()))
        );
        if (!captureNodeRef.current) continue;
        const shot = await captureClassicSlideNode(
          captureNodeRef.current,
          ((panel as any).aspect_ratio || aspectRatio || "4:5") as any
        );
        capturedSlides.push({
          index: i + 1,
          mimeType: shot.mimeType,
          blob: shot.blob,
        });
      }

      if (capturedSlides.length === 0) {
        toast.error("Gagal merender slide untuk Promo ZIP.");
        return;
      }

      const zipBlob = await buildPromoPackZip({
        seriesTitle,
        episodeTitle,
        watermarkText,
        slides: capturedSlides,
      });

      const downloadUrl = URL.createObjectURL(zipBlob);
      const a = document.createElement("a");
      a.href = downloadUrl;
      a.download = `altverse-promo-ep${episodeId || "draft"}.zip`;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      URL.revokeObjectURL(downloadUrl);

      const caption = buildPromoCaption({
        seriesTitle,
        episodeTitle,
        panelCount: capturedSlides.length,
        watermarkText,
      });
      if (navigator?.clipboard?.writeText) {
        navigator.clipboard.writeText(caption).catch(() => {});
      }
      toast.success("Promo ZIP (lokal, 0 write ke R2) terunduh & caption disalin!");
    } catch (err: any) {
      toast.error(err?.message || "Gagal membuat Promo ZIP.");
    } finally {
      setCaptureTarget(null);
      setRenderingProgress(null);
      setSaving(false);
    }
  };

  const syncAndRenderDirtySlides = async (): Promise<boolean> => {
    if (!episodeId || saving) return false;
    setSaving(true);
    setPanelErrors({});
    try {
      await saveClassicEpisodeSettings(episodeId, aspectRatio, {
        ...classicSettings,
        watermark_text: watermarkText,
        default_status_bar: selectedPanel?.doc_json?.statusBar,
        default_skin: selectedPanel?.skin,
        theme: selectedPanel?.theme,
        panel_templates: panelTemplates,
      });

      const savedList: ClassicPanelRecord[] = [];
      for (let i = 0; i < panels.length; i++) {
        const panelInput =
          panels[i].panel_uid && !knownServerUidsRef.current.has(panels[i].panel_uid!)
            ? { ...panels[i], panel_uid: undefined }
            : panels[i];
        const saved = await saveClassicPanelToServer(episodeId, panelInput);
        if (!saved) {
          const errKey = panels[i].panel_uid || panels[i].client_uid || `idx_${i}`;
          setPanelErrors((prev) => ({
            ...prev,
            [errKey]: `Gagal menyimpan metadata slide #${i + 1}`,
          }));
          toast.error(`Gagal menyimpan metadata slide #${i + 1}`);
          return false;
        }
        savedList.push({
          ...panelInput,
          ...saved,
          doc_json: panelInput.doc_json,
          needs_rerender:
            panelInput.needs_rerender ||
            saved.render_status !== "rendered" ||
            saved.doc_hash !== saved.rendered_doc_hash,
        });
      }

      const aliveUids = new Set(
        savedList.map((p) => p.panel_uid).filter((u): u is string => Boolean(u))
      );
      for (const prevUid of knownServerUidsRef.current) {
        if (!aliveUids.has(prevUid)) {
          await deleteClassicPanelOnServer(prevUid);
        }
      }
      knownServerUidsRef.current = aliveUids;

      const uids = savedList.map((p) => p.panel_uid).filter((u): u is string => Boolean(u));
      if (uids.length === savedList.length && uids.length > 0) {
        await reorderClassicPanelsOnServer(episodeId, uids);
      }

      const dirty = findDirtyPanels(savedList);
      for (let i = 0; i < dirty.length; i++) {
        const panel = dirty[i];
        setRenderingProgress(`Merender slide 1080px (${i + 1}/${dirty.length})...`);
        setCaptureTarget(panel);
        await new Promise<void>((resolve) =>
          requestAnimationFrame(() => requestAnimationFrame(() => resolve()))
        );
        if (!captureNodeRef.current) continue;
        try {
          const uploaded = await uploadRenderedPanelSlide(panel, captureNodeRef.current);
          if (uploaded) {
            const targetIdx = savedList.findIndex(
              (s) => s.panel_uid && s.panel_uid === uploaded.panel_uid
            );
            if (targetIdx >= 0) {
              savedList[targetIdx] = {
                ...savedList[targetIdx],
                ...uploaded,
                needs_rerender: false,
              };
            }
          }
        } catch (renderErr: any) {
          const errKey = panel.panel_uid || panel.client_uid;
          setPanelErrors((prev) => ({
            ...prev,
            [errKey]: renderErr?.message || "Gagal merender slide ini",
          }));
          throw renderErr;
        }
      }

      setCaptureTarget(null);
      setRenderingProgress(null);
      commitPanels(savedList);
      setLastSavedAt(new Date().toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" }));
      if (typeof window !== "undefined") {
        clearLocalClassicDraft({
          getItem: (k: string) => window.localStorage.getItem(`${k}_ep_${episodeId}`),
          setItem: (k: string, v: string) =>
            window.localStorage.setItem(`${k}_ep_${episodeId}`, v),
          removeItem: (k: string) =>
            window.localStorage.removeItem(`${k}_ep_${episodeId}`),
        });
      }
      toast.success(
        dirty.length > 0
          ? `${dirty.length} slide dirender 1080px & disinkronkan ke halaman baca!`
          : "Semua slide sudah sinkron!"
      );
      return true;
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Gagal sinkronisasi slide.");
      return false;
    } finally {
      setCaptureTarget(null);
      setRenderingProgress(null);
      setSaving(false);
    }
  };

  const handlePublish = async () => {
    const ok = await syncAndRenderDirtySlides();
    if (!ok) return;
    const res = await apiPost<any>(`author/episodes/${episodeId}/publish`, {});
    if (res.success) {
      toast.success("Episode AU Classic dipublish sebagai carousel 1080px!");
      router.back();
    } else {
      toast.error(res.message || "Gagal menerbitkan episode.");
    }
  };

  const handleConfirmDelete = () => {
    if (!confirmDelete) return;
    if (confirmDelete.kind === "slide") {
      handleDeleteSlide(confirmDelete.index);
    } else if (selectedPanel) {
      const nextMsgs = (selectedPanel.doc_json.messages || []).filter(
        (_, i) => i !== confirmDelete.index
      );
      patchSelectedDoc({ messages: nextMsgs });
      if (editingMsgIdx === confirmDelete.index) {
        handleCancelEditMessage();
      }
    }
    setConfirmDelete(null);
  };

  if (!isInitialized || !user) {
    return (
      <AppShell>
        <div className="flex min-h-[70vh] items-center justify-center bg-[#0D0F14] text-sm text-slate-300">
          Memeriksa sesi Author... Mengalihkan ke halaman login.
        </div>
      </AppShell>
    );
  }

  const unsyncedCount = panels.filter(
    (p) =>
      !p.panel_uid ||
      !knownServerUidsRef.current.has(p.panel_uid) ||
      findDirtyPanels([p]).length > 0
  ).length;
  const hasPanelErrors = Object.keys(panelErrors).length > 0;

  return (
    <AppShell>
      <div className="min-h-screen bg-[#0D0F14] text-slate-100">
        {/* Top Studio Toolbar */}
        <header className="sticky top-0 z-30 border-b border-white/10 bg-[#12151E]/95 px-4 py-2.5 backdrop-blur">
          <div className="mx-auto flex max-w-[1440px] flex-wrap items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <button
                type="button"
                onClick={() => router.back()}
                className="inline-flex h-9 w-9 items-center justify-center rounded-xl border border-white/10 hover:bg-white/5"
                aria-label="Kembali"
              >
                <ArrowLeft className="h-4 w-4" />
              </button>
              <div>
                <h1 className="text-sm font-semibold text-white">{episodeTitle}</h1>
                <p className="text-[11px] text-slate-400">
                  Slide {Math.min(selectedIdx + 1, Math.max(1, panels.length))}/{panels.length} ·{" "}
                  {hasPanelErrors ? (
                    <span className="text-rose-400 font-semibold">Ada slide gagal disimpan/render</span>
                  ) : unsyncedCount > 0 ? (
                    <span className="text-amber-300">{unsyncedCount} slide menunggu simpan/render</span>
                  ) : lastSavedAt ? (
                    <span className="inline-flex items-center gap-1 text-emerald-400">
                      <CheckCircle2 className="h-3 w-3" /> Tersimpan & sinkron ({lastSavedAt})
                    </span>
                  ) : (
                    <span className="text-amber-300">Belum disimpan ke server</span>
                  )}
                </p>
              </div>
            </div>

            <div className="flex flex-wrap items-center gap-2">
              <button
                type="button"
                onClick={() => setHistory((h) => h.undo())}
                disabled={history.past.length === 0}
                className="rounded-xl border border-white/10 p-2 text-slate-300 hover:bg-white/5 disabled:opacity-40"
                title="Undo (Ctrl+Z)"
              >
                <Undo2 className="h-4 w-4" />
              </button>
              <button
                type="button"
                onClick={() => setHistory((h) => h.redo())}
                disabled={history.future.length === 0}
                className="rounded-xl border border-white/10 p-2 text-slate-300 hover:bg-white/5 disabled:opacity-40"
                title="Redo (Ctrl+Shift+Z)"
              >
                <Redo2 className="h-4 w-4" />
              </button>
              <button
                type="button"
                onClick={() => setShowOutlineDrawer((v) => !v)}
                className="inline-flex items-center gap-1.5 rounded-xl border border-white/10 px-3 py-2 text-xs font-medium hover:bg-white/5"
              >
                <FileText className="h-3.5 w-3.5 text-indigo-300" />
                Outline / Paste
              </button>
              <button
                type="button"
                onClick={() => {
                  setQcIdx(selectedIdx);
                  setShowQcCarousel(true);
                }}
                disabled={panels.length === 0}
                className="inline-flex items-center gap-1.5 rounded-xl border border-white/10 px-3 py-2 text-xs font-medium hover:bg-white/5 disabled:opacity-40"
              >
                <Eye className="h-3.5 w-3.5 text-emerald-300" />
                QC Carousel
              </button>
              <button
                type="button"
                onClick={handleDownloadSinglePng}
                disabled={saving || !selectedPanel}
                className="inline-flex items-center gap-1.5 rounded-xl border border-sky-400/35 bg-sky-500/15 px-3 py-2 text-xs font-semibold text-sky-200 hover:bg-sky-500/25 disabled:opacity-40"
                title="Unduh gambar 1080px slide ini dalam 1 ketukan"
              >
                <Download className="h-3.5 w-3.5" />
                Unduh PNG Slide
              </button>
              <a
                href={getClassicEpisodeZipUrl(episodeId)}
                className="inline-flex items-center gap-1.5 rounded-xl border border-white/10 px-3 py-2 text-xs font-medium hover:bg-white/5"
              >
                <Download className="h-3.5 w-3.5" />
                Export ZIP
              </a>
              <button
                type="button"
                onClick={handleExportPromoPack}
                disabled={saving || panels.length === 0}
                className="inline-flex items-center gap-1.5 rounded-xl border border-emerald-400/30 bg-emerald-500/10 px-3 py-2 text-xs font-semibold text-emerald-200 hover:bg-emerald-500/20 disabled:opacity-40"
                title="Unduh ZIP Lokal (0 R2 Write) + Salin Caption Promo"
              >
                <Package className="h-3.5 w-3.5" />
                Promo ZIP
              </button>
              {legacyScriptRaw ? (
                <button
                  type="button"
                  onClick={handleConvertLegacyScript}
                  className="inline-flex items-center gap-1.5 rounded-xl border border-amber-400/30 bg-amber-500/10 px-3 py-2 text-xs font-semibold text-amber-200 hover:bg-amber-500/20"
                  title="Konversi seluruh blok naskah au_script lama menjadi slide iFake editable"
                >
                  <Sparkles className="h-3.5 w-3.5" />
                  Konversi Naskah Lama
                </button>
              ) : null}
              <button
                type="button"
                onClick={syncAndRenderDirtySlides}
                disabled={saving}
                className="inline-flex items-center gap-1.5 rounded-xl bg-indigo-500/20 border border-indigo-400/40 px-3 py-2 text-xs font-semibold text-indigo-200 hover:bg-indigo-500/30 disabled:opacity-50"
              >
                <Save className="h-3.5 w-3.5" />
                {renderingProgress || (saving ? "Menyimpan..." : "Simpan & Render")}
              </button>
              <button
                type="button"
                onClick={handlePublish}
                disabled={saving}
                className="inline-flex items-center gap-1.5 rounded-xl bg-indigo-500 px-3.5 py-2 text-xs font-semibold text-white hover:bg-indigo-400 disabled:opacity-50"
              >
                <Send className="h-3.5 w-3.5" />
                Publish
              </button>
            </div>
          </div>
        </header>

        {loading ? (
          <div className="flex h-[70vh] items-center justify-center text-sm text-slate-400">
            Memuat Classic Studio iFake-Grade...
          </div>
        ) : (
          <div className="mx-auto grid max-w-[1440px] gap-4 p-4 lg:grid-cols-[240px_1fr_370px]">
            {/* Left Slide Strip Navigator */}
            <aside className="rounded-2xl border border-white/10 bg-white/[0.03] p-3">
              <div className="mb-3 flex flex-wrap items-center justify-between gap-1.5">
                <span className="text-xs font-semibold text-slate-300">
                  Slide ({panels.length})
                </span>
                <div className="flex flex-wrap items-center gap-1">
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "chat")}
                    className="inline-flex items-center gap-1 rounded-lg bg-indigo-500 px-2 py-1 text-[10.5px] font-semibold text-white"
                    title="Tambah Slide Chat"
                  >
                    <Plus className="h-3 w-3" /> Chat
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "post")}
                    className="inline-flex items-center gap-1 rounded-lg bg-sky-500 px-2 py-1 text-[10.5px] font-semibold text-white"
                    title="Tambah Slide Post Medsos"
                  >
                    <Plus className="h-3 w-3" /> Post
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "narration")}
                    className="inline-flex items-center gap-1 rounded-lg bg-amber-600 px-2 py-1 text-[10.5px] font-semibold text-white"
                    title="Tambah Slide Narasi / Notes / Kertas"
                  >
                    <Plus className="h-3 w-3" /> Narasi
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "lockscreen")}
                    className="inline-flex items-center gap-1 rounded-lg bg-violet-600 px-2 py-1 text-[10.5px] font-semibold text-white"
                    title="Tambah Slide Lockscreen & Notifikasi"
                  >
                    <Plus className="h-3 w-3" /> Lock
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "call")}
                    className="inline-flex items-center gap-1 rounded-lg bg-emerald-600 px-2 py-1 text-[10.5px] font-semibold text-white"
                    title="Tambah Slide Panggilan Audio / Video"
                  >
                    <Plus className="h-3 w-3" /> Call
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "cover")}
                    className="inline-flex items-center gap-1 rounded-lg bg-fuchsia-600 px-2 py-1 text-[10.5px] font-semibold text-white"
                    title="Tambah Kartu Judul / Cover Part"
                  >
                    <Plus className="h-3 w-3" /> Cover
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "image")}
                    className="inline-flex items-center gap-1 rounded-lg bg-cyan-600 px-2 py-1 text-[10.5px] font-semibold text-white"
                    title="Tambah Slide Foto / Kolase / Quick Upload"
                  >
                    <Plus className="h-3 w-3" /> Foto
                  </button>
                  {CLASSIC_FASE6_MODE_META.map((mMeta) => (
                    <button
                      key={mMeta.id}
                      type="button"
                      onClick={() => handleInsertEmptyAfter(selectedIdx, mMeta.id)}
                      className="inline-flex items-center gap-1 rounded-lg border border-white/15 bg-white/10 px-2 py-1 text-[10.5px] font-semibold text-slate-200 hover:bg-white/20"
                      title={`Tambah Slide ${mMeta.label}`}
                    >
                      <Plus className="h-3 w-3" /> {mMeta.shortLabel}
                    </button>
                  ))}
                </div>
              </div>
              <div className="max-h-[75vh] space-y-2 overflow-y-auto pr-1">
                {panels.map((p, idx) => {
                  const active = idx === selectedIdx;
                  const dirty = findDirtyPanels([p]).length > 0;
                  const count = p.doc_json?.messages?.length || 0;
                  const replyCount = Array.isArray(p.doc_json?.replies)
                    ? (p.doc_json.replies as unknown[]).length
                    : 0;
                  const subtitle =
                    p.mode === "post"
                      ? `${p.skin} · Post${replyCount > 0 ? ` (${replyCount} bls)` : ""}`
                      : p.mode === "narration"
                      ? `${p.skin} · Narasi`
                      : p.mode === "lockscreen"
                      ? `Lockscreen`
                      : p.mode === "call"
                      ? `${p.skin} · Call`
                      : p.mode === "image"
                      ? `${p.skin} · Visual`
                      : `${p.skin} · ${count} pesan`;
                  return (
                    <div
                      key={p.panel_uid || p.client_uid}
                      onClick={() => setSelectedIdx(idx)}
                      className={`cursor-pointer rounded-xl border p-2.5 transition ${
                        active
                          ? "border-indigo-400 bg-indigo-500/15"
                          : "border-white/10 bg-black/25 hover:border-white/25"
                      }`}
                    >
                      <div className="flex items-center justify-between text-xs">
                        <span className="font-semibold">
                          Slide {idx + 1}/{panels.length}
                        </span>
                        <span
                          className={`h-2 w-2 rounded-full ${
                            dirty ? "bg-amber-400" : "bg-emerald-400"
                          }`}
                          title={dirty ? "Perlu render ulang" : "Sudah render 1080px"}
                        />
                      </div>
                      <p className="mt-1 truncate text-[11px] text-slate-400">
                        {subtitle}
                      </p>
                      {panelErrors[p.panel_uid || p.client_uid] ? (
                        <div className="mt-1.5 rounded-lg border border-rose-500/40 bg-rose-500/10 p-1.5 text-[10px] text-rose-300 space-y-1">
                          <div className="line-clamp-2">{panelErrors[p.panel_uid || p.client_uid]}</div>
                          <button
                            type="button"
                            onClick={(e) => {
                              e.stopPropagation();
                              syncAndRenderDirtySlides();
                            }}
                            className="font-bold underline text-rose-200 hover:text-white"
                          >
                            Coba lagi
                          </button>
                        </div>
                      ) : null}
                      <div className="mt-2 flex items-center justify-end gap-1">
                        <button
                          type="button"
                          onClick={(e) => {
                            e.stopPropagation();
                            handleMoveSlide(idx, -1);
                          }}
                          className="rounded p-1 hover:bg-white/10"
                          title="Geser naik"
                        >
                          <ArrowUp className="h-3 w-3" />
                        </button>
                        <button
                          type="button"
                          onClick={(e) => {
                            e.stopPropagation();
                            handleMoveSlide(idx, 1);
                          }}
                          className="rounded p-1 hover:bg-white/10"
                          title="Geser turun"
                        >
                          <ArrowDown className="h-3 w-3" />
                        </button>
                        <button
                          type="button"
                          onClick={(e) => {
                            e.stopPropagation();
                            handleDuplicateSlide(idx);
                          }}
                          className="rounded p-1 hover:bg-white/10"
                          title="Duplikasi slide"
                        >
                          <Copy className="h-3 w-3" />
                        </button>
                        <button
                          type="button"
                          onClick={(e) => {
                            e.stopPropagation();
                            setConfirmDelete({
                              kind: "slide",
                              index: idx,
                              label: `Slide #${idx + 1}`,
                            });
                          }}
                          className="inline-flex items-center gap-0.5 rounded px-1.5 py-0.5 text-[10px] font-semibold text-rose-400 hover:bg-rose-500/20"
                          title="Hapus slide"
                        >
                          <Trash2 className="h-3 w-3" /> Hapus
                        </button>
                      </div>
                    </div>
                  );
                })}
              </div>
            </aside>

            {/* Center 540px Live Slide Canvas + Message List Editor */}
            <main className="flex flex-col items-center gap-4">
              {selectedPanel ? (
                <div className="flex w-full flex-col items-center rounded-2xl border border-white/10 bg-black/40 p-4">
                  <ClassicSlideCanvas
                    mode={selectedPanel.mode}
                    skin={selectedPanel.skin}
                    theme={selectedPanel.theme}
                    aspectRatio={selectedPanel.aspect_ratio}
                    watermarkText={watermarkText}
                    slideNumber={selectedIdx + 1}
                    cast={characters}
                    docJson={selectedPanel.doc_json}
                    scale={0.78}
                  />
                </div>
              ) : null}

              {/* Quick Interactive Message Stack on Current Chat Slide */}
              {selectedPanel && selectedPanel.mode === "chat" ? (
                <div className="w-full rounded-2xl border border-white/10 bg-white/[0.03] p-4">
                  <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
                    <span className="text-xs font-semibold text-slate-300">
                      Isi Slide #{selectedIdx + 1} · Slide {selectedIdx + 1}/{panels.length} (Edit / Geser / Balas / Pindah)
                    </span>
                    <label className="flex items-center gap-1.5 text-[11px] text-slate-400">
                      <input
                        type="checkbox"
                        checked={carrySplitContext}
                        onChange={(e) => setCarrySplitContext(e.target.checked)}
                      />
                      Salin bubble terakhir saat Pindah Slide
                    </label>
                  </div>

                  {(selectedPanel.doc_json.messages || []).length === 0 ? (
                    <div className="rounded-xl border border-dashed border-white/15 bg-black/20 p-5 text-center space-y-2.5">
                      <p className="text-xs text-slate-300 font-medium">
                        Slide ini masih kosong. Ketik dialog pertamamu di kolom kanan &quot;Tambah Pesan&quot;!
                      </p>
                      <button
                        type="button"
                        onClick={() => {
                          const sample = makeStarterPanel(characters, aspectRatio, watermarkText, true);
                          patchSelectedDoc({
                            contactId: sample.doc_json.contactId,
                            messages: sample.doc_json.messages,
                          });
                        }}
                        className="inline-flex items-center gap-1.5 rounded-xl border border-white/15 bg-white/10 px-3 py-1.5 text-[11px] font-semibold text-slate-200 hover:bg-white/15"
                      >
                        <Wand2 className="h-3.5 w-3.5 text-indigo-300" />
                        Isi Contoh Percakapan (Dapat Diedit)
                      </button>
                    </div>
                  ) : (
                    <div className="max-h-64 space-y-2 overflow-y-auto pr-1">
                      {(selectedPanel.doc_json.messages || []).map((m, mIdx) => {
                        const liveSenderName = m.isMe
                          ? "Kamu"
                          : resolvePanelParticipant(
                              characters,
                              m.senderId || m.sender || selectedPanel.doc_json.contactId,
                              selectedPanel.doc_json.participantNameOverrides
                            ).display_name;
                        const totalMsgs = (selectedPanel.doc_json.messages || []).length;
                        return (
                          <div
                            key={m.id || mIdx}
                            className={`flex flex-wrap items-center justify-between gap-2 rounded-xl border px-3 py-2 text-xs ${
                              editingMsgIdx === mIdx
                                ? "border-indigo-400 bg-indigo-500/15"
                                : "border-white/10 bg-black/25"
                            }`}
                          >
                            <button
                              type="button"
                              onClick={() => handleStartEditMessage(mIdx)}
                              className="min-w-0 flex-1 text-left hover:opacity-90"
                              title="Klik untuk mengedit pesan ini"
                            >
                              <span className="font-semibold text-indigo-300">
                                {liveSenderName} ({m.kind || "text"}):
                              </span>{" "}
                              <span className="text-slate-200">{m.text}</span>
                            </button>
                            <div className="flex flex-wrap items-center gap-1">
                              <button
                                type="button"
                                disabled={mIdx === 0}
                                onClick={() => handleMoveMessage(mIdx, -1)}
                                className="rounded border border-white/10 p-1 hover:bg-white/10 disabled:opacity-30"
                                title="Naikkan urutan pesan"
                              >
                                <ArrowUp className="h-3 w-3" />
                              </button>
                              <button
                                type="button"
                                disabled={mIdx === totalMsgs - 1}
                                onClick={() => handleMoveMessage(mIdx, 1)}
                                className="rounded border border-white/10 p-1 hover:bg-white/10 disabled:opacity-30"
                                title="Turunkan urutan pesan"
                              >
                                <ArrowDown className="h-3 w-3" />
                              </button>
                              <button
                                type="button"
                                onClick={() => handleStartEditMessage(mIdx)}
                                className="inline-flex items-center gap-1 rounded border border-sky-400/35 bg-sky-500/10 px-2 py-0.5 text-[10.5px] text-sky-200 hover:bg-sky-500/20"
                                title="Edit isi pesan"
                              >
                                <Pencil className="h-3 w-3" /> Edit
                              </button>
                              {REACTION_CHOICES.slice(0, 4).map((emoji) => (
                                <button
                                  key={emoji}
                                  type="button"
                                  onClick={() => {
                                    const updated = (selectedPanel.doc_json.messages || []).map(
                                      (item, i) =>
                                        i === mIdx
                                          ? {
                                              ...item,
                                              reaction: item.reaction === emoji ? "" : emoji,
                                            }
                                          : item
                                    );
                                    patchSelectedDoc({ messages: updated });
                                  }}
                                  className={`rounded px-1.5 py-0.5 text-[11px] ${
                                    m.reaction === emoji ? "bg-indigo-500/40" : "hover:bg-white/10"
                                  }`}
                                >
                                  {emoji}
                                </button>
                              ))}
                              <button
                                type="button"
                                onClick={() => setReplyTargetIdx(mIdx)}
                                className="rounded border border-white/10 px-2 py-0.5 text-[10.5px] hover:bg-white/10"
                              >
                                Reply
                              </button>
                              {mIdx > 0 ? (
                                <button
                                  type="button"
                                  onClick={() => handleSplitSlideAt(mIdx)}
                                  className="inline-flex items-center gap-1 rounded border border-amber-400/30 bg-amber-500/10 px-2 py-0.5 text-[10.5px] text-amber-300 hover:bg-amber-500/20"
                                  title="Pindah ke slide baru mulai dari pesan ini"
                                >
                                  <Scissors className="h-3 w-3" /> Pindah ke Slide Baru
                                </button>
                              ) : null}
                              <button
                                type="button"
                                onClick={() =>
                                  setConfirmDelete({
                                    kind: "message",
                                    index: mIdx,
                                    label: `Pesan #${mIdx + 1} dari ${liveSenderName}`,
                                  })
                                }
                                className="inline-flex items-center gap-1 rounded px-2 py-0.5 text-[10.5px] font-semibold text-rose-400 hover:bg-rose-500/20"
                              >
                                <Trash2 className="h-3.5 w-3.5" /> Hapus
                              </button>
                            </div>
                          </div>
                        );
                      })}
                    </div>
                  )}
                </div>
              ) : null}
            </main>

            {/* Right Panel: Cast Bar, Bubble Composer & Slide Properties */}
            <aside className="space-y-4">
              {/* 1-Tap Cast Thumb Bar */}
              <section className="rounded-2xl border border-white/10 bg-white/[0.03] p-4">
                <div className="mb-2.5 flex items-center justify-between">
                  <span className="text-xs font-semibold text-slate-300">
                    Cast Live (1-Tap Pengirim)
                  </span>
                  <button
                    type="button"
                    onClick={() => {
                      setCastFormKey(null);
                      setCastName("");
                      setCastHandle("");
                      setCastAvatarUrl("");
                      setShowCastModal(true);
                    }}
                    className="inline-flex items-center gap-1 rounded-lg bg-white/10 px-2 py-1 text-[11px] font-medium hover:bg-white/20"
                  >
                    <UserPlus className="h-3 w-3" /> Tokoh
                  </button>
                </div>

                <div className="flex flex-wrap gap-2">
                  {selectedPanel?.mode !== "post" ? (
                    <button
                      type="button"
                      onClick={() => setActiveSpeakerKey("me")}
                      className={`rounded-full px-3 py-1.5 text-xs font-semibold transition ${
                        activeSpeakerKey === "me"
                          ? "bg-indigo-500 text-white"
                          : "border border-white/10 bg-black/30 text-slate-300"
                      }`}
                    >
                      Kamu (Kanan)
                    </button>
                  ) : null}
                  {characters.map((ch) => {
                    const isSelectedCast =
                      selectedPanel?.mode === "post"
                        ? (selectedPanel.doc_json.contactId || characters[0]?.char_key) ===
                          ch.char_key
                        : activeSpeakerKey === ch.char_key;
                    return (
                      <div key={ch.char_key} className="inline-flex items-center">
                        <button
                          type="button"
                          onClick={() => {
                            setActiveSpeakerKey(ch.char_key);
                            if (selectedPanel?.mode === "post") {
                              patchSelectedDoc({ contactId: ch.char_key });
                            }
                          }}
                          className={`rounded-l-full px-3 py-1.5 text-xs font-semibold transition ${
                            isSelectedCast
                              ? "bg-indigo-500 text-white"
                              : "border border-white/10 bg-black/30 text-slate-300"
                          }`}
                        >
                          {ch.display_name}
                        </button>
                        <button
                          type="button"
                          onClick={() => {
                            setCastFormKey(ch.char_key);
                            setCastName(ch.display_name);
                            setCastHandle(ch.handle || "");
                            setCastColor(ch.avatar_color || "#6366F1");
                            setCastAvatarUrl(ch.avatar_url || "");
                            setCastVerified(ch.verified_tier || "blue");
                            setShowCastModal(true);
                          }}
                          className="rounded-r-full border border-l-0 border-white/10 bg-black/30 px-2 py-1.5 text-[10px] text-slate-400 hover:text-white"
                          title="Edit tokoh secara live"
                        >
                          ✎
                        </button>
                      </div>
                    );
                  })}
                </div>

                {activeSpeakerKey !== "me" && selectedPanel ? (
                  <div className="mt-3 flex gap-2">
                    <input
                      value={nicknameInput}
                      onChange={(e) => setNicknameInput(e.target.value)}
                      placeholder="Julukan khusus slide ini (opsional)..."
                      className="flex-1 rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white outline-none"
                    />
                    <button
                      type="button"
                      onClick={() => {
                        patchSelectedDoc({
                          participantNameOverrides: {
                            ...(selectedPanel.doc_json.participantNameOverrides || {}),
                            [activeSpeakerKey]: nicknameInput.trim(),
                          },
                        });
                        setNicknameInput("");
                        toast.success("Nickname override diterapkan pada slide ini!");
                      }}
                      className="rounded-xl bg-white/10 px-2.5 py-1.5 text-[11px] font-medium hover:bg-white/20"
                    >
                      Terapkan
                    </button>
                  </div>
                ) : null}
              </section>

              {selectedPanel && selectedPanel.mode === "post" ? (
                <ClassicPostInspector
                  panel={selectedPanel}
                  cast={characters}
                  onPatchDoc={patchSelectedDoc}
                />
              ) : selectedPanel &&
                (selectedPanel.mode === "narration" ||
                  selectedPanel.mode === "lockscreen" ||
                  selectedPanel.mode === "call") ? (
                <ClassicFase3Inspector
                  panel={selectedPanel}
                  cast={characters}
                  onPatchDoc={patchSelectedDoc}
                />
              ) : selectedPanel && selectedPanel.mode === "image" ? (
                <ClassicFase4Inspector
                  seriesId={seriesId}
                  episodeId={episodeId}
                  panel={selectedPanel}
                  onPatchDoc={patchSelectedDoc}
                  onPanelsAdded={(added) => {
                    const mapped = added.map((raw) =>
                      fromServerClassicPanel(raw, aspectRatio)
                    );
                    const next = [...panels, ...mapped];
                    commitPanels(next);
                    if (mapped.length > 0) setSelectedIdx(next.length - 1);
                  }}
                />
              ) : selectedPanel &&
                (selectedPanel.mode === "profile" ||
                  selectedPanel.mode === "story" ||
                  selectedPanel.mode === "story_notes" ||
                  selectedPanel.mode === "live" ||
                  selectedPanel.mode === "inbox" ||
                  selectedPanel.mode === "corpo") ? (
                <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-4">
                  <ClassicFase6Inspector
                    panel={selectedPanel}
                    cast={characters}
                    onPatchDoc={patchSelectedDoc}
                    onChangeSkin={(nextSkin) => patchSelectedPanel({ skin: nextSkin })}
                  />
                </div>
              ) : (
                <form
                  onSubmit={handleAddMessage}
                  className="space-y-3 rounded-2xl border border-white/10 bg-white/[0.03] p-4"
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-xs font-semibold text-slate-300">
                      {editingMsgIdx !== null ? `Edit Pesan #${editingMsgIdx + 1}` : "Tambah Pesan"}
                    </span>
                    <div className="flex items-center gap-1.5">
                      {editingMsgIdx !== null ? (
                        <button
                          type="button"
                          onClick={handleCancelEditMessage}
                          className="rounded-lg border border-white/10 px-2 py-1 text-[10.5px] text-slate-300 hover:bg-white/10"
                        >
                          Batal Edit
                        </button>
                      ) : null}
                      <select
                        value={msgKind}
                        onChange={(e) => setMsgKind(e.target.value as ClassicChatBubbleKind)}
                        className="rounded-lg border border-white/10 bg-[#151822] px-2 py-1 text-[11px] text-white"
                      >
                        <option value="text">Teks Normal</option>
                        <option value="separator">Pemisah Waktu / Narasi</option>
                        <option value="voice">Voice Note</option>
                        <option value="typing">Sedang Mengetik (...)</option>
                        <option value="call_pill">Pil Panggilan</option>
                        <option value="unsent">Pesan Ditarik</option>
                      </select>
                    </div>
                  </div>

                  {replyTargetIdx !== null ? (
                    <div className="flex items-center justify-between rounded-lg bg-indigo-500/15 px-2.5 py-1 text-[11px] text-indigo-200">
                      <span>Membalas pesan #{replyTargetIdx + 1}</span>
                      <button type="button" onClick={() => setReplyTargetIdx(null)}>
                        ✕
                      </button>
                    </div>
                  ) : null}

                  <textarea
                    rows={2}
                    value={msgText}
                    onChange={(e) => setMsgText(e.target.value)}
                    placeholder="Ketik dialog..."
                    className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-xs text-white outline-none focus:border-indigo-400"
                  />

                  <div className="flex flex-wrap items-center gap-2">
                    <input
                      value={msgTime}
                      onChange={(e) => setMsgTime(e.target.value)}
                      placeholder="21:15"
                      title="Jam pesan"
                      className="w-16 rounded-xl border border-white/10 bg-black/30 px-2 py-1.5 text-xs text-white"
                    />
                    <select
                      value={msgBubbleColor}
                      onChange={(e) =>
                        setMsgBubbleColor(e.target.value as "auto" | "blue" | "green" | "gray")
                      }
                      title="Warna bubble pesan ini"
                      className="rounded-xl border border-white/10 bg-[#151822] px-2 py-1.5 text-[11px] text-white"
                    >
                      <option value="auto">Warna: Auto</option>
                      <option value="blue">Biru (iMessage)</option>
                      <option value="green">Hijau (SMS/WA)</option>
                      <option value="gray">Abu-abu (Terima)</option>
                    </select>
                    {msgKind === "voice" ? (
                      <input
                        value={voiceDur}
                        onChange={(e) => setVoiceDur(e.target.value)}
                        placeholder="0:14"
                        className="w-16 rounded-xl border border-white/10 bg-black/30 px-2 py-1.5 text-xs text-white"
                      />
                    ) : null}
                    <label className="inline-flex cursor-pointer items-center gap-1 rounded-xl border border-white/10 px-2.5 py-1.5 text-[11px] hover:bg-white/5">
                      <ImagePlus className="h-3.5 w-3.5" />
                      {isUploadingPhoto ? "Mengunggah..." : `Foto (${msgPhotos.length}/6)`}
                      <input
                        type="file"
                        accept="image/*"
                        className="hidden"
                        onChange={(e) => {
                          handleUploadPhotoBubble(e.target.files?.[0]);
                          e.target.value = "";
                        }}
                      />
                    </label>
                    <button
                      type="submit"
                      disabled={isUploadingPhoto}
                      className="ml-auto inline-flex items-center gap-1 rounded-xl bg-indigo-500 px-3 py-1.5 text-xs font-semibold text-white hover:bg-indigo-400 disabled:opacity-50"
                    >
                      {editingMsgIdx !== null ? (
                        <>
                          <CheckCircle2 className="h-3.5 w-3.5" /> Simpan Edit
                        </>
                      ) : (
                        <>
                          <Plus className="h-3.5 w-3.5" /> Tambah
                        </>
                      )}
                    </button>
                  </div>

                  {msgPhotos.length > 0 ? (
                    <div className="flex flex-wrap gap-2 pt-1">
                      {msgPhotos.map((p, pIdx) => (
                        <div key={p + pIdx} className="relative h-12 w-12 overflow-hidden rounded-lg border border-white/15">
                          <img
                            src={resolveMediaUrl(p)}
                            alt={`Lampiran ${pIdx + 1}`}
                            className="h-full w-full object-cover"
                          />
                          <button
                            type="button"
                            onClick={() =>
                              setMsgPhotos((prev) => prev.filter((_, i) => i !== pIdx))
                            }
                            className="absolute right-0.5 top-0.5 rounded-full bg-black/80 p-0.5 text-[9px] text-white"
                            title="Hapus foto ini"
                          >
                            ✕
                          </button>
                        </div>
                      ))}
                    </div>
                  ) : null}
                </form>
              )}

              {/* Slide Properties, Skin, Status Bar, Clone & Watermark */}
              {selectedPanel ? (
                <section className="space-y-3 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-semibold text-slate-300">
                      Skin & Tampilan Slide
                    </span>
                    <button
                      type="button"
                      onClick={handleApplyCloneFromPrevSlide}
                      className="inline-flex items-center gap-1 rounded-lg bg-white/10 px-2 py-1 text-[10.5px] hover:bg-white/20"
                    >
                      <Wand2 className="h-3 w-3" /> Clone Slide Sebelumnya
                    </button>
                  </div>

                  <div className="flex flex-wrap gap-1.5">
                    {(
                      [
                        { id: "chat", label: "Chat", skin: "imessage_glass" },
                        { id: "post", label: "Post", skin: "twitter" },
                        { id: "narration", label: "Narasi", skin: "paper" },
                        { id: "lockscreen", label: "Lock", skin: "ios_lockscreen" },
                        { id: "call", label: "Call", skin: "ios_audio" },
                        { id: "image", label: "Foto/Cover", skin: "upload_image" },
                        ...CLASSIC_FASE6_MODE_META.map((m) => ({
                          id: m.id,
                          label: m.shortLabel,
                          skin: m.defaultSkin,
                        })),
                      ] as const
                    ).map((mTab) => (
                      <button
                        key={mTab.id}
                        type="button"
                        onClick={() => {
                          if (mTab.id === "chat" || mTab.id === "post") {
                            const converted = switchPanelModeOrSkin(
                              selectedPanel,
                              mTab.id,
                              selectedPanel.mode === mTab.id
                                ? selectedPanel.skin
                                : mTab.skin
                            );
                            patchSelectedPanel(converted);
                          } else if (defaultModeForFase6Skin(mTab.skin)) {
                            const nextMode = mTab.id as ClassicFase6Mode;
                            const nextSkin =
                              selectedPanel.mode === nextMode
                                ? selectedPanel.skin
                                : mTab.skin;
                            const starter = createStarterFase6Panel(
                              nextMode,
                              nextSkin,
                              characters,
                              selectedPanel.theme,
                              watermarkText,
                              selectedPanel.sort_order
                            );
                            patchSelectedPanel({
                              mode: starter.mode,
                              skin: starter.skin,
                              aspect_ratio: starter.aspect_ratio,
                              doc_json: {
                                ...starter.doc_json,
                                ...selectedPanel.doc_json,
                                statusBar: selectedPanel.doc_json.statusBar || starter.doc_json.statusBar,
                                watermarkText: selectedPanel.doc_json.watermarkText || starter.doc_json.watermarkText,
                              },
                            });
                          } else {
                            patchSelectedPanel({
                              mode: mTab.id,
                              skin:
                                selectedPanel.mode === mTab.id
                                  ? selectedPanel.skin
                                  : mTab.skin,
                            });
                          }
                        }}
                        className={`rounded-xl border px-2.5 py-1 text-[11px] font-semibold ${
                          selectedPanel.mode === mTab.id
                            ? "border-indigo-400 bg-indigo-500/20 text-indigo-200"
                            : "border-white/10 bg-black/30 text-slate-400"
                        }`}
                      >
                        {mTab.label}
                      </button>
                    ))}
                  </div>

                  <div className="grid grid-cols-2 gap-2">
                    <select
                      value={selectedPanel.skin}
                      onChange={(e) => patchSelectedPanel({ skin: e.target.value })}
                      className="rounded-xl border border-white/10 bg-[#151822] px-2.5 py-2 text-xs text-white"
                    >
                      {(selectedPanel.mode === "post"
                        ? CLASSIC_POST_SKINS
                        : selectedPanel.mode === "narration"
                        ? CLASSIC_NARRATION_SKINS
                        : selectedPanel.mode === "call"
                        ? CLASSIC_CALL_SKINS
                        : selectedPanel.mode === "image"
                        ? CLASSIC_IMAGE_SKINS
                        : selectedPanel.mode === "lockscreen"
                        ? [{ id: "ios_lockscreen", label: "iOS Lockscreen" }]
                        : CLASSIC_FASE6_MODE_META.some((m) => m.id === selectedPanel.mode)
                        ? CLASSIC_FASE6_SKINS.filter((s) => s.mode === selectedPanel.mode)
                        : FASE1_SKINS
                      ).map((s) => (
                        <option key={s.id} value={s.id}>
                          {s.label}
                        </option>
                      ))}
                    </select>

                    <button
                      type="button"
                      onClick={() =>
                        patchSelectedPanel({
                          theme: selectedPanel.theme === "dark" ? "light" : "dark",
                        })
                      }
                      className="inline-flex items-center justify-center gap-1.5 rounded-xl border border-white/10 bg-black/30 px-2.5 py-2 text-xs"
                    >
                      {selectedPanel.theme === "dark" ? (
                        <>
                          <Moon className="h-3.5 w-3.5 text-indigo-300" /> Mode Gelap
                        </>
                      ) : (
                        <>
                          <Sun className="h-3.5 w-3.5 text-amber-300" /> Mode Terang
                        </>
                      )}
                    </button>
                  </div>

                  <div className="grid grid-cols-2 gap-2">
                    <select
                      value={aspectRatio}
                      onChange={(e) => {
                        const r = e.target.value as ClassicAspectRatio;
                        setAspectRatio(r);
                        const lockedAll = panels.map((p) => ({
                          ...p,
                          aspect_ratio: r,
                          needs_rerender: true,
                        }));
                        commitPanels(lockedAll);
                        toast.success(`Rasio episode dikunci seragam (${r}) ke semua slide.`);
                      }}
                      title="Kunci Rasio Episode (diterapkan ke semua slide)"
                      className="rounded-xl border border-white/10 bg-[#151822] px-2.5 py-2 text-xs text-white"
                    >
                      {Object.values(CLASSIC_ASPECT_RATIOS).map((r) => (
                        <option key={r.ratio} value={r.ratio}>
                          {r.label}
                        </option>
                      ))}
                    </select>

                    <select
                      value=""
                      onChange={(e) => {
                        const preset =
                          STATUS_BAR_PRESETS[
                            e.target.value as keyof typeof STATUS_BAR_PRESETS
                          ];
                        if (preset) patchSelectedDoc({ statusBar: { ...preset } });
                      }}
                      className="rounded-xl border border-white/10 bg-[#151822] px-2.5 py-2 text-xs text-white"
                    >
                      <option value="">Preset Status Bar...</option>
                      <option value="pagi_0941">Pagi · 09:41 · 100%</option>
                      <option value="malam_2115">Malam · 21:15 · Wi-Fi</option>
                      <option value="tengah_malam_2359">Larut · 23:59 · 34%</option>
                      <option value="lowbat_07">Lowbat · 01:42 · 7%</option>
                    </select>
                  </div>

                  {/* Custom iFake Status Bar Additional Settings */}
                  {(() => {
                    const sb = selectedPanel.doc_json.statusBar ?? STATUS_BAR_PRESETS.malam_2115;
                    const patchSB = (sbPatch: Partial<typeof sb>) =>
                      patchSelectedDoc({
                        statusBar: { ...sb, ...sbPatch },
                      });
                    return (
                      <div className="space-y-2 rounded-xl border border-white/10 bg-black/25 p-2.5 text-[11px]">
                        <div className="flex items-center justify-between">
                          <span className="font-semibold text-slate-300">
                            Pengaturan Status Bar &amp; Area Pesan
                          </span>
                          <button
                            type="button"
                            onClick={() => {
                              const synced = panels.map((p) => ({
                                ...p,
                                needs_rerender: true,
                                doc_json: {
                                  ...p.doc_json,
                                  statusBar: { ...sb },
                                },
                              }));
                              commitPanels(synced);
                              toast.success(`Status bar (${sb.time || "21:15"}) disinkronkan ke seluruh slide.`);
                            }}
                            className="text-[10px] font-bold text-indigo-300 hover:underline"
                          >
                            Sinkron ke Semua Slide
                          </button>
                        </div>
                        <div className="grid grid-cols-3 gap-1.5">
                          <input
                            value={sb.time || "21:15"}
                            onChange={(e) => patchSB({ time: e.target.value })}
                            placeholder="Jam (21:47)"
                            className="rounded-lg border border-white/10 bg-black/40 px-2 py-1 text-white"
                          />
                          <input
                            value={sb.carrier || ""}
                            onChange={(e) => patchSB({ carrier: e.target.value })}
                            placeholder="Operator (Telkomsel)"
                            className="rounded-lg border border-white/10 bg-black/40 px-2 py-1 text-white"
                          />
                          <input
                            type="number"
                            min={0}
                            max={100}
                            value={sb.battery ?? 80}
                            onChange={(e) =>
                              patchSB({
                                battery: Math.max(0, Math.min(100, Number(e.target.value) || 0)),
                              })
                            }
                            placeholder="Baterai %"
                            className="rounded-lg border border-white/10 bg-black/40 px-2 py-1 text-white"
                          />
                        </div>
                        <div className="grid grid-cols-3 gap-1.5">
                          <select
                            value={sb.network || "Wi-Fi"}
                            onChange={(e) => patchSB({ network: e.target.value as any })}
                            className="rounded-lg border border-white/10 bg-[#151822] px-2 py-1 text-white"
                          >
                            <option value="5G">5G</option>
                            <option value="LTE">LTE / 4G</option>
                            <option value="Wi-Fi">Wi-Fi</option>
                          </select>
                          <select
                            value={sb.signalBars ?? 4}
                            onChange={(e) => patchSB({ signalBars: Number(e.target.value) })}
                            className="rounded-lg border border-white/10 bg-[#151822] px-2 py-1 text-white"
                          >
                            <option value={4}>Sinyal 4/4</option>
                            <option value={3}>Sinyal 3/4</option>
                            <option value={2}>Sinyal 2/4</option>
                            <option value={1}>Sinyal 1/4</option>
                            <option value={0}>Tanpa Sinyal</option>
                          </select>
                          <select
                            value={selectedPanel.doc_json.messageArea || "imessage"}
                            onChange={(e) =>
                              patchSelectedDoc({
                                messageArea: e.target.value as "imessage" | "sms",
                              })
                            }
                            className="rounded-lg border border-white/10 bg-[#151822] px-2 py-1 text-white"
                          >
                            <option value="imessage">iMessage (Biru)</option>
                            <option value="sms">Text Message / SMS (Hijau)</option>
                          </select>
                        </div>
                        <div className="flex flex-wrap items-center gap-3 pt-0.5 text-slate-300">
                          <label className="inline-flex items-center gap-1 cursor-pointer">
                            <input
                              type="checkbox"
                              checked={sb.showBatteryPercent !== false}
                              onChange={(e) => patchSB({ showBatteryPercent: e.target.checked })}
                            />
                            <span>Tampil % Baterai</span>
                          </label>
                          <label className="inline-flex items-center gap-1 cursor-pointer">
                            <input
                              type="checkbox"
                              checked={Boolean(sb.airplaneMode)}
                              onChange={(e) => patchSB({ airplaneMode: e.target.checked })}
                            />
                            <span>Mode Pesawat</span>
                          </label>
                          <label className="inline-flex items-center gap-1 cursor-pointer">
                            <input
                              type="checkbox"
                              checked={Boolean(sb.bluetooth)}
                              onChange={(e) => patchSB({ bluetooth: e.target.checked })}
                            />
                            <span>Bluetooth</span>
                          </label>
                        </div>
                      </div>
                    );
                  })()}

                  <label className="flex items-center gap-2 text-xs text-slate-300">
                    <input
                      type="checkbox"
                      checked={Boolean(selectedPanel.doc_json.isGroup)}
                      onChange={(e) =>
                        patchSelectedDoc({
                          isGroup: e.target.checked,
                          groupName:
                            selectedPanel.doc_json.groupName || "Grup Chat",
                        })
                      }
                    />
                    Mode Grup Chat
                  </label>

                  {selectedPanel.doc_json.isGroup ? (
                    <input
                      value={String(selectedPanel.doc_json.groupName || "")}
                      onChange={(e) => patchSelectedDoc({ groupName: e.target.value })}
                      placeholder="Nama grup chat..."
                      className="w-full rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
                    />
                  ) : null}

                  <div>
                    <label className="mb-1 block text-[11px] text-slate-400">
                      Watermark Bawah Slide (maks 48)
                    </label>
                    <input
                      value={watermarkText}
                      onChange={(e) => setWatermarkText(e.target.value.slice(0, 48))}
                      placeholder={CLASSIC_DEFAULT_WATERMARK}
                      className="w-full rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
                    />
                  </div>
                </section>
              ) : null}

              {/* Series Reusable Panel Templates */}
              <section className="rounded-2xl border border-white/10 bg-white/[0.03] p-4 space-y-2.5">
                <div className="flex items-center justify-between">
                  <span className="text-xs font-semibold uppercase tracking-wider text-slate-400">
                    Template Panel Seri ({panelTemplates.length}/12)
                  </span>
                </div>
                <div className="flex gap-1.5">
                  <input
                    value={templateNameInput}
                    onChange={(e) => setTemplateNameInput(e.target.value)}
                    placeholder="Nama template..."
                    className="flex-1 rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
                  />
                  <button
                    type="button"
                    disabled={!selectedPanel}
                    onClick={handleSaveAsTemplate}
                    className="inline-flex items-center gap-1 rounded-xl bg-indigo-500/20 border border-indigo-400/30 px-2.5 py-1.5 text-xs font-semibold text-indigo-200 hover:bg-indigo-500/30 disabled:opacity-40"
                    title="Simpan panel ini sebagai template seri"
                  >
                    <BookmarkPlus className="h-3.5 w-3.5" />
                    Simpan
                  </button>
                </div>
                {panelTemplates.length > 0 ? (
                  <div className="max-h-40 space-y-1.5 overflow-y-auto pr-1">
                    {panelTemplates.map((tpl) => (
                      <div
                        key={tpl.id}
                        className="flex items-center justify-between gap-2 rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs"
                      >
                        <button
                          type="button"
                          onClick={() => handleApplyTemplate(tpl)}
                          className="min-w-0 flex-1 text-left hover:text-indigo-300"
                        >
                          <div className="truncate font-semibold text-white">{tpl.name}</div>
                          <div className="truncate text-[10px] text-slate-400">
                            {tpl.mode} · {tpl.skin}
                          </div>
                        </button>
                        <button
                          type="button"
                          onClick={() => handleDeleteTemplate(tpl.id)}
                          className="text-slate-400 hover:text-rose-400"
                          title="Hapus template"
                        >
                          <Trash2 className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    ))}
                  </div>
                ) : (
                  <p className="text-[11px] text-slate-500">
                    Simpan susunan chat, profil, atau email favorit biar bisa dipakai ulang 1-klik.
                  </p>
                )}
              </section>
            </aside>
          </div>
        )}

        {/* Confirm Delete Modal (Slide / Message) */}
        {confirmDelete ? (
          <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4">
            <div className="w-full max-w-sm space-y-4 rounded-2xl border border-white/15 bg-[#151822] p-5">
              <h2 className="text-sm font-bold text-white">
                Konfirmasi Hapus {confirmDelete.kind === "slide" ? "Slide" : "Pesan"}
              </h2>
              <p className="text-xs text-slate-300 leading-relaxed">
                Yakin ingin menghapus <strong>{confirmDelete.label}</strong>? Tindakan ini masih bisa di-Undo dengan Ctrl+Z sebelum reload.
              </p>
              <div className="flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setConfirmDelete(null)}
                  className="rounded-xl border border-white/15 px-3.5 py-2 text-xs font-semibold text-slate-300 hover:bg-white/10"
                >
                  Batal
                </button>
                <button
                  type="button"
                  onClick={handleConfirmDelete}
                  className="rounded-xl bg-rose-600 px-3.5 py-2 text-xs font-semibold text-white hover:bg-rose-500"
                >
                  Ya, Hapus
                </button>
              </div>
            </div>
          </div>
        ) : null}

        {/* Outline / Quick Paste Modal */}
        {showOutlineDrawer ? (
          <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
            <div className="w-full max-w-lg space-y-3 rounded-2xl border border-white/10 bg-[#151822] p-5">
              <div className="flex items-center justify-between">
                <h2 className="flex items-center gap-2 text-sm font-semibold">
                  <Sparkles className="h-4 w-4 text-indigo-300" /> Quick Paste Naskah & Outline
                </h2>
                <button type="button" onClick={() => setShowOutlineDrawer(false)}>
                  ✕
                </button>
              </div>
              <p className="text-xs text-slate-400">
                Tempel dialog format <code>Tokoh: teks</code> (gunakan <code>Kamu:</code> untuk bubble kanan). Otomatis dipecah menjadi beberapa slide carousel!
              </p>
              <textarea
                rows={8}
                value={outlineDraft}
                onChange={(e) => setOutlineDraft(e.target.value)}
                placeholder={"Raka: Kamu masih di kampus?\nKamu: Masih ngerjain tugas.\nRaka: Tunggu di lobby, aku jemput."}
                className="w-full rounded-xl border border-white/10 bg-black/40 p-3 text-xs text-white outline-none"
              />
              <div className="flex items-center justify-between">
                <label className="flex items-center gap-2 text-xs text-slate-300">
                  Pesan / slide:
                  <input
                    type="number"
                    min={1}
                    max={20}
                    value={outlineChunkSize}
                    onChange={(e) => setOutlineChunkSize(Number(e.target.value) || 6)}
                    className="w-16 rounded-lg border border-white/10 bg-black/30 px-2 py-1 text-xs"
                  />
                </label>
                <button
                  type="button"
                  onClick={handleImportOutline}
                  className="rounded-xl bg-indigo-500 px-4 py-2 text-xs font-semibold text-white hover:bg-indigo-400"
                >
                  Buat Slide Otomatis
                </button>
              </div>
            </div>
          </div>
        ) : null}

        {/* Cast Add / Edit Live Modal */}
        {showCastModal ? (
          <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
            <form
              onSubmit={handleSaveCharacterModal}
              className="w-full max-w-md space-y-3 rounded-2xl border border-white/10 bg-[#151822] p-5"
            >
              <div className="flex items-center justify-between">
                <h2 className="text-sm font-semibold">
                  {castFormKey ? "Edit Tokoh Live Cast" : "Tambah Tokoh Baru"}
                </h2>
                <button type="button" onClick={() => setShowCastModal(false)}>
                  ✕
                </button>
              </div>
              <input
                value={castName}
                onChange={(e) => setCastName(e.target.value)}
                placeholder="Nama tokoh (mis. Raka)"
                className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-xs text-white"
              />
              <input
                value={castHandle}
                onChange={(e) => setCastHandle(e.target.value)}
                placeholder="@handle (mis. raka_p)"
                className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-xs text-white"
              />
              <div className="flex items-center gap-3">
                <input
                  type="color"
                  value={castColor}
                  onChange={(e) => setCastColor(e.target.value)}
                  className="h-9 w-12 rounded border border-white/10 bg-transparent"
                />
                <select
                  value={castVerified}
                  onChange={(e) => setCastVerified(e.target.value as any)}
                  className="flex-1 rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-xs text-white"
                >
                  <option value="none">Tanpa Centang</option>
                  <option value="blue">Verified Biru</option>
                  <option value="gold">Verified Emas</option>
                  <option value="grey">Verified Abu</option>
                </select>
                <label className="cursor-pointer rounded-xl border border-white/10 px-3 py-2 text-xs hover:bg-white/5">
                  {isUploadingCastAvatar ? "Uploading..." : "Foto"}
                  <input
                    type="file"
                    accept="image/*"
                    className="hidden"
                    onChange={(e) => {
                      handleUploadCastAvatar(e.target.files?.[0]);
                      e.target.value = "";
                    }}
                  />
                </label>
              </div>
              {castAvatarUrl ? (
                <div className="flex items-center gap-2.5 rounded-xl border border-white/10 bg-black/30 p-2 text-xs">
                  <img
                    src={resolveMediaUrl(castAvatarUrl)}
                    alt="Preview Avatar"
                    className="h-9 w-9 rounded-full object-cover border border-white/15"
                  />
                  <span className="flex-1 truncate text-[11px] text-slate-300">
                    Foto profil terpasang
                  </span>
                  <button
                    type="button"
                    onClick={() => setCastAvatarUrl("")}
                    className="text-[11px] text-rose-400 hover:underline"
                  >
                    Hapus Foto
                  </button>
                </div>
              ) : null}
              <div className="flex items-center justify-between pt-2">
                {castFormKey ? (
                  <button
                    type="button"
                    onClick={() => {
                      handleDeleteCast(castFormKey);
                      setShowCastModal(false);
                    }}
                    className="text-xs text-rose-400 hover:underline"
                  >
                    Hapus tokoh
                  </button>
                ) : (
                  <span />
                )}
                <button
                  type="submit"
                  className="rounded-xl bg-indigo-500 px-4 py-2 text-xs font-semibold text-white"
                >
                  Simpan Live Cast
                </button>
              </div>
            </form>
          </div>
        ) : null}

        {/* QC Reread Carousel Preview Modal */}
        {showQcCarousel && panels.length > 0 ? (
          <div className="fixed inset-0 z-50 flex flex-col items-center justify-center bg-black/85 p-4 backdrop-blur-xs">
            <div className="mb-3 flex w-full max-w-[540px] items-center justify-between text-white">
              <div>
                <h2 className="text-sm font-bold">QC Reread Carousel</h2>
                <p className="text-[11px] text-slate-300">
                  Slide {Math.min(qcIdx + 1, panels.length)} / {panels.length} · Mode Reader
                </p>
              </div>
              <button
                type="button"
                onClick={() => setShowQcCarousel(false)}
                className="rounded-lg bg-white/10 p-2 text-white hover:bg-white/20"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="relative flex w-full max-w-[540px] items-center justify-center">
              {(() => {
                const safeIdx = Math.max(0, Math.min(qcIdx, panels.length - 1));
                const panel = panels[safeIdx];
                return (
                  <div className="overflow-hidden rounded-2xl border border-white/15 shadow-2xl">
                    <ClassicSlideCanvas
                      mode={panel.mode}
                      skin={panel.skin}
                      theme={panel.theme}
                      aspectRatio={panel.aspect_ratio}
                      watermarkText={watermarkText}
                      slideNumber={safeIdx + 1}
                      cast={characters}
                      docJson={panel.doc_json}
                      scale={0.74}
                    />
                  </div>
                );
              })()}
            </div>

            <div className="mt-4 flex items-center gap-3">
              <button
                type="button"
                onClick={() => setQcIdx((i) => Math.max(0, i - 1))}
                disabled={qcIdx <= 0}
                className="inline-flex items-center gap-1 rounded-xl border border-white/15 bg-white/10 px-4 py-2 text-xs font-semibold text-white disabled:opacity-35"
              >
                <ChevronLeft className="h-4 w-4" />
                Prev
              </button>
              <span className="text-xs font-bold text-slate-200">
                {Math.min(qcIdx + 1, panels.length)} / {panels.length}
              </span>
              <button
                type="button"
                onClick={() => setQcIdx((i) => Math.min(panels.length - 1, i + 1))}
                disabled={qcIdx >= panels.length - 1}
                className="inline-flex items-center gap-1 rounded-xl border border-white/15 bg-white/10 px-4 py-2 text-xs font-semibold text-white disabled:opacity-35"
              >
                Next
                <ChevronRight className="h-4 w-4" />
              </button>
            </div>
          </div>
        ) : null}

        {/* Offscreen 1:1 Unscaled Capture Canvas (540px * 2x -> 1080px crisp slide) */}
        {captureTarget ? (
          <div
            aria-hidden="true"
            className="pointer-events-none fixed -left-[12000px] top-0 z-[-1]"
          >
            <ClassicSlideCanvas
              canvasRef={captureNodeRef}
              mode={captureTarget.mode}
              skin={captureTarget.skin}
              theme={captureTarget.theme}
              aspectRatio={captureTarget.aspect_ratio}
              watermarkText={watermarkText}
              cast={characters}
              docJson={captureTarget.doc_json}
              scale={1}
            />
          </div>
        ) : null}
      </div>
    </AppShell>
  );
}
