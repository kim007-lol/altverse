"use client";

import { EpisodeMusicPanel } from "@/components/shared/episode-music-panel";
import { AIStoryPartner } from "@/components/studio/ai/ai-story-partner";
import React, {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import { useParams, useRouter, useSearchParams } from "next/navigation";
import {
  ArrowDown,
  ArrowLeft,
  ArrowUp,
  CheckCircle2,
  Copy,
  Download,
  FileJson,
  FileText,
  ImagePlus,
  Layers,
  Loader2,
  Moon,
  Pencil,
  Plus,
  Redo2,
  RefreshCw,
  Save,
  Scissors,
  Send,
  Sun,
  Trash2,
  Undo2,
  UserPlus,
  Eye,
  ChevronLeft,
  ChevronRight,
  X,
  BookmarkPlus,
  Package,
  LayoutGrid,
  Users,
  SlidersHorizontal,
} from "lucide-react";
import { toast } from "sonner";
import { friendlyModernError } from "@/lib/modern-feedback";
import {
  classicDraftContent,
  lockClassicRatio,
  saveClassicEpisode,
} from "@/lib/classic-save-flow";
import workspaceStyles from "./classic-workspace.module.css";
import { AppShell } from "@/components/layout/app-shell";
import { useAuthStore } from "@/lib/auth-store";
import { translateServerMessage } from "@/lib/i18n";
import { useLanguageStore } from "@/lib/language-store";
import { classicSkinOptions } from "@/lib/classic-skin-catalog";
import {
  apiGet,
  apiPost,
  invalidateApiCache,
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
  advanceClassicClock,
  clampClassicFontScale,
  CLASSIC_FONT_SCALE_DEFAULT,
  CLASSIC_FONT_SCALE_MAX,
  CLASSIC_FONT_SCALE_MIN,
  CLASSIC_FONT_SCALE_STEP,
  createClassicUndoHistory,
  duplicateClassicPanel,
  findDirtyPanels,
  fromServerClassicCharacter,
  fromServerClassicPanel,
  makeClassicUid,
  parseOutlineDialogueLines,
  REACTION_CHOICES,
  resolveContactAliasesForViewer,
  resolvePanelParticipant,
  splitMessagesToNewSlide,
  STATUS_BAR_PRESETS,
  syncAllChatPanelsToPov,
  type ClassicCastMember,
  type ClassicChatBubbleKind,
  type ClassicChatMessage,
  type ClassicPanelRecord,
} from "@/lib/classic-studio-logic";
import {
  CLASSIC_EXPORT_PRESETS,
  buildClassicExportFilename,
  type ClassicExportPresetId,
} from "@/lib/classic-export-helpers";
import {
  autoSplitChatPanel,
  buildPdfBytesFromJpegs,
  parseQuickScriptToPanels,
  type ClassicAutoSplitCarryOver,
  type ClassicQuickSlideCard,
} from "@/lib/classic-autosplit";
import {
  buildCloudSyncPlan,
  clearLocalClassicDraft,
  loadLocalClassicDraft,
  playgroundTargetsEpisode,
  saveLocalClassicDraft,
  type LocalClassicDraft,
} from "@/lib/classic-local-draft";
import {
  deleteClassicCastCharacter,
  deleteClassicPanelOnServer,
  fetchClassicEpisodeBackup,
  fetchClassicStudioSession,
  loadClassicSeriesTemplates,
  moveOverflowClassicPanels,
  saveClassicSeriesTemplates,
  getClassicEpisodeZipUrl,
  reorderClassicPanelsOnServer,
  saveClassicEpisodeSettings,
  saveClassicPanelToServer,
  triggerClassicBackupDownload,
  updateClassicCastCharacter,
  uploadRenderedPanelSlide,
  upsertClassicCastCharacter,
  type ClassicRestoreResultData,
} from "@/lib/classic-studio-api";
import {
  normalizeOutlineItems,
  type ClassicOutlineItem,
} from "@/lib/fase3-logic";
import { UnifiedCastImportModal } from "@/components/studio/UnifiedCastImportModal";
import { ClassicSceneOutlinePanel } from "./ClassicSceneOutlinePanel";
import { ClassicBackupRestoreModal } from "./ClassicBackupRestoreModal";
import {
  createStarterPostPanel,
  switchPanelModeOrSkin,
} from "@/lib/classic-post-logic";
import {
  createStarterCallPanel,
  createStarterLockscreenPanel,
  createStarterNarrationPanel,
} from "@/lib/classic-fase3-logic";
import {
  createStarterCoverPanel,
  createStarterImagePanel,
} from "@/lib/classic-fase4-logic";
import { createStarterDatingPanel } from "@/lib/classic-dating-logic";
import { createStarterSearchPanel } from "@/lib/classic-search-logic";
import {
  normalizeClassicEmojiStyle,
  type ClassicEmojiStyle,
} from "@/lib/classic-emoji";
import { ClassicDatingInspector } from "./ClassicDatingInspector";
import { ClassicFase3Inspector } from "./ClassicFase3Inspector";
import { ClassicFase4Inspector } from "./ClassicFase4Inspector";
import { ClassicFase6Inspector } from "./ClassicFase6Inspector";
import { ClassicPostInspector } from "./ClassicPostInspector";
import { ClassicSearchInspector } from "./ClassicSearchInspector";
import { ClassicSlideCanvas } from "./ClassicSlideCanvas";
import { ClassicSlidePickerModal } from "./ClassicSlidePickerModal";
import {
  ClassicDeretanSlideView,
  type ClassicExportProgressState,
} from "./ClassicDeretanSlideView";
import { ClassicProfilPovView } from "./ClassicProfilPovView";
import { ClassicChatAppearancePanel } from "./ClassicChatAppearancePanel";
import {
  CLASSIC_FASE6_MODE_META,
  CLASSIC_STORY_BG_PRESETS,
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
  type ClassicStoryBgPresetId,
} from "@/lib/classic-fase6-logic";

function makeStarterPanel(
  cast: ClassicCastMember[],
  ratio: ClassicAspectRatio,
  watermarkText: string,
  withSampleMessages = false,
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
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);
  const [skinCatalog, setSkinCatalog] = useState<unknown>(null);
  const canLoadCatalog = isInitialized && Boolean(user);
  useEffect(() => {
    if (!canLoadCatalog) return;
    let cancelled = false;
    void apiGet<{ skins: unknown }>("author/classic/schema")
      .then((response) => {
        if (response.success && !cancelled) setSkinCatalog(response.data?.skins);
      })
      .catch(() => {});
    return () => { cancelled = true; };
  }, [canLoadCatalog]);
  const episodeId = Number(params?.id);
  const seriesIdParam = Number(searchParams.get("seriesId") || 0);

  const [seriesId, setSeriesId] = useState<number>(seriesIdParam);
  const [episodeTitle, setEpisodeTitle] = useState("AU Classic Studio");
  const [episodeNumber, setEpisodeNumber] = useState<number | string>(1);
  const [episodeSynopsis, setEpisodeSynopsis] = useState("");
  const [seriesSlug, setSeriesSlug] = useState("");
  const [aspectRatio, setAspectRatio] = useState<ClassicAspectRatio>("4:5");
  const [watermarkText, setWatermarkText] = useState(CLASSIC_DEFAULT_WATERMARK);
  const [defaultWaWallpaperUrl, setDefaultWaWallpaperUrl] = useState("");
  const [defaultEmojiStyle, setDefaultEmojiStyle] =
    useState<ClassicEmojiStyle>("native");
  const [isAuthorPro, setIsAuthorPro] = useState(false);
  const [activeStudioTab, setActiveStudioTab] = useState<
    "editor" | "slides" | "profil" | "script"
  >("editor");
  const [mobileComposerTab, setMobileComposerTab] = useState<
    "messages" | "contacts" | "look" | "order"
  >("messages");
  const [showInlineNewContact, setShowInlineNewContact] = useState(false);
  const [inlineContactName, setInlineContactName] = useState("");
  const [inlineContactColor, setInlineContactColor] = useState("#D97706");
  const [isSavingInlineContact, setIsSavingInlineContact] = useState(false);
  const [showInlineNewGroup, setShowInlineNewGroup] = useState(false);
  const [inlineGroupName, setInlineGroupName] = useState("");
  const [exportProgress, setExportProgress] =
    useState<ClassicExportProgressState | null>(null);
  const exportCancelRef = useRef(false);
  const [showSlidePicker, setShowSlidePicker] = useState(false);
  const [targetSlides, setTargetSlides] = useState<number>(20);
  const [autoSplitEnabled, setAutoSplitEnabled] = useState<boolean>(true);
  const [carryOverMode, setCarryOverMode] =
    useState<ClassicAutoSplitCarryOver>("repeat_last");
  const [isMovingOverflow, setIsMovingOverflow] = useState(false);
  const [isUploadingMultiImages, setIsUploadingMultiImages] = useState(false);
  const [quickScriptText, setQuickScriptText] = useState("");
  const [quickScriptSkin, setQuickScriptSkin] = useState("whatsapp");
  const [outlineItems, setOutlineItems] = useState<ClassicOutlineItem[]>([]);
  const [savingOutline, setSavingOutline] = useState(false);
  const outlineSaveTimerRef = useRef<number | null>(null);
  const [showCastImportModal, setShowCastImportModal] = useState(false);
  const [showBackupModal, setShowBackupModal] = useState(false);
  const [downloadingBackup, setDownloadingBackup] = useState(false);
  const aiPartnerHostRef = useRef<HTMLDivElement | null>(null);
  const [pendingNarrationCursor, setPendingNarrationCursor] = useState<
    number | null
  >(null);
  const [characters, setCharacters] = useState<ClassicCastMember[]>([]);

  const [history, setHistory] = useState(() =>
    createClassicUndoHistory<ClassicPanelRecord[]>([], 25),
  );
  const panels = history.present;
  const [selectedIdx, setSelectedIdx] = useState(0);
  const [showQcCarousel, setShowQcCarousel] = useState(false);
  const [qcIdx, setQcIdx] = useState(0);
  const [qcImages,setQcImages]=useState<string[]>([]);
  const [qcRendering,setQcRendering]=useState(false);
  const [qcError,setQcError]=useState("");
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [renderingProgress, setRenderingProgress] = useState<string | null>(
    null,
  );
  const [chatFitScale, setChatFitScale] = useState(1);
  const [lastSavedAt, setLastSavedAt] = useState<string | null>(null);
  const [panelErrors, setPanelErrors] = useState<Record<string, string>>({});
  const [classicSettings, setClassicSettings] = useState<Record<string, any>>(
    {},
  );
  const [panelTemplates, setPanelTemplates] = useState<
    ClassicSeriesPanelTemplate[]
  >([]);
  const [templateNameInput, setTemplateNameInput] = useState("");
  const [seriesTemplatesReady,setSeriesTemplatesReady]=useState(false);
  const [legacyScriptRaw, setLegacyScriptRaw] = useState<unknown>(null);
  const [seriesTitle, setSeriesTitle] = useState("AU Classic");

  // Speaker & Quick Bubble Composer
  const [activeSpeakerKey, setActiveSpeakerKey] = useState<string>("me");
  const [msgText, setMsgText] = useState("");
  const [msgKind, setMsgKind] = useState<ClassicChatBubbleKind>("text");
  const [msgTime, setMsgTime] = useState("21:15");
  const [msgBubbleColor, setMsgBubbleColor] = useState<
    "auto" | "blue" | "green" | "gray"
  >("auto");
  const [voiceDur, setVoiceDur] = useState("0:14");
  const [replyTargetIdx, setReplyTargetIdx] = useState<number | null>(null);
  const [editingMsgIdx, setEditingMsgIdx] = useState<number | null>(null);
  const [msgPhotos, setMsgPhotos] = useState<string[]>([]);
  const [isUploadingPhoto, setIsUploadingPhoto] = useState(false);
  const [storyReplyEnabled, setStoryReplyEnabled] = useState(false);
  const [storyReplyPlatform, setStoryReplyPlatform] = useState<
    "ig_story" | "wa_status"
  >("ig_story");
  const [storyReplyAuthor, setStoryReplyAuthor] = useState("");
  const [storyReplyCaption, setStoryReplyCaption] = useState("");
  const [storyReplyImageUrl, setStoryReplyImageUrl] = useState("");
  const [storyReplyBgPreset, setStoryReplyBgPreset] =
    useState<ClassicStoryBgPresetId>("senja");
  const [isUploadingStoryReplyImg, setIsUploadingStoryReplyImg] =
    useState(false);

  // Modals / Drawers
  const [showCastModal, setShowCastModal] = useState(false);
  const [castFormKey, setCastFormKey] = useState<string | null>(null);
  const [castName, setCastName] = useState("");
  const [castHandle, setCastHandle] = useState("");
  const [castColor, setCastColor] = useState("#D97706");
  const [castAvatarUrl, setCastAvatarUrl] = useState("");
  const [castVerified, setCastVerified] = useState<
    "none" | "blue" | "gold" | "grey"
  >("blue");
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
  const [recoveryDraft, setRecoveryDraft] = useState<LocalClassicDraft | null>(
    null,
  );
  const [showSlides, setShowSlides] = useState(false);
  const [showSettings, setShowSettings] = useState(false);
  const [showMessages, setShowMessages] = useState(false);
  const [insertMsgAt, setInsertMsgAt] = useState<number | null>(null);
  const [msgStatus, setMsgStatus] = useState<
    "sending" | "sent" | "delivered" | "read"
  >("read");
  const previewRef = useRef<HTMLElement | null>(null);
  const composerRef = useRef<HTMLFormElement | null>(null);
  const toolsMenuRef = useRef<HTMLDetailsElement | null>(null);
  const closeToolsMenu = () => {
    if (toolsMenuRef.current) toolsMenuRef.current.open = false;
  };
  useEffect(() => {
    if (!showQcCarousel) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "ArrowLeft") setQcIdx((i) => Math.max(0, i - 1));
      else if (e.key === "ArrowRight") setQcIdx((i) => Math.min(panels.length - 1, i + 1));
      else if (e.key === "Escape") setShowQcCarousel(false);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [showQcCarousel, panels.length]);
  useEffect(() => {
    const anyModal =
      Boolean(confirmDelete) ||
      showOutlineDrawer ||
      showCastModal ||
      showSlides ||
      showSettings ||
      showMessages;
    if (!anyModal) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key !== "Escape") return;
      if (confirmDelete) setConfirmDelete(null);
      else if (showCastModal) setShowCastModal(false);
      else if (showOutlineDrawer) setShowOutlineDrawer(false);
      else if (showMessages) setShowMessages(false);
      else if (showSettings) setShowSettings(false);
      else if (showSlides) setShowSlides(false);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [
    confirmDelete,
    showOutlineDrawer,
    showCastModal,
    showSlides,
    showSettings,
    showMessages,
  ]);
  const [canvasScale, setCanvasScale] = useState(0.7);
  const latestPanelsRef = useRef<ClassicPanelRecord[]>([]);
  const syncedDraftRef = useRef("");
  const studioIdentity = `${user?.id || 0}:${episodeId}`;
  const studioIdentityRef = useRef(studioIdentity);
  studioIdentityRef.current = studioIdentity;
  useEffect(() => {
    studioIdentityRef.current = studioIdentity;
    return () => { if (studioIdentityRef.current === studioIdentity) studioIdentityRef.current = ""; };
  }, [studioIdentity]);
  const importedPlaygroundRef = useRef<string | null>(null);
  const episodeStorage = useMemo(
    () => ({
      getItem: (k: string) =>
        window.localStorage.getItem(
          k + "_user_" + (user?.id || 0) + "_ep_" + episodeId,
        ),
      setItem: (k: string, v: string) =>
        window.localStorage.setItem(
          k + "_user_" + (user?.id || 0) + "_ep_" + episodeId,
          v,
        ),
      removeItem: (k: string) =>
        window.localStorage.removeItem(
          k + "_user_" + (user?.id || 0) + "_ep_" + episodeId,
        ),
    }),
    [user?.id, episodeId],
  );
  const draftFingerprint = (
    list: ClassicPanelRecord[],
    ratio = aspectRatio,
    watermark = watermarkText,
    waWp = defaultWaWallpaperUrl,
    emojiStyle = defaultEmojiStyle,
  ) =>
    classicDraftContent(list) +
    ":" +
    ratio +
    ":" +
    watermark +
    ":" +
    waWp +
    ":" +
    emojiStyle;
  const persistCheckpoint = (list: ClassicPanelRecord[]) => {
    latestPanelsRef.current = list;
    saveLocalClassicDraft(
      {
        version: 2,
        title: episodeTitle,
        aspectRatio,
        watermarkText,
        characters: characters as any[],
        panels: list as any[],
        updatedAt: new Date().toISOString(),
      },
      episodeStorage,
    );
  };
  useEffect(() => {
    latestPanelsRef.current = panels;
  }, [panels]);
  useEffect(() => {
    const element = previewRef.current;
    if (!element) return;
    const observer = new ResizeObserver((entries) => {
      const width = entries[0]?.contentRect.width || 360;
      setCanvasScale(Math.min(0.9, Math.max(0.3, (width - 32) / 540)));
    });
    observer.observe(element);
    return () => observer.disconnect();
  }, [loading]);
  useEffect(() => {
    setEditingMsgIdx(null);
    setReplyTargetIdx(null);
    setInsertMsgAt(null);
    setMsgText("");
    setMsgPhotos([]);
    setStoryReplyEnabled(false);
    setStoryReplyCaption("");
    setStoryReplyImageUrl("");
  }, [selectedIdx]);

  // Hidden 1:1 capture target used during render-upload batch
  const [captureTarget, setCaptureTarget] = useState<ClassicPanelRecord | null>(
    null,
  );
  const captureNodeRef = useRef<HTMLDivElement | null>(null);
  const knownServerUidsRef = useRef<Set<string>>(new Set());

  const selectedPanel = panels[selectedIdx] ?? panels[0] ?? null;
  const skinOptions = selectedPanel
    ? classicSkinOptions(selectedPanel.mode, skinCatalog)
    : [];

  const commitPanels = useCallback(
    (next: ClassicPanelRecord[], ratio: ClassicAspectRatio = aspectRatio) => {
      const normalized = lockClassicRatio(next, ratio).map((p, idx) => ({
        ...p,
        sort_order: idx + 1,
        position: idx + 1,
      }));
      latestPanelsRef.current = normalized;
      setHistory((prev) => prev.push(normalized));
    },
    [aspectRatio],
  );

  // Require authenticated author session before initializing Classic Studio
  useEffect(() => {
    if (isInitialized && !user) {
      const query = searchParams.toString();
      const nextUrl = `/author/episodes/${episodeId}/classic-studio${query ? "?" + query : ""}`;
      router.replace(`/login?next=${encodeURIComponent(nextUrl)}`);
    }
  }, [isInitialized, user, episodeId, searchParams, router]);

  // Load studio session from Go backend
  useEffect(() => {
    if (!episodeId || !isInitialized || !user) return;
    let cancelled = false;
    (async () => {
      setLoading(true);
      setRecoveryDraft(null);
      importedPlaygroundRef.current = null;
      const session = await fetchClassicStudioSession(episodeId);
      const epRes = await apiGet<any>(`author/episodes/${episodeId}`, undefined, {
        forceRefresh: true,
      });
      if (cancelled) return;

      const ep = epRes.data?.episode ?? epRes.data;
      if (ep?.title) setEpisodeTitle(String(ep.title));
      if (ep?.episode_number !== undefined && ep?.episode_number !== null) {
        setEpisodeNumber(ep.episode_number);
      }
      if (ep?.synopsis || ep?.description || ep?.series?.synopsis) {
        setEpisodeSynopsis(
          String(ep.synopsis || ep.description || ep.series?.synopsis || ""),
        );
      }
      if (ep?.series_slug || ep?.series?.slug) {
        setSeriesSlug(String(ep.series_slug || ep.series.slug));
      }
      if (ep?.series_title || ep?.series?.title) {
        setSeriesTitle(String(ep.series_title || ep.series.title));
      }
      if (ep?.au_script) {
        setLegacyScriptRaw(ep.au_script);
      }

      let sharedTemplates:ClassicSeriesPanelTemplate[]|null=null;
      const templateSeriesId=Number(session?.seriesId||ep?.series_id||seriesIdParam||0);
      if(templateSeriesId){const templateResponse=await loadClassicSeriesTemplates(templateSeriesId);if(templateResponse.success){sharedTemplates=extractSeriesTemplatesFromSettings({panel_templates:templateResponse.data?.templates||[]});setSeriesTemplatesReady(true);}else setSeriesTemplatesReady(false);}
      if(cancelled)return;
      const localSaved = loadLocalClassicDraft(episodeStorage);
      const pendingPlayground = loadLocalClassicDraft();
      const playground = session?.seriesId && pendingPlayground &&
        playgroundTargetsEpisode(pendingPlayground, user.id, session.seriesId, episodeId)
        ? pendingPlayground
        : null;
      if (playground) importedPlaygroundRef.current = playground.updatedAt;
      if (session) {
        if (session.seriesId) setSeriesId(session.seriesId);
        setAspectRatio(session.aspectRatio);
        setWatermarkText(session.watermarkText);
        setIsAuthorPro(Boolean(session.isAuthorPro));
        if (session.classicSettings) {
          setClassicSettings(session.classicSettings);
          if (typeof session.classicSettings.default_wa_wallpaper_url === "string") {
            setDefaultWaWallpaperUrl(session.classicSettings.default_wa_wallpaper_url);
          }
          if (typeof session.classicSettings.emoji_style === "string") {
            setDefaultEmojiStyle(
              normalizeClassicEmojiStyle(session.classicSettings.emoji_style),
            );
          }
          if (typeof session.classicSettings.target_slides === "number") {
            setTargetSlides(
              Math.max(5, Math.min(100, session.classicSettings.target_slides)),
            );
          }
          if (typeof session.classicSettings.auto_split_enabled === "boolean") {
            setAutoSplitEnabled(session.classicSettings.auto_split_enabled);
          }
          if (
            session.classicSettings.auto_split_carry_over === "repeat_last" ||
            session.classicSettings.auto_split_carry_over === "divider" ||
            session.classicSettings.auto_split_carry_over === "none"
          ) {
            setCarryOverMode(session.classicSettings.auto_split_carry_over);
          }
          setPanelTemplates(
            sharedTemplates?.length?sharedTemplates:extractSeriesTemplatesFromSettings(session.classicSettings),
          );
          setOutlineItems(
            normalizeOutlineItems(session.classicSettings.outline_items),
          );
        }
        if (session.characters.length > 0) {
          setCharacters(session.characters);
          setActiveSpeakerKey(session.characters[0].char_key);
        }
        if (session.panels.length > 0) {
          knownServerUidsRef.current = new Set(
            session.panels
              .map((p) => p.panel_uid)
              .filter((u): u is string => Boolean(u)),
          );
          setHistory(createClassicUndoHistory(session.panels, 25));
          latestPanelsRef.current = session.panels;
          syncedDraftRef.current = draftFingerprint(
            session.panels,
            session.aspectRatio,
            session.watermarkText,
            typeof session.classicSettings?.default_wa_wallpaper_url === "string"
              ? session.classicSettings.default_wa_wallpaper_url
              : "",
            normalizeClassicEmojiStyle(session.classicSettings?.emoji_style),
          );
          const local = localSaved;
          if (
            local &&
            local.panels.length &&
            draftFingerprint(
              local.panels as unknown as ClassicPanelRecord[],
              local.aspectRatio,
              local.watermarkText,
            ) !== syncedDraftRef.current
          )
            setRecoveryDraft(local);
          const allRendered = session.panels.every(
            (p) => findDirtyPanels([p]).length === 0,
          );
          setLastSavedAt(allRendered ? "Tersimpan & sinkron" : null);
          setLoading(false);
          return;
        }
      }

      if (playground?.panels.length && !localSaved?.panels.length) {
        const imported = buildCloudSyncPlan(playground).panelPayloads.map((panel, index) => ({
          ...panel,
          position: index + 1,
          aspect_ratio: playground.aspectRatio,
          needs_rerender: true,
          doc_json: { ...panel.doc_json, watermarkText: playground.watermarkText },
        })) as ClassicPanelRecord[];
        setAspectRatio(playground.aspectRatio);
        setWatermarkText(playground.watermarkText);
        setHistory(createClassicUndoHistory(imported, 25));
        latestPanelsRef.current = imported;
        setLoading(false);
        toast.info("Draf Playground dibuka. Tekan Simpan & Render untuk menyimpannya ke akun.");
        return;
      }

      // Legacy fallback: migrate old au_script blocks cleanly into editable chat slides
      const sId = Number(ep?.series_id || seriesIdParam || 0);
      let loadedCast: ClassicCastMember[] = session?.characters || [];
      if (loadedCast.length === 0 && sId) {
        setSeriesId(sId);
        const sRes = await apiGet<any>(`author/series/${sId}`, undefined, {
          forceRefresh: true,
        });
        const rawChars = parseJsonSafe<any[]>(
          sRes.data?.series?.characters ?? sRes.data?.characters,
          [],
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
        if (localSaved && localSaved.panels.length > 0) {
          setHistory(
            createClassicUndoHistory(
              localSaved.panels as unknown as ClassicPanelRecord[],
              25,
            ),
          );
          setAspectRatio(localSaved.aspectRatio);
          setWatermarkText(localSaved.watermarkText);
          if (localSaved.characters.length)
            setCharacters(localSaved.characters as ClassicCastMember[]);
          toast.info("Draf lokal studio sebelumnya dipulihkan.");
        } else {
          const starter = makeStarterPanel(
            loadedCast,
            session?.aspectRatio || "4:5",
            session?.watermarkText || CLASSIC_DEFAULT_WATERMARK,
            false,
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

  // Keep unsynced work account-scoped and never overwrite a recovery candidate.
  useEffect(() => {
    if (
      loading ||
      recoveryDraft ||
      saving ||
      !episodeId ||
      !panels.length ||
      draftFingerprint(panels) === syncedDraftRef.current
    )
      return;
    const timer = window.setTimeout(() => persistCheckpoint(panels), 400);
    return () => window.clearTimeout(timer);
  }, [
    loading,
    recoveryDraft,
    saving,
    episodeId,
    panels,
    aspectRatio,
    watermarkText,
    characters,
    episodeTitle,
    episodeStorage,
  ]);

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
        : p,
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
    if (!clean && msgKind === "text" && msgPhotos.length === 0) {
      toast.error("Tulis dialog atau lampirkan foto.");
      return;
    }

    const existingMsgs = Array.isArray(selectedPanel.doc_json.messages)
      ? selectedPanel.doc_json.messages
      : [];
    if (editingMsgIdx === null && existingMsgs.length >= 40) {
      toast.error(
        "Maksimal 40 bubble per slide. Gunakan 'Pindah ke Slide Baru'.",
      );
      return;
    }

    const isMe = activeSpeakerKey === "me";
    const speakerChar = characters.find((c) => c.char_key === activeSpeakerKey);
    const replySrc =
      replyTargetIdx !== null ? existingMsgs[replyTargetIdx] : undefined;

    const existingTarget =
      editingMsgIdx !== null ? existingMsgs[editingMsgIdx] : undefined;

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
      status: msgStatus,
      reaction: existingTarget?.reaction,
      photos: msgPhotos.length > 0 ? msgPhotos : undefined,
      voiceDuration: msgKind === "voice" ? voiceDur : undefined,
      replyToSender: replySrc
        ? replySrc.isMe
          ? "Kamu"
          : replySrc.sender
        : existingTarget?.replyToSender,
      replyToText: replySrc ? replySrc.text : existingTarget?.replyToText,
      storyReply: storyReplyEnabled
        ? {
            platform: storyReplyPlatform,
            authorName:
              storyReplyAuthor.trim() ||
              characters[0]?.display_name ||
              "Karakter",
            caption: storyReplyCaption.trim() || undefined,
            imageUrl: storyReplyImageUrl.trim() || undefined,
            bgPreset: storyReplyBgPreset,
          }
        : undefined,
    };

    const nextMessages =
      editingMsgIdx !== null
        ? existingMsgs.map((item, i) => (i === editingMsgIdx ? newMsg : item))
        : insertMsgAt !== null
          ? [
              ...existingMsgs.slice(0, insertMsgAt),
              newMsg,
              ...existingMsgs.slice(insertMsgAt),
            ]
          : [...existingMsgs, newMsg];

    const updatedDoc = {
      ...selectedPanel.doc_json,
      contactId:
        !isMe && speakerChar
          ? speakerChar.char_key
          : selectedPanel.doc_json.contactId,
      messages: nextMessages,
    };

    if (
      autoSplitEnabled &&
      editingMsgIdx === null &&
      selectedPanel.mode === "chat"
    ) {
      const candidatePanel: ClassicPanelRecord = {
        ...selectedPanel,
        needs_rerender: true,
        doc_json: updatedDoc,
      };
      const splitPanels = autoSplitChatPanel(candidatePanel, {
        carryOverMode,
      });
      if (splitPanels.length > 1) {
        const nextList = [...panels];
        nextList.splice(selectedIdx, 1, ...splitPanels);
        commitPanels(nextList);
        setSelectedIdx(selectedIdx + splitPanels.length - 1);
        toast.info(
          `Chat melebihi 1 slide, otomatis dilanjutkan ke Slide #${selectedIdx + splitPanels.length}.`,
        );
      } else {
        patchSelectedDoc({
          contactId: updatedDoc.contactId,
          messages: nextMessages,
        });
      }
    } else {
      patchSelectedDoc({
        contactId: updatedDoc.contactId,
        messages: nextMessages,
      });
    }

    setMsgText("");
    setMsgPhotos([]);
    setReplyTargetIdx(null);
    setEditingMsgIdx(null);
    setInsertMsgAt(null);
    setMsgBubbleColor("auto");
    setStoryReplyEnabled(false);
    setStoryReplyCaption("");
    setStoryReplyImageUrl("");
    if (msgKind !== "text") setMsgKind("text");
  };

  const handleUploadStoryReplyImage = async (file?: File) => {
    if (!file) return;
    setIsUploadingStoryReplyImg(true);
    try {
      const res = await apiUploadMedia(file, "page");
      const uploaded =
        res.data?.path || res.data?.public_url || res.data?.url || "";
      if (res.success && uploaded) {
        setStoryReplyImageUrl(uploaded);
        toast.success(tr("Story reply photo attached.", "Foto story terpasang."));
      } else {
        toast.error(
          res.message ||
            tr("Failed to upload story photo.", "Gagal mengunggah foto story."),
        );
      }
    } finally {
      setIsUploadingStoryReplyImg(false);
    }
  };

  const handleStartEditMessage = (mIdx: number) => {
    if (!selectedPanel) return;
    const msg = (selectedPanel.doc_json.messages || [])[mIdx];
    if (!msg) return;
    setShowMessages(false);
    setEditingMsgIdx(mIdx);
    setMsgStatus(msg.status || "read");
    setInsertMsgAt(null);
    requestAnimationFrame(() =>
      composerRef.current?.querySelector("textarea")?.focus(),
    );
    setActiveSpeakerKey(
      msg.isMe ? "me" : msg.senderId || characters[0]?.char_key || "me",
    );
    setMsgKind(msg.kind || "text");
    setMsgText(msg.text || "");
    setMsgTime(msg.time || "21:15");
    setMsgBubbleColor(msg.bubbleColor || "auto");
    setVoiceDur(msg.voiceDuration || "0:14");
    setMsgPhotos(Array.isArray(msg.photos) ? msg.photos : []);
    setReplyTargetIdx(null);
    if (msg.storyReply) {
      setStoryReplyEnabled(true);
      setStoryReplyPlatform(msg.storyReply.platform);
      setStoryReplyAuthor(msg.storyReply.authorName || "");
      setStoryReplyCaption(msg.storyReply.caption || "");
      setStoryReplyImageUrl(msg.storyReply.imageUrl || "");
      setStoryReplyBgPreset(
        (msg.storyReply.bgPreset as ClassicStoryBgPresetId) || "senja",
      );
    } else {
      setStoryReplyEnabled(false);
      setStoryReplyCaption("");
      setStoryReplyImageUrl("");
    }
  };

  const handleMoveMessage = (mIdx: number, delta: -1 | 1) => {
    if (!selectedPanel) return;
    const msgs = [...(selectedPanel.doc_json.messages || [])];
    const target = mIdx + delta;
    if (target < 0 || target >= msgs.length) return;
    const [moved] = msgs.splice(mIdx, 1);
    msgs.splice(target, 0, moved);
    patchSelectedDoc({ messages: msgs });
    if (editingMsgIdx === mIdx) setEditingMsgIdx(target);
    else if (editingMsgIdx === target) setEditingMsgIdx(mIdx);
    if (replyTargetIdx === mIdx) setReplyTargetIdx(target);
    else if (replyTargetIdx === target) setReplyTargetIdx(mIdx);
  };

  const handleCancelEditMessage = () => {
    setEditingMsgIdx(null);
    setMsgText("");
    setMsgPhotos([]);
    setMsgBubbleColor("auto");
    setMsgKind("text");
    setStoryReplyEnabled(false);
    setStoryReplyCaption("");
    setStoryReplyImageUrl("");
  };

  const handleSplitSlideAt = (splitIndex: number) => {
    if (!selectedPanel) return;
    const { currentUpdated, nextSlide } = splitMessagesToNewSlide(
      selectedPanel,
      splitIndex,
      { carryLastContext: carrySplitContext },
    );
    const next = [...panels];
    next[selectedIdx] = currentUpdated;
    next.splice(selectedIdx + 1, 0, nextSlide);
    commitPanels(next);
    setSelectedIdx(selectedIdx + 1);
    toast.success(
      "Slide dipotong ke part berikutnya (gaya & karakter terbawa).",
    );
  };

  const handleDuplicateSlide = (idx: number) => {
    const src = panels[idx];
    if (!src) return;
    const copy = duplicateClassicPanel(src);
    const next = [...panels];
    next.splice(idx + 1, 0, copy);
    commitPanels(next);
    setSelectedIdx(idx + 1);
    toast.success(
      tr(`Slide #${idx + 1} duplicated.`, `Slide #${idx + 1} diduplikasi.`),
    );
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
      | ClassicFase6Mode = "chat",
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
          panels.length + 1,
        )
      : mode === "post"
        ? createStarterPostPanel(
            characters,
            "twitter",
            aspectRatio,
            watermarkText,
          )
        : mode === "narration"
          ? createStarterNarrationPanel("paper", aspectRatio, watermarkText)
          : mode === "lockscreen"
            ? createStarterLockscreenPanel(
                characters,
                aspectRatio,
                watermarkText,
              )
            : mode === "call"
              ? createStarterCallPanel(
                  characters,
                  "ios_audio",
                  aspectRatio,
                  watermarkText,
                )
              : mode === "cover"
                ? createStarterCoverPanel(
                    "PART 01",
                    episodeTitle,
                    aspectRatio,
                    watermarkText,
                  )
                : mode === "image"
                  ? createStarterImagePanel("", aspectRatio, watermarkText)
                  : makeStarterPanel(characters, aspectRatio, watermarkText);
    if (base) {
      const cloned = buildSettingsClonePatch(base);
      nextSlide.theme = cloned.theme;
      nextSlide.aspect_ratio = aspectRatio;
      nextSlide.doc_json = {
        ...nextSlide.doc_json,
        contactId: base.doc_json.contactId || nextSlide.doc_json.contactId,
        statusBar: {
          ...cloned.statusBar,
          time: advanceClassicClock(cloned.statusBar.time),
        },
        watermarkText: cloned.watermarkText,
        ...(mode === "chat"
          ? {
              isGroup: base.doc_json.isGroup,
              groupName: base.doc_json.groupName,
              participantNameOverrides: base.doc_json.participantNameOverrides,
              wallpaperUrl: base.doc_json.wallpaperUrl,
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
      toast.info(
        "Pilih slide ke-2 atau seterusnya untuk menyalin setting dari slide sebelumnya.",
      );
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
        contactId: prev.doc_json.contactId,
        isGroup: prev.doc_json.isGroup,
        groupName: prev.doc_json.groupName,
        participantNameOverrides: prev.doc_json.participantNameOverrides,
        wallpaperUrl: prev.doc_json.wallpaperUrl,
      },
    });
    toast.success(
      "Setting skin, rasio & status bar disalin dari slide sebelumnya.",
    );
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
      handle: (
        castHandle.trim() || castName.trim().toLowerCase().replace(/\s+/g, "_")
      ).replace(/^@/, ""),
      avatar_color: castColor,
      avatar_url: castAvatarUrl,
      verified_tier: castVerified,
      role_color: castColor,
    };

    if (seriesId) {
      if (castFormKey) {
        const res = await updateClassicCastCharacter(
          seriesId,
          key,
          entry,
          characters.length,
        );
        if (!res.success) {
          toast.error(res.message || "Gagal memperbarui karakter.");
          return;
        }
      } else {
        const res = await upsertClassicCastCharacter(
          seriesId,
          entry,
          characters.length,
        );
        if (!res.success) {
          toast.error(res.message || "Gagal menambah karakter.");
          return;
        }
      }
    }

    setCharacters((prev) =>
      castFormKey
        ? prev.map((c) => (c.char_key === key ? entry : c))
        : [...prev, entry],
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
      const deleted = await deleteClassicCastCharacter(seriesId, charKey);
      if (!deleted.success) {
        toast.error(deleted.message || "Karakter belum dihapus.");
        return;
      }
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
      const uploaded =
        res.data?.path || res.data?.public_url || res.data?.url || "";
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
      const uploaded =
        res.data?.path || res.data?.public_url || res.data?.url || "";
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
    setRenderingProgress(
      tr(
        `Preparing PNG Slide #${selectedIdx + 1}...`,
        `Menyiapkan PNG Slide #${selectedIdx + 1}...`,
      ),
    );
    try {
      setCaptureTarget(selectedPanel);
      await new Promise<void>((resolve) =>
        requestAnimationFrame(() => requestAnimationFrame(() => resolve())),
      );
      if (!captureNodeRef.current) {
        toast.error(tr("Preview canvas is not ready.", "Canvas pratinjau belum siap."));
        return;
      }
      const shot = await captureClassicSlideNode(
        captureNodeRef.current,
        ((selectedPanel as any).aspect_ratio ||
          aspectRatio ||
          "4:5") as ClassicAspectRatio,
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
      a.download = buildClassicExportFilename({
        slideIndex: selectedIdx + 1,
        episodeNumber,
        episodeTitle,
        seriesTitle,
        ext,
      });
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      URL.revokeObjectURL(url);
      toast.success(
        tr(
          `Slide #${selectedIdx + 1} downloaded.`,
          `Slide #${selectedIdx + 1} berhasil diunduh!`,
        ),
      );
    } catch (err: any) {
      toast.error(
        err?.message ||
          tr("Failed to download slide image.", "Gagal mengunduh gambar slide."),
      );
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
    if(!selectedPanel||!seriesId)return;
    if(!seriesTemplatesReady){toast.error("Pustaka template seri belum dapat dimuat. Coba muat ulang sebelum menyimpan template.");return;}
    const label=templateNameInput.trim()||selectedPanel.skin;
    const settings=savePanelAsSeriesTemplate({panel_templates:panelTemplates},label,selectedPanel);
    const templates=extractSeriesTemplatesFromSettings(settings);
    const result=await saveClassicSeriesTemplates(seriesId,templates);
    if(!result.success){toast.error(result.message||"Template seri belum tersimpan.");return;}
    const check=await loadClassicSeriesTemplates(seriesId);
    if(!check.success){toast.error("Template belum terkonfirmasi. Coba muat ulang.");return;}
    setPanelTemplates(extractSeriesTemplatesFromSettings({panel_templates:check.data?.templates||[]}));setTemplateNameInput("");toast.success("Template tersimpan di pustaka seri dan dapat dipakai pada episode lain.");
  };

  const handleApplyTemplate = (tpl: ClassicSeriesPanelTemplate) => {
    const newPanel = {
      ...instantiatePanelFromTemplate(tpl, selectedIdx + 2),
      aspect_ratio: aspectRatio,
    };
    const next = [...panels];
    next.splice(selectedIdx + 1, 0, newPanel);
    commitPanels(next);
    setSelectedIdx(selectedIdx + 1);
    toast.success(`Template "${tpl.name}" ditambahkan ke slide.`);
  };

  const handleDeleteTemplate = async (templateId:string) => {
    if(!seriesId||!seriesTemplatesReady)return;
    const templates=panelTemplates.filter(t=>t.id!==templateId);
    const result=await saveClassicSeriesTemplates(seriesId,templates);
    if(!result.success){toast.error(result.message||"Template seri belum dihapus.");return;}
    setPanelTemplates(templates);
  };

  const handleConvertLegacyScript = () => {
    if (!legacyScriptRaw) {
      toast.info("Episode ini tidak memiliki naskah au_script lama.");
      return;
    }
    const converted = convertLegacyAuScriptToClassicPanels(
      legacyScriptRaw,
      characters,
      {
        watermarkText,
      },
    );
    if (converted.length === 0) {
      toast.error(
        "Format naskah au_script lama kosong atau tidak dapat dikonversi.",
      );
      return;
    }
    commitPanels(converted);
    setSelectedIdx(0);
    toast.success(
      `${converted.length} panel berhasil dikonversi dari naskah AU lama!`,
    );
  };

  const handleExportPromoPack = async () => {
    if (panels.length === 0 || saving) return;
    setSaving(true);
    try {
      const capturedSlides: Array<{
        index: number;
        mimeType: string;
        blob: Blob;
      }> = [];
      for (let i = 0; i < panels.length; i++) {
        const panel = panels[i];
        setRenderingProgress(
          `Menyiapkan Promo ZIP (${i + 1}/${panels.length})...`,
        );
        setCaptureTarget(panel);
        await new Promise<void>((resolve) =>
          requestAnimationFrame(() => requestAnimationFrame(() => resolve())),
        );
        if (!captureNodeRef.current) continue;
        const shot = await captureClassicSlideNode(
          captureNodeRef.current,
          ((panel as any).aspect_ratio || aspectRatio || "4:5") as any,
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
      toast.success(
        "Promo ZIP (lokal, 0 write ke R2) terunduh & caption disalin!",
      );
    } catch (err: any) {
      toast.error(err?.message || "Gagal membuat Promo ZIP.");
    } finally {
      setCaptureTarget(null);
      setRenderingProgress(null);
      setSaving(false);
    }
  };

  const resolvePovThemeAndAliases = () => {
    const pov = characters.find((c) => c.is_protagonist);
    const povTheme: "light" | "dark" =
      pov?.default_theme === "dark"
        ? "dark"
        : pov?.default_theme === "light"
          ? "light"
          : selectedPanel?.theme === "dark"
            ? "dark"
            : "light";
    const aliases = pov
      ? resolveContactAliasesForViewer(characters, pov.char_key)
      : {};
    return { pov, povTheme, aliases };
  };

  const buildPanelForModeAndSkin = (
    mode: string,
    skin: string,
    extraDoc?: Record<string, unknown>,
  ): ClassicPanelRecord => {
    const { povTheme, aliases } = resolvePovThemeAndAliases();
    const isFase6Mode =
      mode === "profile" ||
      mode === "story" ||
      mode === "story_notes" ||
      mode === "live" ||
      mode === "inbox" ||
      mode === "corpo";
    const starter = isFase6Mode
      ? createStarterFase6Panel(
          mode as ClassicFase6Mode,
          skin,
          characters,
          povTheme,
          watermarkText,
          panels.length + 1,
        )
      : mode === "dating"
        ? createStarterDatingPanel(
            skin,
            characters,
            aspectRatio,
            watermarkText,
            povTheme,
          )
        : mode === "search"
          ? createStarterSearchPanel(aspectRatio, watermarkText, povTheme)
          : mode === "post"
            ? createStarterPostPanel(characters, skin, aspectRatio, watermarkText)
            : mode === "narration"
              ? createStarterNarrationPanel(skin, aspectRatio, watermarkText)
              : mode === "lockscreen"
                ? createStarterLockscreenPanel(
                    characters,
                    aspectRatio,
                    watermarkText,
                  )
                : mode === "call"
                  ? createStarterCallPanel(
                      characters,
                      skin,
                      aspectRatio,
                      watermarkText,
                    )
                  : mode === "cover"
                    ? createStarterCoverPanel(
                        "PART 01",
                        episodeTitle,
                        aspectRatio,
                        watermarkText,
                      )
                    : mode === "image"
                      ? createStarterImagePanel("", aspectRatio, watermarkText)
                      : makeStarterPanel(characters, aspectRatio, watermarkText);
    const hideWm = isAuthorPro && selectedPanel?.doc_json.showWatermark === false;
    return {
      ...starter,
      mode: mode === "cover" ? "image" : mode,
      skin,
      theme: povTheme,
      aspect_ratio: aspectRatio,
      needs_rerender: true,
      doc_json: {
        ...starter.doc_json,
        ...(Object.keys(aliases).length > 0
          ? { participantNameOverrides: aliases }
          : {}),
        emojiStyle: defaultEmojiStyle,
        showWatermark: !hideWm,
        ...(extraDoc || {}),
      },
    };
  };

  const handleSelectQuickCard = (card: ClassicQuickSlideCard) => {
    const nextSlide = buildPanelForModeAndSkin(card.mode, card.skin, {
      ...(card.defaultHeaderStyle ? { headerStyle: card.defaultHeaderStyle } : {}),
      ...(card.defaultWallpaperPreset
        ? { wallpaperPreset: card.defaultWallpaperPreset }
        : {}),
    });
    const next = [...panels];
    const insertAt = panels.length === 0 ? 0 : selectedIdx + 1;
    next.splice(insertAt, 0, nextSlide);
    commitPanels(next);
    setSelectedIdx(insertAt);
    setActiveStudioTab("editor");
    toast.success(`Slide ${card.label} ditambahkan.`);
  };

  const handleSelectAnySkin = (mode: string, skin: string) => {
    const nextSlide = buildPanelForModeAndSkin(mode, skin);
    const next = [...panels];
    const insertAt = panels.length === 0 ? 0 : selectedIdx + 1;
    next.splice(insertAt, 0, nextSlide);
    commitPanels(next);
    setSelectedIdx(insertAt);
    setActiveStudioTab("editor");
    toast.success(`Slide baru (${skin}) ditambahkan.`);
  };

  const handleUploadMultiImageSlides = async (fileList: FileList) => {
    const files = Array.from(fileList);
    if (files.length === 0) return;
    setIsUploadingMultiImages(true);
    try {
      const created: ClassicPanelRecord[] = [];
      for (const file of files) {
        const res = await apiUploadMedia(file, "page");
        const uploaded =
          res.data?.path || res.data?.public_url || res.data?.url || "";
        if (res.success && uploaded) {
          const slide = createStarterImagePanel(
            uploaded,
            aspectRatio,
            watermarkText,
          );
          if (isAuthorPro && selectedPanel?.doc_json.showWatermark === false) {
            slide.doc_json.showWatermark = false;
          }
          created.push(slide);
        }
      }
      if (created.length === 0) {
        toast.error("Gagal mengunggah foto slide.");
        return;
      }
      const next = [...panels];
      const insertAt = panels.length === 0 ? 0 : selectedIdx + 1;
      next.splice(insertAt, 0, ...created);
      commitPanels(next);
      setSelectedIdx(insertAt);
      setActiveStudioTab("slides");
      toast.success(
        `${created.length} slide gambar ditambahkan sesuai urutan pilih.`,
      );
    } finally {
      setIsUploadingMultiImages(false);
    }
  };

  const handleAutoSplitNarration = (
    pages: string[],
    cursorPageIndex: number,
    cursorOffsetInPage: number,
  ) => {
    if (!selectedPanel || pages.length <= 1) return;
    const basePageNum = Number(selectedPanel.doc_json.pageNumber) || 1;
    const generated: ClassicPanelRecord[] = pages.map((pageText, pIdx) => ({
      ...(pIdx === 0 ? selectedPanel : {}),
      id: pIdx === 0 ? selectedPanel.id : undefined,
      panel_uid: pIdx === 0 ? selectedPanel.panel_uid : undefined,
      client_uid:
        pIdx === 0 ? selectedPanel.client_uid : makeClassicUid(`nar_${pIdx}`),
      sort_order: selectedPanel.sort_order + pIdx,
      mode: "narration",
      skin: selectedPanel.skin,
      theme: selectedPanel.theme,
      aspect_ratio: selectedPanel.aspect_ratio,
      needs_rerender: true,
      doc_json: {
        ...selectedPanel.doc_json,
        paragraphs: pageText,
        pageNumber: String(basePageNum + pIdx),
        sceneHeader:
          pIdx === 0
            ? selectedPanel.doc_json.sceneHeader
            : selectedPanel.doc_json.sceneHeader ||
              `HALAMAN ${basePageNum + pIdx}`,
      },
    }));
    const next = [...panels];
    next.splice(selectedIdx, 1, ...generated);
    commitPanels(next);
    setSelectedIdx(selectedIdx + cursorPageIndex);
    setPendingNarrationCursor(cursorOffsetInPage);
    toast.info(
      `Narasi melebihi 1 slide, otomatis dilanjutkan ke ${pages.length} slide.`,
    );
  };

  const handleInlineCreateContact = async (e: React.FormEvent) => {
    e.preventDefault();
    const cleanName = inlineContactName.trim();
    if (!cleanName || isSavingInlineContact) return;
    setIsSavingInlineContact(true);
    try {
      const charKey = makeClassicUid("c");
      const entry: ClassicCastMember = {
        char_key: charKey,
        display_name: cleanName,
        handle: cleanName.toLowerCase().replace(/[^a-z0-9_]+/g, "_"),
        avatar_color: inlineContactColor,
        role_color: inlineContactColor,
        avatar_url: "",
        verified_tier: "none",
      };
      if (seriesId) {
        const res = await upsertClassicCastCharacter(
          seriesId,
          entry,
          characters.length,
        );
        if (!res.success) {
          toast.error(
            res.message ||
              tr("Failed to add new contact.", "Gagal menambah kontak baru."),
          );
          return;
        }
      }
      setCharacters((prev) => [...prev, entry]);
      setActiveSpeakerKey(charKey);
      if (selectedPanel?.mode === "post") {
        patchSelectedDoc({ contactId: charKey });
      }
      setInlineContactName("");
      setShowInlineNewContact(false);
      toast.success(
        tr(
          `Contact "${cleanName}" added and selected.`,
          `Kontak "${cleanName}" ditambahkan dan dipilih.`,
        ),
      );
    } finally {
      setIsSavingInlineContact(false);
    }
  };

  const handleInlineCreateGroup = (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedPanel) return;
    const cleanGroup =
      inlineGroupName.trim() || tr("Group Chat", "Grup Chat");
    patchSelectedDoc({
      isGroup: true,
      groupName: cleanGroup,
    });
    setInlineGroupName("");
    setShowInlineNewGroup(false);
    toast.success(
      tr(
        `Group chat "${cleanGroup}" activated on this slide.`,
        `Grup chat "${cleanGroup}" aktif pada slide ini.`,
      ),
    );
  };

  const handleSyncAllChatsToPov = (
    povCharKey: string,
    primaryPartnerKey?: string,
  ): { changedCount: number; povName: string } => {
    const povChar = characters.find((c) => c.char_key === povCharKey);
    const povName = povChar?.display_name || "POV";
    const result = syncAllChatPanelsToPov(
      panels,
      characters,
      povCharKey,
      primaryPartnerKey,
    );
    if (result.changedCount > 0) {
      commitPanels(result.panels);
      toast.success(
        tr(
          `${result.changedCount} chat slide(s) synced to POV ${povName}.`,
          `${result.changedCount} slide chat disesuaikan ke POV ${povName}.`,
        ),
      );
    } else {
      toast.info(
        tr(
          `All chat slides already match POV ${povName}.`,
          `Semua slide chat sudah sesuai dengan POV ${povName}.`,
        ),
      );
    }
    return { changedCount: result.changedCount, povName };
  };

  const handleChangeEmojiStyle = (nextStyle: ClassicEmojiStyle) => {
    const normalized = normalizeClassicEmojiStyle(nextStyle);
    setDefaultEmojiStyle(normalized);
    setClassicSettings((prev) => ({
      ...prev,
      emoji_style: normalized,
    }));
    const updatedPanels = panels.map((p, idx) =>
      idx === selectedIdx || !p.doc_json.emojiStyle
        ? {
            ...p,
            needs_rerender: true,
            doc_json: {
              ...p.doc_json,
              ...(idx === selectedIdx ? { emojiStyle: normalized } : {}),
            },
          }
        : p,
    );
    commitPanels(updatedPanels);
  };

  const handleChangeDefaultWaWallpaper = (nextUrl: string) => {
    const trimmed = nextUrl.trim();
    setDefaultWaWallpaperUrl(trimmed);
    setClassicSettings((prev) => ({
      ...prev,
      default_wa_wallpaper_url: trimmed,
    }));
    const hasAffectedWa = panels.some(
      (p) =>
        p.mode === "chat" &&
        p.skin === "whatsapp" &&
        !p.doc_json.wallpaperUrl &&
        (!p.doc_json.wallpaperPreset ||
          p.doc_json.wallpaperPreset === "default_wa"),
    );
    if (hasAffectedWa) {
      const marked = panels.map((p) =>
        p.mode === "chat" &&
        p.skin === "whatsapp" &&
        !p.doc_json.wallpaperUrl &&
        (!p.doc_json.wallpaperPreset ||
          p.doc_json.wallpaperPreset === "default_wa")
          ? { ...p, needs_rerender: true }
          : p,
      );
      commitPanels(marked);
    }
  };

  const handleUploadDefaultWaWallpaper = async (
    file: File,
  ): Promise<string | null> => {
    const res = await apiUploadMedia(file, "page");
    const uploaded =
      res.data?.path || res.data?.public_url || res.data?.url || "";
    if (res.success && uploaded) {
      handleChangeDefaultWaWallpaper(uploaded);
      toast.success(
        tr(
          "Default WhatsApp wallpaper saved for this episode.",
          "Wallpaper bawaan WhatsApp dipasang untuk episode ini.",
        ),
      );
      return uploaded;
    }
    toast.error(
      res.message ||
        tr("Failed to upload wallpaper.", "Gagal mengunggah wallpaper."),
    );
    return null;
  };

  const handleSaveProfileCharacter = async (
    entry: ClassicCastMember,
    isNew: boolean,
  ) => {
    if (seriesId) {
      const res = isNew
        ? await upsertClassicCastCharacter(seriesId, entry, characters.length)
        : await updateClassicCastCharacter(
            seriesId,
            entry.char_key,
            entry,
            characters.length,
          );
      if (!res.success) {
        toast.error(res.message || "Gagal menyimpan profil tokoh.");
        return;
      }
    }
    const nextChars = isNew
      ? [...characters, entry]
      : characters.map((c) => (c.char_key === entry.char_key ? entry : c));
    const normalizedChars = entry.is_protagonist
      ? nextChars.map((c) => ({
          ...c,
          is_protagonist: c.char_key === entry.char_key,
        }))
      : nextChars;
    setCharacters(normalizedChars);

    const activePov = normalizedChars.find((c) => c.is_protagonist);
    if (activePov) {
      const aliases = resolveContactAliasesForViewer(
        normalizedChars,
        activePov.char_key,
      );
      if (Object.keys(aliases).length > 0 && panels.length > 0) {
        const synced = panels.map((p) =>
          p.mode === "chat"
            ? {
                ...p,
                needs_rerender: true,
                doc_json: {
                  ...p.doc_json,
                  participantNameOverrides: {
                    ...(p.doc_json.participantNameOverrides || {}),
                    ...aliases,
                  },
                },
              }
            : p,
        );
        commitPanels(synced);
      }
    }
    toast.success("Profil tokoh & POV tersimpan.");
  };

  const handleDeleteMultipleSlides = (indices: number[]) => {
    const idxSet = new Set(indices);
    const remaining = panels.filter((_, i) => !idxSet.has(i));
    if (remaining.length === 0) {
      toast.error("Minimal harus tersisa 1 slide di episode.");
      return;
    }
    commitPanels(remaining);
    setSelectedIdx(Math.min(selectedIdx, remaining.length - 1));
    toast.success(`${indices.length} slide dihapus.`);
  };

  const handleMoveOverflowSlides = async () => {
    if (isMovingOverflow || panels.length <= targetSlides) return;
    setIsMovingOverflow(true);
    try {
      const hasUnsaved = panels.some((p) => !p.panel_uid);
      if (hasUnsaved) {
        const ok = await syncClassicDraft(false, true);
        if (!ok) {
          toast.error("Simpan slide terlebih dahulu sebelum memindahkan kelebihan.");
          return;
        }
      }
      const res = await moveOverflowClassicPanels(episodeId, {
        from_position: targetSlides + 1,
      });
      if (!res.success || !res.data) {
        toast.error(res.message || "Gagal memindahkan slide kelebihan.");
        return;
      }
      const movedSet = new Set(res.data.moved_panel_uids || []);
      const kept = latestPanelsRef.current.filter(
        (p) => !p.panel_uid || !movedSet.has(p.panel_uid),
      );
      movedSet.forEach((uid) => knownServerUidsRef.current.delete(uid));
      commitPanels(kept);
      setSelectedIdx(Math.max(0, Math.min(selectedIdx, kept.length - 1)));
      toast.success(
        `${res.data.moved_count} slide dipindahkan ke "${res.data.target_episode_title}".`,
      );
    } finally {
      setIsMovingOverflow(false);
    }
  };

  const capturePanelByIndex = async (
    idx: number,
    overrideRatio?: ClassicAspectRatio,
  ) => {
    const target = panels[idx];
    if (!target) return null;
    const effectiveRatio =
      overrideRatio ||
      ((target.aspect_ratio || aspectRatio || "4:5") as ClassicAspectRatio);
    const capturePanel: ClassicPanelRecord =
      overrideRatio && target.aspect_ratio !== overrideRatio
        ? { ...target, aspect_ratio: overrideRatio }
        : target;
    setCaptureTarget(capturePanel);
    await new Promise<void>((resolve) =>
      requestAnimationFrame(() => requestAnimationFrame(() => resolve())),
    );
    if (!captureNodeRef.current) return null;
    return captureClassicSlideNode(captureNodeRef.current, effectiveRatio);
  };

  const convertBlobToMime = async (
    blob: Blob,
    targetMime: "image/png" | "image/jpeg",
  ): Promise<{ blob: Blob; width: number; height: number }> => {
    const imgUrl = URL.createObjectURL(blob);
    try {
      const img = await new Promise<HTMLImageElement>((resolve, reject) => {
        const el = new Image();
        el.onload = () => resolve(el);
        el.onerror = reject;
        el.src = imgUrl;
      });
      const canvas = document.createElement("canvas");
      canvas.width = img.naturalWidth || 1080;
      canvas.height = img.naturalHeight || 1350;
      const ctx = canvas.getContext("2d");
      if (!ctx) throw new Error("Canvas tidak tersedia.");
      if (targetMime === "image/jpeg") {
        ctx.fillStyle = "#FFFFFF";
        ctx.fillRect(0, 0, canvas.width, canvas.height);
      }
      ctx.drawImage(img, 0, 0);
      const out = await new Promise<Blob>((resolve, reject) => {
        canvas.toBlob(
          (b) => (b ? resolve(b) : reject(new Error("Konversi gambar gagal."))),
          targetMime,
          0.92,
        );
      });
      return { blob: out, width: canvas.width, height: canvas.height };
    } finally {
      URL.revokeObjectURL(imgUrl);
    }
  };

  const handleCopySlideImage = async (idx: number) => {
    if (saving || !panels[idx]) return;
    setSaving(true);
    setRenderingProgress(`Menyalin gambar Slide #${idx + 1}...`);
    try {
      const shot = await capturePanelByIndex(idx);
      if (!shot) {
        toast.error("Canvas slide belum siap.");
        return;
      }
      const pngData =
        shot.mimeType === "image/png"
          ? { blob: shot.blob, width: shot.width, height: shot.height }
          : await convertBlobToMime(shot.blob, "image/png");

      if (
        typeof ClipboardItem !== "undefined" &&
        navigator?.clipboard?.write
      ) {
        try {
          await navigator.clipboard.write([
            new ClipboardItem({ "image/png": pngData.blob }),
          ]);
          toast.success(`Slide #${idx + 1} disalin ke clipboard!`);
          return;
        } catch {
          // Fallback to download on Safari iOS or restricted clipboard
        }
      }
      const url = URL.createObjectURL(pngData.blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = `altverse-slide-${idx + 1}.png`;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      URL.revokeObjectURL(url);
      toast.info(`Browser membatasi clipboard, Slide #${idx + 1} diunduh sebagai PNG.`);
    } finally {
      setCaptureTarget(null);
      setRenderingProgress(null);
      setSaving(false);
    }
  };

  const handleCancelExport = () => {
    exportCancelRef.current = true;
  };

  const handleExportSelectedSlides = async (
    indices: number[],
    format: "png" | "zip" | "pdf",
    preset?: ClassicExportPresetId,
  ) => {
    if (saving || indices.length === 0) return;
    exportCancelRef.current = false;
    const presetMeta = preset ? CLASSIC_EXPORT_PRESETS[preset] : null;
    const targetRatio: ClassicAspectRatio | undefined = presetMeta?.aspectRatio;
    setSaving(true);
    setExportProgress({
      current: 0,
      total: indices.length,
      label: tr(
        `Generating image 1 / ${indices.length}...`,
        `Membuat gambar 1 / ${indices.length}...`,
      ),
    });
    try {
      if (format === "png" && indices.length === 1) {
        const idx = indices[0];
        const progressLabel = tr(
          `Generating image 1 / 1...`,
          `Membuat gambar 1 / 1...`,
        );
        setRenderingProgress(progressLabel);
        setExportProgress({ current: 1, total: 1, label: progressLabel });
        const shot = await capturePanelByIndex(idx, targetRatio);
        if (exportCancelRef.current) {
          toast.info(tr("Export cancelled.", "Ekspor dibatalkan."));
          return;
        }
        if (!shot) return;
        const url = URL.createObjectURL(shot.blob);
        const a = document.createElement("a");
        a.href = url;
        a.download = buildClassicExportFilename({
          slideIndex: idx + 1,
          episodeNumber,
          episodeTitle,
          seriesTitle,
          ext: shot.mimeType === "image/webp" ? "webp" : "png",
        });
        document.body.appendChild(a);
        a.click();
        document.body.removeChild(a);
        URL.revokeObjectURL(url);
        toast.success(
          tr(`Slide #${idx + 1} downloaded.`, `Slide #${idx + 1} diunduh.`),
        );
        return;
      }

      const captured: Array<{
        index: number;
        mimeType: string;
        blob: Blob;
        filename: string;
      }> = [];
      for (let i = 0; i < indices.length; i += 1) {
        if (exportCancelRef.current) {
          toast.info(tr("Export cancelled.", "Ekspor dibatalkan."));
          return;
        }
        const slideIdx = indices[i];
        const progressLabel = tr(
          `Generating image ${i + 1} / ${indices.length}...`,
          `Membuat gambar ${i + 1} / ${indices.length}...`,
        );
        setRenderingProgress(progressLabel);
        setExportProgress({
          current: i + 1,
          total: indices.length,
          label: progressLabel,
        });
        const shot = await capturePanelByIndex(slideIdx, targetRatio);
        if (exportCancelRef.current) {
          toast.info(tr("Export cancelled.", "Ekspor dibatalkan."));
          return;
        }
        if (shot) {
          const ext = shot.mimeType.includes("webp")
            ? "webp"
            : shot.mimeType.includes("jpeg") || shot.mimeType.includes("jpg")
              ? "jpg"
              : "png";
          captured.push({
            index: slideIdx + 1,
            mimeType: shot.mimeType,
            blob: shot.blob,
            filename: buildClassicExportFilename({
              slideIndex: slideIdx + 1,
              episodeNumber,
              episodeTitle,
              seriesTitle,
              ext,
            }),
          });
        }
      }
      if (captured.length === 0) {
        toast.error(
          tr(
            "No slides were rendered.",
            "Tidak ada slide yang berhasil dirender.",
          ),
        );
        return;
      }

      if (format === "pdf") {
        const jpegPages: Array<{
          bytes: Uint8Array;
          width: number;
          height: number;
        }> = [];
        for (const item of captured) {
          if (exportCancelRef.current) {
            toast.info(tr("Export cancelled.", "Ekspor dibatalkan."));
            return;
          }
          const jpg = await convertBlobToMime(item.blob, "image/jpeg");
          const buf = await jpg.blob.arrayBuffer();
          jpegPages.push({
            bytes: new Uint8Array(buf),
            width: jpg.width,
            height: jpg.height,
          });
        }
        const pdfBytes = buildPdfBytesFromJpegs(jpegPages);
        const pdfBlob = new Blob([pdfBytes.buffer as ArrayBuffer], {
          type: "application/pdf",
        });
        const url = URL.createObjectURL(pdfBlob);
        const a = document.createElement("a");
        a.href = url;
        a.download = buildClassicExportFilename({
          slideIndex: 1,
          episodeNumber,
          episodeTitle,
          seriesTitle,
          ext: "pdf",
        }).replace(/^01 - /, "");
        document.body.appendChild(a);
        a.click();
        document.body.removeChild(a);
        URL.revokeObjectURL(url);
        toast.success(
          tr(
            `PDF (${captured.length} slides) downloaded.`,
            `PDF (${captured.length} slide) berhasil diunduh!`,
          ),
        );
        return;
      }

      const zipBlob = await buildPromoPackZip({
        seriesTitle,
        episodeTitle,
        episodeNumber,
        useCleanFilenames: true,
        watermarkText,
        slides: captured,
      });
      if (exportCancelRef.current) {
        toast.info(tr("Export cancelled.", "Ekspor dibatalkan."));
        return;
      }
      const url = URL.createObjectURL(zipBlob);
      const a = document.createElement("a");
      a.href = url;
      const presetSuffix = preset ? `-${preset}` : "";
      a.download = buildClassicExportFilename({
        slideIndex: 1,
        episodeNumber,
        episodeTitle: `${episodeTitle}${presetSuffix}`,
        seriesTitle,
        ext: "zip",
      }).replace(/^01 - /, "");
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      URL.revokeObjectURL(url);
      toast.success(
        tr(
          `ZIP (${captured.length} slides) downloaded.`,
          `ZIP (${captured.length} slide) berhasil diunduh!`,
        ),
      );
    } catch (err: any) {
      toast.error(
        err?.message || tr("Failed to export slides.", "Gagal mengekspor slide."),
      );
    } finally {
      setCaptureTarget(null);
      setRenderingProgress(null);
      setExportProgress(null);
      setSaving(false);
      exportCancelRef.current = false;
    }
  };

  const handleOutlineItemsChange = useCallback(
    (nextItems: ClassicOutlineItem[]) => {
      const normalized = normalizeOutlineItems(nextItems);
      setOutlineItems(normalized);
      setClassicSettings((prev) => ({
        ...prev,
        outline_items: normalized,
      }));
      if (!episodeId || loading) return;
      if (outlineSaveTimerRef.current) {
        window.clearTimeout(outlineSaveTimerRef.current);
      }
      outlineSaveTimerRef.current = window.setTimeout(() => {
        setSavingOutline(true);
        void saveClassicEpisodeSettings(episodeId, aspectRatio, {
          ...classicSettings,
          watermark_text: watermarkText,
          default_wa_wallpaper_url: defaultWaWallpaperUrl.trim(),
          emoji_style: defaultEmojiStyle,
          default_status_bar: selectedPanel?.doc_json.statusBar,
          default_skin: selectedPanel?.skin,
          theme: selectedPanel?.theme,
          target_slides: targetSlides,
          auto_split_enabled: autoSplitEnabled,
          auto_split_carry_over: carryOverMode,
          panel_templates: panelTemplates,
          outline_items: normalized,
        }).finally(() => {
          setSavingOutline(false);
        });
      }, 600);
    },
    [
      episodeId,
      loading,
      aspectRatio,
      classicSettings,
      watermarkText,
      defaultWaWallpaperUrl,
      defaultEmojiStyle,
      selectedPanel,
      targetSlides,
      autoSplitEnabled,
      carryOverMode,
      panelTemplates,
    ],
  );

  useEffect(() => {
    return () => {
      if (outlineSaveTimerRef.current) {
        window.clearTimeout(outlineSaveTimerRef.current);
      }
    };
  }, []);

  const handleApplyOutlineSkeleton = (skeletonText: string) => {
    if (!skeletonText.trim()) return;
    setQuickScriptText((prev) =>
      prev.trim() ? `${prev.trim()}\n\n---\n\n${skeletonText}` : skeletonText,
    );
    toast.success(
      tr(
        "Outline converted into Quick Script skeleton.",
        "Outline berhasil dijadikan kerangka di Tulis Cepat.",
      ),
    );
  };

  const handleDiscussOutlineWithAI = () => {
    const triggerBtn = aiPartnerHostRef.current?.querySelector("button");
    if (triggerBtn) {
      triggerBtn.click();
    }
  };

  const handleQuickDownloadBackup = async () => {
    if (!episodeId || downloadingBackup) return;
    setDownloadingBackup(true);
    try {
      const res = await fetchClassicEpisodeBackup(episodeId);
      if (!res.success || !res.data?.backup) {
        toast.error(
          res.message ||
            tr("Failed to download episode backup.", "Gagal mengunduh cadangan episode."),
        );
        return;
      }
      const filename = res.data.filename || `episode-${episodeId}.altverse.json`;
      triggerClassicBackupDownload(filename, res.data.backup);
      toast.success(
        tr(`Backup downloaded: ${filename}`, `Cadangan diunduh: ${filename}`),
      );
    } finally {
      setDownloadingBackup(false);
    }
  };

  const handleRestoredFromBackup = (result: ClassicRestoreResultData) => {
    if (result.characters.length > 0) {
      setCharacters(result.characters);
    }
    const restoredPanels = result.panels;
    knownServerUidsRef.current = new Set(
      restoredPanels
        .map((p) => p.panel_uid)
        .filter((u): u is string => Boolean(u)),
    );
    commitPanels(restoredPanels);
    syncedDraftRef.current = draftFingerprint(restoredPanels);
    setSelectedIdx((idx) =>
      restoredPanels.length > 0 ? Math.min(idx, restoredPanels.length - 1) : 0,
    );
    setLastSavedAt(
      tr("Restored from JSON backup", "Dipulihkan dari cadangan JSON"),
    );
    toast.success(
      tr(
        `Restored ${result.restored_panels_count} slide(s) and ${result.restored_characters_count} character(s).`,
        `Berhasil memulihkan ${result.restored_panels_count} slide dan ${result.restored_characters_count} tokoh.`,
      ),
    );
  };

  const handleGenerateQuickScript = () => {
    const generated = parseQuickScriptToPanels(quickScriptText, {
      cast: characters,
      aspectRatio,
      chatSkin: quickScriptSkin,
      carryOverMode,
      watermarkText,
      showWatermark: isAuthorPro
        ? selectedPanel?.doc_json.showWatermark !== false
        : true,
      defaultTheme: selectedPanel?.theme || "light",
    });
    if (generated.length === 0) {
      toast.error(
        "Tulis naskah dulu (contoh: Aru: kamu masih di kampus? atau paragraf narasi).",
      );
      return;
    }
    const next = [...panels, ...generated];
    commitPanels(next);
    setSelectedIdx(panels.length);
    setQuickScriptText("");
    setActiveStudioTab("slides");
    toast.success(`${generated.length} slide berhasil dibuat dari Tulis Cepat!`);
  };

  const handleUploadSlideWallpaper = async (file: File) => {
    const res = await apiUploadMedia(file, "page");
    const uploaded =
      res.data?.path || res.data?.public_url || res.data?.url || "";
    if (res.success && uploaded) {
      patchSelectedDoc({ wallpaperPreset: "custom", wallpaperUrl: uploaded });
      toast.success("Wallpaper foto terpasang.");
    } else {
      toast.error(res.message || "Gagal mengunggah wallpaper.");
    }
  };

  const syncClassicDraft = async (render = true, quiet = false): Promise<boolean> => {
    if (!episodeId || loading || saving || recoveryDraft) return false;
    if (!render && draftFingerprint(latestPanelsRef.current) === syncedDraftRef.current) return true;
    setSaving(true);
    setPanelErrors({});
    try {
      const confirmed = await saveClassicEpisode(
        latestPanelsRef.current,
        knownServerUidsRef.current,
        aspectRatio,
        {
          settings: () =>
            saveClassicEpisodeSettings(episodeId, aspectRatio, {
              ...classicSettings,
              watermark_text: watermarkText,
              default_wa_wallpaper_url: defaultWaWallpaperUrl.trim(),
              emoji_style: defaultEmojiStyle,
              default_status_bar: selectedPanel?.doc_json.statusBar,
              default_skin: selectedPanel?.skin,
              theme: selectedPanel?.theme,
              target_slides: targetSlides,
              auto_split_enabled: autoSplitEnabled,
              auto_split_carry_over: carryOverMode,
              panel_templates: panelTemplates,
              outline_items: outlineItems,
            }),
          save: (panel) => saveClassicPanelToServer(episodeId, panel),
          remove: deleteClassicPanelOnServer,
          reorder: (uids) => reorderClassicPanelsOnServer(episodeId, uids),
          checkpoint: (list) => {
            persistCheckpoint(list);
            setHistory((h) =>
              createClassicUndoHistory(list, 25, h.past, h.future),
            );
          },
          render: async (panel, index, total) => {
            setRenderingProgress("Merender slide " + (index + 1) + "/" + total);
            setCaptureTarget(panel);
            await new Promise<void>((resolve) =>
              requestAnimationFrame(() =>
                requestAnimationFrame(() => resolve()),
              ),
            );
            if (!captureNodeRef.current)
              throw new Error("Kanvas render belum tersedia.");
            return uploadRenderedPanelSlide(panel, captureNodeRef.current);
          },
          read: async () => {
            const session = await fetchClassicStudioSession(episodeId, {allowStaleFallback: false});
            if (session && (session.aspectRatio !== aspectRatio || session.watermarkText !== watermarkText))
              throw new Error("Pengaturan episode belum cocok saat dibuka kembali. Draf perangkat tetap tersedia.");
            return session?.panels || null;
          },
        },
        { render },
      );
      syncedDraftRef.current = draftFingerprint(confirmed);
      setHistory(createClassicUndoHistory(confirmed, 25));
      clearLocalClassicDraft(episodeStorage);
      if (importedPlaygroundRef.current && user) {
        const pending = loadLocalClassicDraft();
        if (pending && pending.updatedAt === importedPlaygroundRef.current &&
          playgroundTargetsEpisode(pending, user.id, seriesId, episodeId)) {
          clearLocalClassicDraft();
        }
        importedPlaygroundRef.current = null;
      }
      setLastSavedAt(
        new Date().toLocaleTimeString("id-ID", {
          hour: "2-digit",
          minute: "2-digit",
        }),
      );
      if (!quiet) toast.success(
        "Slide, urutan, dan hasil render sudah dikonfirmasi tersimpan.",
        { id: "classic-save-render", position: "bottom-right" },
      );
      return true;
    } catch (err) {
      const rawMessage=err instanceof Error?err.message:"";
      const baseMessage=/^(Pengaturan|Metadata|Slide yang|Urutan|Hasil simpan|Kanvas|Render slide)/.test(rawMessage)?rawMessage:friendlyModernError(err,"Gambar slide belum tersimpan. Pastikan semua foto sudah dimuat, lalu coba Simpan & Render lagi. Draf tetap aman.");
      const message = translateServerMessage(baseMessage, locale);
      setPanelErrors({ save: message });
      toast.error(message);
      return false;
    } finally {
      setCaptureTarget(null);
      setRenderingProgress(null);
      setSaving(false);
    }
  };

  const syncAndRenderDirtySlides = (): Promise<boolean> => syncClassicDraft();

  const reloadAfterAI = async (): Promise<boolean> => {
    const owner = studioIdentity;
    const before = draftFingerprint(latestPanelsRef.current);
    const beforeUids = new Set(latestPanelsRef.current.flatMap(panel => panel.panel_uid ? [panel.panel_uid] : []));
    const selectedUid = latestPanelsRef.current[selectedIdx]?.panel_uid;
    if (saving || recoveryDraft || before !== syncedDraftRef.current) return false;
    const session = await fetchClassicStudioSession(episodeId, {allowStaleFallback: false});
    if (studioIdentityRef.current !== owner || !session || draftFingerprint(latestPanelsRef.current) !== before) return false;
    latestPanelsRef.current = session.panels;
    knownServerUidsRef.current = new Set(session.panels.flatMap(panel => panel.panel_uid ? [panel.panel_uid] : []));
    syncedDraftRef.current = draftFingerprint(session.panels, session.aspectRatio, session.watermarkText);
    setHistory(createClassicUndoHistory(session.panels, 25)); setAspectRatio(session.aspectRatio); setWatermarkText(session.watermarkText);
    const firstNew = session.panels.findIndex(panel => panel.panel_uid && !beforeUids.has(panel.panel_uid));
    const retained = session.panels.findIndex(panel => panel.panel_uid === selectedUid);
    setCharacters(session.characters); setSelectedIdx(firstNew >= 0 ? firstNew : retained >= 0 ? retained : Math.max(0, Math.min(selectedIdx, session.panels.length-1))); setLastSavedAt(null); clearLocalClassicDraft(episodeStorage); return true;
  };

  const handleOpenQc = async()=>{
    if(saving||qcRendering||!panels.length)return;
    qcImages.forEach(url=>URL.revokeObjectURL(url));setQcImages([]);setQcError("");setQcIdx(selectedIdx);setShowQcCarousel(true);setQcRendering(true);setSaving(true);
    const rendered:string[]=[];
    try{for(const panel of lockClassicRatio(panels,aspectRatio)){setCaptureTarget(panel);await new Promise<void>(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve())));if(!captureNodeRef.current)throw new Error("Kanvas pratinjau belum tersedia.");const shot=await captureClassicSlideNode(captureNodeRef.current,aspectRatio);rendered.push(URL.createObjectURL(shot.blob));}setQcImages(rendered);}catch(error){rendered.forEach(url=>URL.revokeObjectURL(url));setQcError("Gambar slide belum dapat diperiksa. Tunggu semua foto selesai dimuat, lalu buka QC lagi.");}finally{setCaptureTarget(null);setQcRendering(false);setSaving(false);}
  };

  const handlePublish = async () => {
    if (saving) return;
    if (panels.length === 0) {
      toast.error(
        tr(
          "Add at least 1 slide before publishing.",
          "Tambahkan minimal 1 slide sebelum menerbitkan.",
        ),
      );
      return;
    }
    const ok = await syncAndRenderDirtySlides();
    if (!ok) return;
    setSaving(true);
    try {
      const res = await apiPost<any>(`author/episodes/${episodeId}/publish`, {});
      if (res.success) {
        if (seriesId) invalidateApiCache(`author/series/${seriesId}/episodes`);
        toast.success(
          tr(
            "AU Classic episode published as 1080px carousel!",
            "Episode AU Classic dipublish sebagai carousel 1080px!",
          ),
        );
        router.push(
          seriesId ? `/author/series/${seriesId}/episodes` : "/author/series",
        );
      } else {
        toast.error(
          res.message ||
            tr("Failed to publish episode.", "Gagal menerbitkan episode."),
        );
      }
    } finally {
      setSaving(false);
    }
  };

  const handleConfirmDelete = () => {
    if (!confirmDelete) return;
    if (confirmDelete.kind === "slide") {
      handleDeleteSlide(confirmDelete.index);
    } else if (selectedPanel) {
      const nextMsgs = (selectedPanel.doc_json.messages || []).filter(
        (_, i) => i !== confirmDelete.index,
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
          {tr("Checking Author session... Redirecting to sign-in.", "Memeriksa sesi Author... Mengalihkan ke halaman login.")}
        </div>
      </AppShell>
    );
  }

  const unsyncedCount = panels.filter(
    (p) =>
      !p.panel_uid ||
      !knownServerUidsRef.current.has(p.panel_uid) ||
      findDirtyPanels([p]).length > 0,
  ).length;
  const hasPanelErrors = Object.keys(panelErrors).length > 0;
  const chatSlideCount = panels.filter((p) => p.mode === "chat").length;
  const currentFontScale = clampClassicFontScale(
    selectedPanel?.doc_json?.fontScale,
  );
  const episodeShareUrl =
    typeof window !== "undefined"
      ? `${window.location.origin}/series/${encodeURIComponent(
          seriesSlug || String(seriesId || ""),
        )}/${encodeURIComponent(String(episodeNumber || 1))}`
      : "";

  const goPrevSlide = () => setSelectedIdx((i) => Math.max(0, i - 1));
  const goNextSlide = () =>
    setSelectedIdx((i) => Math.min(Math.max(0, panels.length - 1), i + 1));

  return (
    <AppShell>
      <div className="min-h-screen bg-[#0D0F14] text-slate-100">
        {/* Top Studio Toolbar (Calm Header) */}
        <header className="z-30 border-b border-white/10 bg-[#12151E]/95 px-4 py-2.5 backdrop-blur md:sticky md:top-0">
          <div className="mx-auto flex max-w-[1440px] flex-wrap items-center justify-between gap-3">
            <div className="flex min-w-0 max-w-full flex-wrap items-center gap-2.5">
              <button
                type="button"
                onClick={() => router.back()}
                className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-xl border border-white/15 bg-[#181C26] text-slate-100 hover:bg-white/10"
                aria-label={tr("Back", "Kembali")}
              >
                <ArrowLeft className="h-4 w-4" />
              </button>
              <div className="min-w-0">
                <h1 className="text-sm font-semibold text-white [overflow-wrap:anywhere]">
                  {episodeTitle}
                </h1>
                <div className="mt-1 flex flex-wrap items-center gap-2">
                  {/* Slide X / Y with quick prev/next arrows */}
                  <div className="inline-flex items-center gap-1 rounded-xl border border-white/10 bg-[#181C26] p-0.5">
                    <button
                      type="button"
                      onClick={goPrevSlide}
                      disabled={selectedIdx <= 0}
                      aria-label={tr("Previous slide", "Slide sebelumnya")}
                      className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-lg text-slate-200 transition hover:bg-white/10 disabled:opacity-35"
                    >
                      <ChevronLeft className="h-4 w-4" />
                    </button>
                    <span className="px-1.5 text-xs font-semibold tabular-nums text-white">
                      Slide {Math.min(selectedIdx + 1, Math.max(1, panels.length))}/
                      {panels.length}
                    </span>
                    <button
                      type="button"
                      onClick={goNextSlide}
                      disabled={selectedIdx >= panels.length - 1}
                      aria-label={tr("Next slide", "Slide berikutnya")}
                      className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-lg text-slate-200 transition hover:bg-white/10 disabled:opacity-35"
                    >
                      <ChevronRight className="h-4 w-4" />
                    </button>
                  </div>

                  {/* Explicit Real-Time Save Status Pill */}
                  {saving ? (
                    <span
                      role="status"
                      className="inline-flex items-center gap-1.5 rounded-full border border-amber-500/40 bg-amber-500/15 px-2.5 py-1 text-[11px] font-semibold text-amber-200"
                    >
                      <Loader2 className="h-3.5 w-3.5 animate-spin" />
                      {renderingProgress || tr("Saving...", "Menyimpan...")}
                    </span>
                  ) : hasPanelErrors ? (
                    <span
                      role="alert"
                      className="inline-flex items-center gap-2 rounded-full border border-rose-500/45 bg-rose-500/15 px-2.5 py-1 text-[11px] font-semibold text-rose-200"
                    >
                      <span>{tr("Save failed", "Gagal menyimpan")}</span>
                      <button
                        type="button"
                        onClick={() => void syncAndRenderDirtySlides()}
                        className="inline-flex items-center gap-1 rounded-full bg-rose-600 px-2.5 py-0.5 text-[10.5px] font-bold text-white hover:bg-rose-500"
                      >
                        <RefreshCw className="h-3 w-3" />
                        {tr("Retry", "Coba lagi")}
                      </button>
                    </span>
                  ) : unsyncedCount > 0 ? (
                    <span
                      role="status"
                      className="inline-flex items-center gap-1.5 rounded-full border border-amber-500/40 bg-amber-500/15 px-2.5 py-1 text-[11px] font-semibold text-amber-200"
                    >
                      <span className="h-2 w-2 rounded-full bg-amber-400" />
                      {tr(
                        `Unsaved (${unsyncedCount})`,
                        `Belum disimpan (${unsyncedCount})`,
                      )}
                    </span>
                  ) : lastSavedAt ? (
                    <span
                      role="status"
                      className="inline-flex items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 px-2.5 py-1 text-[11px] font-semibold text-emerald-300"
                    >
                      <CheckCircle2 className="h-3.5 w-3.5" />
                      {lastSavedAt === "Tersimpan & sinkron"
                        ? tr("Saved", "Tersimpan")
                        : `${tr("Saved", "Tersimpan")} · ${lastSavedAt}`}
                    </span>
                  ) : (
                    <span
                      role="status"
                      className="inline-flex items-center gap-1.5 rounded-full border border-amber-500/40 bg-amber-500/15 px-2.5 py-1 text-[11px] font-semibold text-amber-200"
                    >
                      <span className="h-2 w-2 rounded-full bg-amber-400" />
                      {tr("Needs save", "Perlu simpan")}
                    </span>
                  )}
                </div>
              </div>
            </div>

            <div className={workspaceStyles.headerActions}>
              <div ref={aiPartnerHostRef} className="inline-flex">
                <AIStoryPartner episodeId={episodeId} seriesId={seriesId} mode="classic" disabled={loading || saving || Boolean(recoveryDraft)} beforeAI={action=>syncClassicDraft(action==="digest",true)} adoptAfterAI={reloadAfterAI} hasLocalChanges={() => draftFingerprint(latestPanelsRef.current) !== syncedDraftRef.current} target={selectedPanel?.panel_uid ? {id:selectedPanel.panel_uid,label:`Slide ${selectedIdx+1}`} : undefined} />
              </div>
              <button
                type="button"
                onClick={() => setHistory((h) => h.undo())}
                disabled={history.past.length === 0}
                className="inline-flex min-h-[44px] items-center gap-1 rounded-xl border border-white/15 bg-[#181C26] px-3 text-xs text-slate-200 hover:bg-white/10 disabled:opacity-40"
                title={tr("Undo (Ctrl+Z)", "Urungkan (Ctrl+Z)")}
                aria-label={tr("Undo", "Urungkan")}
              >
                <Undo2 className="h-3.5 w-3.5" />
                <span className="hidden xl:inline">{tr("Undo", "Urung")}</span>
              </button>
              <button
                type="button"
                onClick={() => setHistory((h) => h.redo())}
                disabled={history.future.length === 0}
                className="inline-flex min-h-[44px] items-center gap-1 rounded-xl border border-white/15 bg-[#181C26] px-3 text-xs text-slate-200 hover:bg-white/10 disabled:opacity-40"
                title={tr("Redo (Ctrl+Shift+Z)", "Ulangi (Ctrl+Shift+Z)")}
                aria-label={tr("Redo", "Ulangi")}
              >
                <Redo2 className="h-3.5 w-3.5" />
                <span className="hidden xl:inline">{tr("Redo", "Ulang")}</span>
              </button>
              <button
                type="button"
                onClick={() => void handleOpenQc()}
                disabled={loading || saving || panels.length === 0}
                className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-emerald-500/35 bg-emerald-500/15 px-3 text-xs font-semibold text-emerald-200 hover:bg-emerald-500/25 disabled:opacity-40"
                title={tr("Preview rendered slides as a reader", "Pratinjau seluruh slide seperti tampilan pembaca")}
              >
                <Eye className="h-3.5 w-3.5" />
                {tr("Reader Preview", "Pratinjau Pembaca")}
              </button>
              <details ref={toolsMenuRef} className={workspaceStyles.moreTools}>
                <summary className={workspaceStyles.toolbarButton}>
                  {tr("Tools & export", "Alat & ekspor")}
                </summary>
                <div onClick={closeToolsMenu}>
                  <button
                    type="button"
                    onClick={() => setShowOutlineDrawer((v) => !v)}
                    className="inline-flex min-h-[40px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-3 text-xs font-medium text-slate-100 hover:bg-white/10"
                  >
                    <FileText className="h-3.5 w-3.5 text-amber-400" />
                    Outline / Paste
                  </button>
                  <button
                    type="button"
                    onClick={() => void handleOpenQc()}
                    disabled={panels.length === 0}
                    className="inline-flex min-h-[40px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-3 text-xs font-medium text-slate-100 hover:bg-white/10 disabled:opacity-40"
                  >
                    <Eye className="h-3.5 w-3.5 text-emerald-400" />
                    {tr("Reader Preview", "Pratinjau Pembaca")}
                  </button>
                  <button
                    type="button"
                    onClick={handleDownloadSinglePng}
                    disabled={saving || !selectedPanel}
                    className="inline-flex min-h-[40px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-3 text-xs font-semibold text-slate-100 hover:bg-white/10 disabled:opacity-40"
                    title={tr("Download 1080px PNG of this slide", "Unduh gambar 1080px slide ini dalam 1 ketukan")}
                  >
                    <Download className="h-3.5 w-3.5 text-amber-400" />
                    {tr("Download Slide PNG", "Unduh PNG Slide")}
                  </button>
                  <a
                    href={getClassicEpisodeZipUrl(episodeId)}
                    className="inline-flex min-h-[40px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-3 text-xs font-medium text-slate-100 hover:bg-white/10"
                  >
                    <Download className="h-3.5 w-3.5" />
                    Export ZIP
                  </a>
                  <button
                    type="button"
                    onClick={handleExportPromoPack}
                    disabled={saving || panels.length === 0}
                    className="inline-flex min-h-[40px] items-center gap-1.5 rounded-xl border border-emerald-500/35 bg-emerald-500/15 px-3 text-xs font-semibold text-emerald-200 hover:bg-emerald-500/25 disabled:opacity-40"
                    title={tr("Download local ZIP + copy promo caption", "Unduh ZIP Lokal (0 R2 Write) + Salin Caption Promo")}
                  >
                    <Package className="h-3.5 w-3.5" />
                    Promo ZIP
                  </button>
                  <button
                    type="button"
                    onClick={() => void handleQuickDownloadBackup()}
                    disabled={downloadingBackup || !episodeId}
                    className="inline-flex min-h-[40px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-3 text-xs font-semibold text-slate-100 hover:bg-white/10 disabled:opacity-40"
                  >
                    <FileJson className="h-3.5 w-3.5 text-amber-400" />
                    {downloadingBackup
                      ? tr("Exporting JSON...", "Mengunduh JSON...")
                      : tr("Backup (.altverse.json)", "Cadangkan (.altverse.json)")}
                  </button>
                  <button
                    type="button"
                    onClick={() => setShowBackupModal(true)}
                    disabled={!episodeId}
                    className="inline-flex min-h-[40px] items-center gap-1.5 rounded-xl border border-amber-500/35 bg-amber-500/15 px-3 text-xs font-semibold text-amber-200 hover:bg-amber-500/25 disabled:opacity-40"
                  >
                    <FileJson className="h-3.5 w-3.5" />
                    {tr("Restore from JSON", "Pulihkan dari JSON (.altverse.json)")}
                  </button>
                  {legacyScriptRaw ? (
                    <button
                      type="button"
                      onClick={handleConvertLegacyScript}
                      className="inline-flex min-h-[40px] items-center gap-1.5 rounded-xl border border-amber-500/35 bg-amber-500/15 px-3 text-xs font-semibold text-amber-200 hover:bg-amber-500/25"
                      title={tr("Convert legacy au_script blocks into editable slides", "Konversi seluruh blok naskah au_script lama menjadi slide iFake editable")}
                    >
                      <Layers className="h-3.5 w-3.5" />
                      {tr("Convert Legacy Script", "Konversi Naskah Lama")}
                    </button>
                  ) : null}
                </div>
              </details>
              <button
                type="button"
                onClick={syncAndRenderDirtySlides}
                disabled={loading || saving || Boolean(recoveryDraft)}
                className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-amber-500/45 bg-[#181C26] px-3.5 text-xs font-semibold text-amber-200 hover:bg-amber-500/15 disabled:opacity-50"
              >
                <Save className="h-3.5 w-3.5" />
                {renderingProgress ||
                  (saving ? tr("Saving...", "Menyimpan...") : tr("Save & Render", "Simpan & Render"))}
              </button>
              <button
                type="button"
                onClick={handlePublish}
                disabled={loading || saving || Boolean(recoveryDraft)}
                className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white hover:bg-amber-500 disabled:opacity-50"
              >
                <Send className="h-3.5 w-3.5" />
                Publish
              </button>
            </div>
            <p role="note" className="hidden w-full text-[11px] leading-relaxed text-slate-400 md:block">
              {tr(
                "If this episode is already published, Save & Render immediately updates the slides seen by readers. Check Reader Preview before saving.",
                "Jika episode sudah terbit, Simpan & Render langsung memperbarui slide yang dibaca pembaca. Periksa Pratinjau Pembaca sebelum menyimpan.",
              )}
            </p>
          </div>
          {/* Clean 4-Step Studio Navigation Bar (Desktop; mobile uses fixed bottom nav) */}
          <nav
            aria-label={tr("AU Classic Studio Navigation", "Navigasi AU Classic Studio")}
            className="mx-auto mt-2.5 hidden max-w-[1440px] flex-wrap items-center justify-between gap-2 border-t border-white/10 pt-2 md:flex"
          >
            <div className="flex flex-wrap items-center gap-1.5">
              {(
                [
                  { id: "profil", step: "1", label: tr("Profile & POV", "Profil & POV"), icon: Users },
                  { id: "script", step: "2", label: tr("Quick Script", "Tulis Cepat"), icon: FileText },
                  { id: "editor", step: "3", label: tr("Slide Editor", "Editor Slide"), icon: SlidersHorizontal },
                  {
                    id: "slides",
                    step: "4",
                    label: tr(
                      `Slide Grid (${panels.length}/${targetSlides})`,
                      `Deretan Slide (${panels.length}/${targetSlides})`,
                    ),
                    icon: LayoutGrid,
                  },
                ] as const
              ).map((tab) => {
                const Icon = tab.icon;
                const active = activeStudioTab === tab.id;
                return (
                  <button
                    key={tab.id}
                    type="button"
                    onClick={() => setActiveStudioTab(tab.id)}
                    className={`inline-flex min-h-[44px] items-center gap-1.5 rounded-xl px-3.5 text-xs font-semibold transition ${
                      active
                        ? "bg-amber-600 text-white shadow-sm"
                        : "border border-white/15 bg-[#181C26] text-slate-300 hover:bg-white/10 hover:text-white"
                    }`}
                  >
                    <span className={`inline-flex h-4 w-4 items-center justify-center rounded-full text-[10px] font-bold ${active ? "bg-black/25 text-white" : "bg-white/10 text-slate-300"}`}>
                      {tab.step}
                    </span>
                    <Icon className="h-3.5 w-3.5" />
                    {tab.label}
                  </button>
                );
              })}
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <span className="hidden lg:inline text-[11px] text-slate-400">
                {tr(
                  "Flow: 1. Cast -> 2. Script/Edit -> 3. Grid -> Preview -> Save & Render -> Publish",
                  "Alur: 1. Pemeran -> 2. Tulis/Edit -> 3. Deretan -> Pratinjau -> Simpan & Render -> Publish",
                )}
              </span>
              <button
                type="button"
                onClick={() => setShowSlidePicker(true)}
                className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-amber-500/50 bg-amber-600/20 px-3.5 text-xs font-semibold text-amber-200 hover:bg-amber-600/30"
              >
                <Plus className="h-3.5 w-3.5" />
                {tr("Add Slide", "Tambah Slide")}
              </button>
            </div>
          </nav>
        </header>

        {recoveryDraft && (
          <div className={workspaceStyles.recovery} role="alert">
            <strong>{tr("The draft on this device differs from your account version.", "Draf di perangkat ini berbeda dari versi akun.")}</strong>
            <p>
              {tr("Choose a version before continuing. Device draft last modified", "Pilih versi sebelum melanjutkan. Draf perangkat terakhir diubah")}{" "}
              {new Date(recoveryDraft.updatedAt).toLocaleString(isId ? "id-ID" : "en-US")}.
            </p>
            <button
              onClick={() => {
                const draft = recoveryDraft;
                setAspectRatio(draft.aspectRatio);
                setWatermarkText(draft.watermarkText);
                if (draft.characters.length)
                  setCharacters(draft.characters as ClassicCastMember[]);
                const restored =
                  draft.panels as unknown as ClassicPanelRecord[];
                setHistory(createClassicUndoHistory(restored, 25));
                latestPanelsRef.current = restored;
                setRecoveryDraft(null);
                setLastSavedAt(null);
              }}
            >
              {tr("Restore device draft", "Pulihkan draf perangkat")}
            </button>
            <button
              onClick={() => {
                clearLocalClassicDraft(episodeStorage);
                setRecoveryDraft(null);
              }}
            >
              {tr("Use account version", "Gunakan versi akun")}
            </button>
          </div>
        )}
        {panelErrors.save && (
          <p role="alert" className={workspaceStyles.progressError}>
            {translateServerMessage(panelErrors.save, locale)}
          </p>
        )}
        {(showSlides || showSettings || showMessages) && (
          <button
            className={workspaceStyles.backdrop}
            aria-label={tr("Close drawer", "Tutup laci")}
            onClick={() => {
              setShowSlides(false);
              setShowSettings(false);
              setShowMessages(false);
            }}
          />
        )}
        {loading ? (
          <div className="flex h-[70vh] items-center justify-center text-sm text-slate-400">
            {tr("Loading Classic Studio...", "Memuat Classic Studio...")}
          </div>
        ) : activeStudioTab === "slides" ? (
          <div className="mx-auto max-w-5xl px-4 pb-24 pt-5">
            <ClassicDeretanSlideView
              panels={panels}
              selectedIdx={selectedIdx}
              cast={characters}
              watermarkText={watermarkText}
              defaultWaWallpaperUrl={defaultWaWallpaperUrl}
              defaultEmojiStyle={defaultEmojiStyle}
              seriesTitle={seriesTitle}
              episodeTitle={episodeTitle}
              episodeNumber={episodeNumber}
              episodeSynopsis={episodeSynopsis}
              episodeUrl={episodeShareUrl}
              targetSlides={targetSlides}
              onChangeTargetSlides={setTargetSlides}
              onSelectSlide={(idx) => {
                setSelectedIdx(idx);
                setActiveStudioTab("editor");
              }}
              onOpenAddPicker={() => setShowSlidePicker(true)}
              onDuplicateSlide={handleDuplicateSlide}
              onDeleteSlide={(idx) =>
                setConfirmDelete({
                  kind: "slide",
                  index: idx,
                  label: `Slide #${idx + 1}`,
                })
              }
              onDeleteMultipleSlides={handleDeleteMultipleSlides}
              onMoveOverflow={handleMoveOverflowSlides}
              isMovingOverflow={isMovingOverflow}
              onCopySlideImage={handleCopySlideImage}
              onExportSelected={handleExportSelectedSlides}
              isExporting={saving}
              exportProgress={exportProgress}
              onCancelExport={handleCancelExport}
            />
          </div>
        ) : activeStudioTab === "profil" ? (
          <div className="mx-auto max-w-4xl px-4 pb-24 pt-5">
            <ClassicProfilPovView
              characters={characters}
              chatSlideCount={chatSlideCount}
              onSyncAllChatsToPov={handleSyncAllChatsToPov}
              defaultWaWallpaperUrl={defaultWaWallpaperUrl}
              onChangeDefaultWaWallpaper={handleChangeDefaultWaWallpaper}
              onUploadDefaultWaWallpaper={handleUploadDefaultWaWallpaper}
              onSaveCharacter={handleSaveProfileCharacter}
              onDeleteCharacter={handleDeleteCast}
              onOpenCastImport={
                seriesId > 0 ? () => setShowCastImportModal(true) : undefined
              }
              onUploadAvatar={async (file) => {
                const res = await apiUploadMedia(file, "avatar");
                const uploaded =
                  res.data?.path || res.data?.public_url || res.data?.url || "";
                if (res.success && uploaded) return uploaded;
                toast.error(res.message || tr("Failed to upload avatar.", "Gagal mengunggah avatar."));
                return null;
              }}
            />
          </div>
        ) : activeStudioTab === "script" ? (
          <div className="mx-auto max-w-3xl space-y-4 px-4 pb-24 pt-5">
            <ClassicSceneOutlinePanel
              items={outlineItems}
              cast={characters}
              saving={savingOutline}
              onChange={handleOutlineItemsChange}
              onGenerateSkeleton={handleApplyOutlineSkeleton}
              onDiscussWithAI={handleDiscussOutlineWithAI}
            />
            <div className="rounded-2xl border border-white/10 bg-[#141720] p-5 space-y-3">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div>
                  <h2 className="text-lg font-bold text-white">
                    {tr("Quick Script", "Tulis Cepat")}
                  </h2>
                  <p className="mt-1 text-xs text-slate-400">
                    {isId ? (
                      <>
                        Campur narasi novel dan dialog <code>Nama: pesan</code>.
                        Otomatis memakai POV tokoh utama, alias kontak, dan Auto-Split!
                      </>
                    ) : (
                      <>
                        Mix novel narration and dialogue <code>Name: message</code>.
                        Automatically applies main POV, contact aliases, and Auto-Split!
                      </>
                    )}
                  </p>
                </div>
                <select
                  value={quickScriptSkin}
                  onChange={(e) => setQuickScriptSkin(e.target.value)}
                  className="min-h-[44px] rounded-xl border border-white/15 bg-[#181C26] px-3 text-base text-white sm:text-xs"
                >
                  <option value="whatsapp">Chat: WhatsApp iOS</option>
                  <option value="imessage_glass">{tr("Chat: iMessage Glass", "Chat: iMessage Kaca")}</option>
                  <option value="ig_dm">Chat: DM Instagram</option>
                  <option value="line">Chat: LINE</option>
                  <option value="telegram">Chat: Telegram</option>
                </select>
              </div>
              <textarea
                rows={12}
                value={quickScriptText}
                onChange={(e) => setQuickScriptText(e.target.value)}
                placeholder={
                  isId
                    ? "[narasi]\nMalam itu hujan turun sejak sore dan kampus terasa sepi.\n\n[chat]\nAru: kamu masih di kampus?\nKalu: masih, lagi ngoreksi UTS\nAru: tunggu di lobi, aku bawain payung."
                    : "[narration]\nRain had been falling since late afternoon and the campus felt quiet.\n\n[chat]\nAru: are you still on campus?\nKalu: yes, still grading midterm papers\nAru: wait in the lobby, I brought an umbrella."
                }
                className="w-full rounded-xl border border-white/15 bg-[#0D0F14] p-3.5 text-base leading-relaxed text-white outline-none focus:border-amber-500 sm:text-xs"
              />
              <div className="flex flex-wrap items-center justify-between gap-2">
                <span className="text-[11px] text-slate-400">
                  {isId ? (
                    <>Tip: gunakan <code>---</code> untuk memaksa pindah ke slide baru.</>
                  ) : (
                    <>Tip: use <code>---</code> to force a break to a new slide.</>
                  )}
                </span>
                <button
                  type="button"
                  onClick={handleGenerateQuickScript}
                  className="inline-flex min-h-[44px] items-center gap-2 rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white hover:bg-amber-500"
                >
                  <FileText className="h-3.5 w-3.5" />
                  {tr("Generate Slides Automatically", "Jadikan Slide Otomatis")}
                </button>
              </div>
            </div>
          </div>
        ) : (
          <div
            className={workspaceStyles.workspace + " pb-24 md:pb-6"}
            inert={saving || Boolean(recoveryDraft)}
          >
            <div className={workspaceStyles.workspaceToolbar}>
              <div className="mr-auto flex items-center gap-1">
                <button
                  type="button"
                  onClick={goPrevSlide}
                  disabled={selectedIdx <= 0}
                  aria-label={tr("Previous slide", "Slide sebelumnya")}
                  className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/15 bg-[#181C26] text-slate-100 hover:bg-white/10 disabled:opacity-35"
                >
                  <ChevronLeft className="h-4 w-4" />
                </button>
                <strong className="px-2 text-xs font-semibold tabular-nums text-white">
                  Slide {selectedIdx + 1} / {panels.length}
                </strong>
                <button
                  type="button"
                  onClick={goNextSlide}
                  disabled={selectedIdx >= panels.length - 1}
                  aria-label={tr("Next slide", "Slide berikutnya")}
                  className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/15 bg-[#181C26] text-slate-100 hover:bg-white/10 disabled:opacity-35"
                >
                  <ChevronRight className="h-4 w-4" />
                </button>
              </div>
              <button
                type="button"
                className={workspaceStyles.toolbarButton}
                onClick={() => setActiveStudioTab("slides")}
              >
                {tr("Slide grid", "Deretan slide")}
              </button>
              <button
                type="button"
                className={workspaceStyles.toolbarButton}
                onClick={() => setShowSlidePicker(true)}
              >
                {tr("+ Add slide", "+ Tambah slide")}
              </button>
              <button
                type="button"
                className={workspaceStyles.toolbarButton}
                disabled={!selectedPanel}
                onClick={() => handleDuplicateSlide(selectedIdx)}
              >
                {tr("Duplicate slide", "Duplikat slide")}
              </button>
              <button
                type="button"
                className={workspaceStyles.toolbarButton + " hidden md:inline-flex items-center"}
                onClick={() => setShowMessages((v) => !v)}
                aria-pressed={showMessages}
              >
                {tr("Messages & order", "Pesan & urutan")}
              </button>
              <button
                type="button"
                className={workspaceStyles.toolbarButton + " hidden md:inline-flex items-center"}
                onClick={() => setShowSettings((v) => !v)}
                aria-pressed={showSettings}
              >
                {tr("Look & style", "Tampilan & gaya")}
              </button>
            </div>
            {/* Left Slide Strip Navigator */}
            <aside
              className={workspaceStyles.drawer}
              hidden={!showSlides}
              role="dialog"
              aria-label="Daftar slide"
            >
              <div className={workspaceStyles.drawerHead}>
                Daftar slide
                <button
                  type="button"
                  className={workspaceStyles.toolbarButton}
                  onClick={() => setShowSlides(false)}
                >
                  Tutup
                </button>
              </div>
              <div className="mb-3 flex flex-wrap items-center justify-between gap-1.5">
                <span className="text-xs font-semibold text-slate-300">
                  Slide ({panels.length})
                </span>
                <div className="flex flex-wrap items-center gap-1">
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "chat")}
                    className="inline-flex items-center gap-1 rounded-lg bg-amber-600 px-2 py-1 text-[10.5px] font-semibold text-white hover:bg-amber-500"
                    title="Tambah Slide Chat"
                  >
                    <Plus className="h-3 w-3" /> Chat
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "post")}
                    className="inline-flex items-center gap-1 rounded-lg border border-white/15 bg-[#181C26] px-2 py-1 text-[10.5px] font-semibold text-slate-100 hover:bg-white/10"
                    title="Tambah Slide Post Medsos"
                  >
                    <Plus className="h-3 w-3" /> Post
                  </button>
                  <button
                    type="button"
                    onClick={() =>
                      handleInsertEmptyAfter(selectedIdx, "narration")
                    }
                    className="inline-flex items-center gap-1 rounded-lg border border-white/15 bg-[#181C26] px-2 py-1 text-[10.5px] font-semibold text-slate-100 hover:bg-white/10"
                    title="Tambah Slide Narasi / Notes / Kertas"
                  >
                    <Plus className="h-3 w-3" /> Narasi
                  </button>
                  <button
                    type="button"
                    onClick={() =>
                      handleInsertEmptyAfter(selectedIdx, "lockscreen")
                    }
                    className="inline-flex items-center gap-1 rounded-lg border border-white/15 bg-[#181C26] px-2 py-1 text-[10.5px] font-semibold text-slate-100 hover:bg-white/10"
                    title="Tambah Slide Lockscreen & Notifikasi"
                  >
                    <Plus className="h-3 w-3" /> Lock
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "call")}
                    className="inline-flex items-center gap-1 rounded-lg border border-white/15 bg-[#181C26] px-2 py-1 text-[10.5px] font-semibold text-slate-100 hover:bg-white/10"
                    title="Tambah Slide Panggilan Audio / Video"
                  >
                    <Plus className="h-3 w-3" /> Call
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "cover")}
                    className="inline-flex items-center gap-1 rounded-lg border border-white/15 bg-[#181C26] px-2 py-1 text-[10.5px] font-semibold text-slate-100 hover:bg-white/10"
                    title="Tambah Kartu Judul / Cover Part"
                  >
                    <Plus className="h-3 w-3" /> Cover
                  </button>
                  <button
                    type="button"
                    onClick={() => handleInsertEmptyAfter(selectedIdx, "image")}
                    className="inline-flex items-center gap-1 rounded-lg border border-white/15 bg-[#181C26] px-2 py-1 text-[10.5px] font-semibold text-slate-100 hover:bg-white/10"
                    title="Tambah Slide Foto / Kolase / Quick Upload"
                  >
                    <Plus className="h-3 w-3" /> Foto
                  </button>
                  {CLASSIC_FASE6_MODE_META.map((mMeta) => (
                    <button
                      key={mMeta.id}
                      type="button"
                      onClick={() =>
                        handleInsertEmptyAfter(selectedIdx, mMeta.id)
                      }
                      className="inline-flex items-center gap-1 rounded-lg border border-white/15 bg-[#181C26] px-2 py-1 text-[10.5px] font-semibold text-slate-200 hover:bg-white/10"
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
                          ? "border-amber-500 bg-amber-500/15"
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
                          title={
                            dirty ? "Perlu render ulang" : "Sudah render 1080px"
                          }
                        />
                      </div>
                      <p className="mt-1 truncate text-[11px] text-slate-400">
                        {subtitle}
                      </p>
                      {panelErrors[p.panel_uid || p.client_uid] ? (
                        <div className="mt-1.5 rounded-lg border border-rose-500/40 bg-rose-500/10 p-1.5 text-[10px] text-rose-300 space-y-1">
                          <div className="line-clamp-2">
                            {panelErrors[p.panel_uid || p.client_uid]}
                          </div>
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

            {/* Center 540px Live Slide Canvas + Font Scale Bar + Message List Drawer */}
            <main ref={previewRef} className={workspaceStyles.previewArea}>
              {selectedPanel ? (
                <div className="flex w-full flex-col items-center rounded-2xl border border-white/10 bg-black/40 p-4">
                  <ClassicSlideCanvas
                    mode={selectedPanel.mode}
                    skin={selectedPanel.skin}
                    theme={selectedPanel.theme}
                    aspectRatio={selectedPanel.aspect_ratio}
                    watermarkText={watermarkText}
                    defaultWaWallpaperUrl={defaultWaWallpaperUrl}
                    defaultEmojiStyle={defaultEmojiStyle}
                    slideNumber={selectedIdx + 1}
                    cast={characters}
                    docJson={selectedPanel.doc_json}
                    scale={canvasScale}
                    onMessageSelect={handleStartEditMessage}
                    onContentFit={setChatFitScale}
                  />
                </div>
              ) : null}

              {/* Per-Slide Font Size Stepper Bar (A- | 100% | A+) */}
              {selectedPanel ? (
                <div className="flex w-full flex-wrap items-center justify-between gap-2 rounded-xl border border-white/10 bg-[#141720] px-3 py-1.5">
                  <span className="text-xs font-medium text-slate-300">
                    {tr("Text size:", "Ukuran teks:")}
                  </span>
                  <div className="inline-flex items-center gap-1">
                    <button
                      type="button"
                      disabled={currentFontScale <= CLASSIC_FONT_SCALE_MIN}
                      onClick={() =>
                        patchSelectedDoc({
                          fontScale: clampClassicFontScale(
                            currentFontScale - CLASSIC_FONT_SCALE_STEP,
                          ),
                        })
                      }
                      aria-label={tr("Decrease text size", "Perkecil ukuran teks")}
                      className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/15 bg-[#181C26] px-2.5 text-xs font-bold text-white transition hover:bg-white/10 disabled:opacity-35"
                    >
                      A-
                    </button>
                    <button
                      type="button"
                      onClick={() =>
                        patchSelectedDoc({
                          fontScale: CLASSIC_FONT_SCALE_DEFAULT,
                        })
                      }
                      title={tr("Reset text size to 100%", "Reset ukuran teks ke 100%")}
                      aria-label={tr("Reset text size to 100%", "Reset ukuran teks ke 100%")}
                      className={`inline-flex min-h-[44px] min-w-[60px] items-center justify-center rounded-xl border px-3 text-xs font-bold tabular-nums transition ${
                        currentFontScale !== CLASSIC_FONT_SCALE_DEFAULT
                          ? "border-amber-500/60 bg-amber-600/20 text-amber-200 hover:bg-amber-600/30"
                          : "border-white/15 bg-[#181C26] text-slate-200 hover:bg-white/10"
                      }`}
                    >
                      {Math.round(currentFontScale * 100)}%
                    </button>
                    <button
                      type="button"
                      disabled={currentFontScale >= CLASSIC_FONT_SCALE_MAX}
                      onClick={() =>
                        patchSelectedDoc({
                          fontScale: clampClassicFontScale(
                            currentFontScale + CLASSIC_FONT_SCALE_STEP,
                          ),
                        })
                      }
                      aria-label={tr("Increase text size", "Perbesar ukuran teks")}
                      className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/15 bg-[#181C26] px-2.5 text-xs font-bold text-white transition hover:bg-white/10 disabled:opacity-35"
                    >
                      A+
                    </button>
                  </div>
                </div>
              ) : null}

              <p className={workspaceStyles.previewCaption}>
                {tr(
                  "Tap a bubble to edit that message. Pick sender and send from the composer.",
                  "Ketuk bubble untuk mengedit pesan itu. Pengirim dan kirim pesan berada di komposer.",
                )}
              </p>
              {selectedPanel?.mode === "chat" && chatFitScale < 0.8 ? (
                <div role="status" className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-amber-400/30 bg-amber-500/10 p-3 text-sm text-amber-100">
                  <span>Pesan diperkecil agar seluruhnya terlihat. Pisahkan chat atau gunakan rasio 9:16 supaya tetap nyaman dibaca.</span>
                  {(selectedPanel.doc_json.messages?.length ?? 0) > 1 ? <button type="button" onClick={() => handleSplitSlideAt(Math.ceil((selectedPanel.doc_json.messages?.length ?? 0) / 2))} className="min-h-[44px] rounded-lg bg-amber-500 px-3 py-2 font-semibold text-slate-950 hover:bg-amber-400">Bagi chat agar mudah dibaca</button> : null}
                </div>
              ) : null}
              {/* Quick Interactive Message Stack on Current Chat Slide */}
              {showMessages &&
              selectedPanel &&
              selectedPanel.mode === "chat" ? (
                <div
                  className={
                    workspaceStyles.drawer + " " + workspaceStyles.messageDrawer
                  }
                  role="dialog"
                  aria-label="Pesan dan urutan"
                >
                  <div className={workspaceStyles.drawerHead}>
                    Pesan dan urutan
                    <button
                      type="button"
                      className={workspaceStyles.toolbarButton}
                      onClick={() => setShowMessages(false)}
                    >
                      Tutup
                    </button>
                  </div>
                  <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
                    <span className="text-xs font-semibold text-slate-300">
                      Isi Slide #{selectedIdx + 1} · Slide {selectedIdx + 1}/
                      {panels.length} (Edit / Geser / Balas / Pindah)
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
                        Slide ini masih kosong. Ketik dialog pertamamu di kolom
                        &quot;Tambah Pesan&quot;!
                      </p>
                      <button
                        type="button"
                        onClick={() => {
                          const sample = makeStarterPanel(
                            characters,
                            aspectRatio,
                            watermarkText,
                            true,
                          );
                          patchSelectedDoc({
                            contactId: sample.doc_json.contactId,
                            messages: sample.doc_json.messages,
                          });
                        }}
                        className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-3 text-[11px] font-semibold text-slate-200 hover:bg-white/10"
                      >
                        <FileText className="h-3.5 w-3.5 text-amber-400" />
                        Isi Contoh Percakapan (Dapat Diedit)
                      </button>
                    </div>
                  ) : (
                    <div className="max-h-64 space-y-2 overflow-y-auto pr-1">
                      {(selectedPanel.doc_json.messages || []).map(
                        (m, mIdx) => {
                          const liveSenderName = m.isMe
                            ? "Kamu"
                            : resolvePanelParticipant(
                                characters,
                                m.senderId ||
                                  m.sender ||
                                  selectedPanel.doc_json.contactId,
                                selectedPanel.doc_json.participantNameOverrides,
                              ).display_name;
                          const totalMsgs = (
                            selectedPanel.doc_json.messages || []
                          ).length;
                          return (
                            <div
                              key={m.id || mIdx}
                              className={`flex flex-wrap items-center justify-between gap-2 rounded-xl border px-3 py-2 text-xs ${
                                editingMsgIdx === mIdx
                                  ? "border-amber-500 bg-amber-500/15"
                                  : "border-white/10 bg-black/25"
                              }`}
                            >
                              <button
                                type="button"
                                onClick={() => handleStartEditMessage(mIdx)}
                                className="min-w-0 flex-1 text-left hover:opacity-90"
                                title="Klik untuk mengedit pesan ini"
                              >
                                <span className="font-semibold text-amber-300">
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
                                  className="inline-flex items-center gap-1 rounded border border-white/15 bg-[#181C26] px-2 py-0.5 text-[10.5px] text-slate-200 hover:bg-white/10"
                                  title="Edit isi pesan"
                                >
                                  <Pencil className="h-3 w-3" /> Edit
                                </button>
                                {REACTION_CHOICES.slice(0, 4).map((emoji) => (
                                  <button
                                    key={emoji}
                                    type="button"
                                    onClick={() => {
                                      const updated = (
                                        selectedPanel.doc_json.messages || []
                                      ).map((item, i) =>
                                        i === mIdx
                                          ? {
                                              ...item,
                                              reaction:
                                                item.reaction === emoji
                                                  ? ""
                                                  : emoji,
                                            }
                                          : item,
                                      );
                                      patchSelectedDoc({ messages: updated });
                                    }}
                                    className={`rounded px-1.5 py-0.5 text-[11px] ${
                                      m.reaction === emoji
                                        ? "bg-amber-600/40"
                                        : "hover:bg-white/10"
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
                                <button
                                  type="button"
                                  className="rounded border border-white/20 px-2 py-1 text-xs"
                                  onClick={() => {
                                    setInsertMsgAt(mIdx + 1);
                                    setEditingMsgIdx(null);
                                    setMsgText("");
                                    setShowMessages(false);
                                    requestAnimationFrame(() =>
                                      composerRef.current
                                        ?.querySelector("textarea")
                                        ?.focus(),
                                    );
                                  }}
                                >
                                  Sisip setelah ini
                                </button>
                                {mIdx > 0 ? (
                                  <button
                                    type="button"
                                    onClick={() => handleSplitSlideAt(mIdx)}
                                    className="inline-flex items-center gap-1 rounded border border-amber-400/30 bg-amber-500/10 px-2 py-0.5 text-[10.5px] text-amber-300 hover:bg-amber-500/20"
                                    title="Pindah ke slide baru mulai dari pesan ini"
                                  >
                                    <Scissors className="h-3 w-3" /> Pindah ke
                                    Slide Baru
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
                        },
                      )}
                    </div>
                  )}
                </div>
              ) : null}
            </main>

            {/* Right Panel: Mobile Sub-Tabs + Cast Bar + Bubble Composer & Slide Properties */}
            <aside className={workspaceStyles.composerArea}>
              {/* Mobile 1-Hand Sub-Tabs (< 768px) for Chat Slides */}
              {selectedPanel?.mode === "chat" ? (
                <div
                  role="tablist"
                  aria-label={tr("Chat editor sections", "Bagian editor chat")}
                  className="grid grid-cols-4 gap-1 rounded-xl border border-white/10 bg-[#0D0F14] p-1 md:hidden"
                >
                  {(
                    [
                      { id: "messages", label: tr("Messages", "Pesan") },
                      { id: "contacts", label: tr("Contacts", "Kontak") },
                      { id: "look", label: tr("Look", "Tampilan") },
                      { id: "order", label: tr("Order", "Urutan") },
                    ] as const
                  ).map((sub) => {
                    const active = mobileComposerTab === sub.id;
                    return (
                      <button
                        key={sub.id}
                        type="button"
                        role="tab"
                        aria-selected={active}
                        onClick={() => setMobileComposerTab(sub.id)}
                        className={`min-h-[44px] rounded-lg px-2 text-xs font-semibold transition ${
                          active
                            ? "bg-amber-600 text-white"
                            : "text-slate-300 hover:bg-white/5 hover:text-white"
                        }`}
                      >
                        {sub.label}
                      </button>
                    );
                  })}
                </div>
              ) : null}

              {/* 1-Tap Cast Thumb Bar (Always visible on desktop; on mobile shown on Contacts tab or non-chat) */}
              <section
                className={`rounded-2xl border border-white/10 bg-[#141720] p-4 ${
                  selectedPanel?.mode === "chat" &&
                  mobileComposerTab !== "contacts"
                    ? "hidden md:block"
                    : "block"
                }`}
              >
                <div className="mb-2.5 flex flex-wrap items-center justify-between gap-1.5">
                  <span className="text-xs font-semibold text-slate-300">
                    {tr("Sender & Cast", "Pengirim & Kontak")}
                  </span>
                  <div className="flex flex-wrap items-center gap-1.5">
                    <button
                      type="button"
                      onClick={() => {
                        setShowInlineNewContact((v) => !v);
                        setShowInlineNewGroup(false);
                      }}
                      className={`inline-flex min-h-[36px] items-center gap-1 rounded-lg border px-2.5 text-[11px] font-semibold transition ${
                        showInlineNewContact
                          ? "border-amber-500 bg-amber-600 text-white"
                          : "border-white/15 bg-[#181C26] text-slate-100 hover:bg-white/10"
                      }`}
                    >
                      <UserPlus className="h-3.5 w-3.5" />
                      {tr("+ New contact", "+ Kontak baru")}
                    </button>
                    {selectedPanel?.mode === "chat" ? (
                      <button
                        type="button"
                        onClick={() => {
                          setShowInlineNewGroup((v) => !v);
                          setShowInlineNewContact(false);
                          setInlineGroupName(
                            String(selectedPanel.doc_json.groupName || ""),
                          );
                        }}
                        className={`inline-flex min-h-[36px] items-center gap-1 rounded-lg border px-2.5 text-[11px] font-semibold transition ${
                          showInlineNewGroup || selectedPanel.doc_json.isGroup
                            ? "border-amber-500/60 bg-amber-600/20 text-amber-200"
                            : "border-white/15 bg-[#181C26] text-slate-100 hover:bg-white/10"
                        }`}
                      >
                        <Users className="h-3.5 w-3.5" />
                        {tr("+ New group", "+ Grup baru")}
                      </button>
                    ) : null}
                  </div>
                </div>

                {/* Inline + Kontak baru quick form */}
                {showInlineNewContact ? (
                  <form
                    onSubmit={handleInlineCreateContact}
                    className="mb-3 space-y-2 rounded-xl border border-amber-500/35 bg-[#0D0F14] p-3"
                  >
                    <label
                      htmlFor="inline-new-contact-name"
                      className="block text-[11px] font-semibold text-amber-200"
                    >
                      {tr("Quick add contact", "Tambah kontak cepat")}
                    </label>
                    <div className="flex items-center gap-2">
                      <input
                        id="inline-new-contact-name"
                        autoFocus
                        value={inlineContactName}
                        onChange={(e) => setInlineContactName(e.target.value)}
                        placeholder={tr("Character name (e.g. Raka)", "Nama tokoh (mis. Raka)")}
                        className="min-h-[44px] flex-1 rounded-xl border border-white/15 bg-[#141720] px-3 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
                      />
                      <button
                        type="submit"
                        disabled={
                          isSavingInlineContact || !inlineContactName.trim()
                        }
                        className="min-h-[44px] shrink-0 rounded-xl bg-amber-600 px-3.5 text-xs font-semibold text-white hover:bg-amber-500 disabled:opacity-45"
                      >
                        {isSavingInlineContact
                          ? tr("Saving...", "Menyimpan...")
                          : tr("Add", "Simpan")}
                      </button>
                    </div>
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <div className="flex items-center gap-1.5">
                        {[
                          "#D97706",
                          "#059669",
                          "#2563EB",
                          "#E11D48",
                          "#0891B2",
                          "#64748B",
                        ].map((hex) => (
                          <button
                            key={hex}
                            type="button"
                            aria-label={tr(`Color ${hex}`, `Warna ${hex}`)}
                            onClick={() => setInlineContactColor(hex)}
                            style={{ backgroundColor: hex }}
                            className={`h-6 w-6 rounded-full transition ${
                              inlineContactColor === hex
                                ? "ring-2 ring-white ring-offset-2 ring-offset-[#0D0F14]"
                                : "opacity-80 hover:opacity-100"
                            }`}
                          />
                        ))}
                      </div>
                      <button
                        type="button"
                        onClick={() => {
                          setShowInlineNewContact(false);
                          setCastFormKey(null);
                          setCastName(inlineContactName);
                          setCastHandle("");
                          setCastAvatarUrl("");
                          setShowCastModal(true);
                        }}
                        className="text-[11px] text-slate-400 hover:text-amber-300"
                      >
                        {tr("More options (avatar, handle)...", "Opsi lengkap (foto, handle)...")}
                      </button>
                    </div>
                  </form>
                ) : null}

                {/* Inline + Grup baru quick form */}
                {showInlineNewGroup && selectedPanel?.mode === "chat" ? (
                  <form
                    onSubmit={handleInlineCreateGroup}
                    className="mb-3 space-y-2 rounded-xl border border-amber-500/35 bg-[#0D0F14] p-3"
                  >
                    <label
                      htmlFor="inline-new-group-name"
                      className="block text-[11px] font-semibold text-amber-200"
                    >
                      {tr("Create or rename group chat", "Buat atau ubah nama grup chat")}
                    </label>
                    <div className="flex items-center gap-2">
                      <input
                        id="inline-new-group-name"
                        autoFocus
                        value={inlineGroupName}
                        onChange={(e) => setInlineGroupName(e.target.value)}
                        placeholder={tr("Group name (e.g. Campus Squad)", "Nama grup (mis. Anak Kosan)")}
                        className="min-h-[44px] flex-1 rounded-xl border border-white/15 bg-[#141720] px-3 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
                      />
                      <button
                        type="submit"
                        className="min-h-[44px] shrink-0 rounded-xl bg-amber-600 px-3.5 text-xs font-semibold text-white hover:bg-amber-500"
                      >
                        {tr("Apply", "Pakai")}
                      </button>
                    </div>
                    {selectedPanel.doc_json.isGroup ? (
                      <button
                        type="button"
                        onClick={() => {
                          patchSelectedDoc({ isGroup: false });
                          setShowInlineNewGroup(false);
                        }}
                        className="text-[11px] text-rose-300 hover:underline"
                      >
                        {tr("Switch back to 1:1 chat", "Kembali ke chat 1:1")}
                      </button>
                    ) : null}
                  </form>
                ) : null}

                <div className="flex flex-wrap gap-2">
                  {selectedPanel?.mode !== "post" ? (
                    <button
                      type="button"
                      onClick={() => setActiveSpeakerKey("me")}
                      className={`min-h-[44px] rounded-full px-3.5 text-xs font-semibold transition ${
                        activeSpeakerKey === "me"
                          ? "bg-amber-600 text-white"
                          : "border border-white/15 bg-[#181C26] text-slate-200 hover:bg-white/10"
                      }`}
                    >
                      {tr("Me (Right)", "Kamu (Kanan)")}
                    </button>
                  ) : null}
                  {characters.map((ch) => {
                    const isSelectedCast =
                      selectedPanel?.mode === "post"
                        ? (selectedPanel.doc_json.contactId ||
                            characters[0]?.char_key) === ch.char_key
                        : activeSpeakerKey === ch.char_key;
                    return (
                      <div
                        key={ch.char_key}
                        className="inline-flex items-center"
                      >
                        <button
                          type="button"
                          onClick={() => {
                            setActiveSpeakerKey(ch.char_key);
                            if (selectedPanel?.mode === "post") {
                              patchSelectedDoc({ contactId: ch.char_key });
                            }
                          }}
                          className={`min-h-[44px] rounded-l-full px-3.5 text-xs font-semibold transition ${
                            isSelectedCast
                              ? "bg-amber-600 text-white"
                              : "border border-white/15 bg-[#181C26] text-slate-200 hover:bg-white/10"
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
                            setCastColor(ch.avatar_color || "#D97706");
                            setCastAvatarUrl(ch.avatar_url || "");
                            setCastVerified(ch.verified_tier || "blue");
                            setShowCastModal(true);
                          }}
                          aria-label={tr(`Edit ${ch.display_name}`, `Edit ${ch.display_name}`)}
                          className="min-h-[44px] rounded-r-full border border-l-0 border-white/15 bg-[#181C26] px-2.5 text-slate-400 hover:bg-white/10 hover:text-white"
                          title={tr("Edit character live", "Edit tokoh secara live")}
                        >
                          <Pencil className="h-3 w-3" />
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
                      placeholder={tr(
                        "Per-slide nickname override (optional)...",
                        "Julukan khusus slide ini (opsional)...",
                      )}
                      className="min-h-[44px] flex-1 rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
                    />
                    <button
                      type="button"
                      onClick={() => {
                        patchSelectedDoc({
                          participantNameOverrides: {
                            ...(selectedPanel.doc_json
                              .participantNameOverrides || {}),
                            [activeSpeakerKey]: nicknameInput.trim(),
                          },
                        });
                        setNicknameInput("");
                        toast.success(
                          tr(
                            "Nickname override applied to this slide.",
                            "Nickname override diterapkan pada slide ini!",
                          ),
                        );
                      }}
                      className="min-h-[44px] rounded-xl border border-white/15 bg-[#181C26] px-3 text-xs font-semibold text-slate-100 hover:bg-white/10"
                    >
                      {tr("Apply", "Terapkan")}
                    </button>
                  </div>
                ) : null}
              </section>

              {/* Mobile Inline Look Tab (md:hidden) */}
              {selectedPanel?.mode === "chat" && mobileComposerTab === "look" ? (
                <div className="space-y-3 md:hidden">
                  <ClassicChatAppearancePanel
                    panel={selectedPanel}
                    aspectRatio={aspectRatio}
                    isAuthorPro={isAuthorPro}
                    watermarkText={watermarkText}
                    autoSplitEnabled={autoSplitEnabled}
                    carryOverMode={carryOverMode}
                    defaultWaWallpaperUrl={defaultWaWallpaperUrl}
                    defaultEmojiStyle={defaultEmojiStyle}
                    onChangeEmojiStyle={handleChangeEmojiStyle}
                    onChangeSkin={(nextSkin) =>
                      patchSelectedPanel({ skin: nextSkin })
                    }
                    onChangeTheme={(nextTheme) =>
                      patchSelectedPanel({ theme: nextTheme })
                    }
                    onChangeAspectRatio={(r) => {
                      setAspectRatio(r);
                      const lockedAll = panels.map((p) => ({
                        ...p,
                        aspect_ratio: r,
                        needs_rerender: true,
                      }));
                      commitPanels(lockedAll, r);
                      toast.success(
                        tr(
                          `Aspect ratio (${r}) applied to all slides.`,
                          `Rasio episode dikunci seragam (${r}) ke semua slide.`,
                        ),
                      );
                    }}
                    onPatchDoc={patchSelectedDoc}
                    onChangeWatermarkText={(val) => {
                      setWatermarkText(val);
                      patchSelectedDoc({ watermarkText: val });
                    }}
                    onToggleAutoSplit={setAutoSplitEnabled}
                    onChangeCarryOver={setCarryOverMode}
                    onUploadWallpaper={handleUploadSlideWallpaper}
                    onUploadDefaultWaWallpaper={async (file) => {
                      await handleUploadDefaultWaWallpaper(file);
                    }}
                    onClearDefaultWaWallpaper={() =>
                      handleChangeDefaultWaWallpaper("")
                    }
                  />
                </div>
              ) : null}

              {/* Mobile Inline Order / Message List Tab (md:hidden) */}
              {selectedPanel?.mode === "chat" &&
              mobileComposerTab === "order" ? (
                <div className="space-y-2.5 rounded-2xl border border-white/10 bg-[#141720] p-3.5 md:hidden">
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-xs font-semibold text-slate-200">
                      {tr(
                        `Messages (${(selectedPanel.doc_json.messages || []).length})`,
                        `Daftar Pesan (${(selectedPanel.doc_json.messages || []).length})`,
                      )}
                    </span>
                    <button
                      type="button"
                      onClick={() => setMobileComposerTab("messages")}
                      className="min-h-[36px] rounded-lg bg-amber-600 px-3 text-[11px] font-semibold text-white"
                    >
                      {tr("+ Write", "+ Tulis")}
                    </button>
                  </div>
                  {(selectedPanel.doc_json.messages || []).length === 0 ? (
                    <p className="rounded-xl border border-dashed border-white/15 bg-[#0D0F14] p-4 text-center text-xs text-slate-400">
                      {tr(
                        "No messages yet on this slide.",
                        "Belum ada pesan pada slide ini.",
                      )}
                    </p>
                  ) : (
                    <div className="max-h-72 space-y-2 overflow-y-auto pr-1">
                      {(selectedPanel.doc_json.messages || []).map(
                        (m, mIdx) => {
                          const liveSenderName = m.isMe
                            ? tr("Me", "Kamu")
                            : resolvePanelParticipant(
                                characters,
                                m.senderId ||
                                  m.sender ||
                                  selectedPanel.doc_json.contactId,
                                selectedPanel.doc_json.participantNameOverrides,
                              ).display_name;
                          const totalMsgs = (
                            selectedPanel.doc_json.messages || []
                          ).length;
                          return (
                            <div
                              key={m.id || mIdx}
                              className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-white/10 bg-[#0D0F14] p-2.5 text-xs"
                            >
                              <button
                                type="button"
                                onClick={() => {
                                  handleStartEditMessage(mIdx);
                                  setMobileComposerTab("messages");
                                }}
                                className="min-w-0 flex-1 text-left"
                              >
                                <span className="font-semibold text-amber-300">
                                  {liveSenderName}:
                                </span>{" "}
                                <span className="text-slate-200">{m.text}</span>
                              </button>
                              <div className="flex items-center gap-1">
                                <button
                                  type="button"
                                  disabled={mIdx === 0}
                                  onClick={() => handleMoveMessage(mIdx, -1)}
                                  aria-label={tr("Move up", "Geser naik")}
                                  className="inline-flex h-9 w-9 items-center justify-center rounded-lg border border-white/15 bg-[#181C26] disabled:opacity-30"
                                >
                                  <ArrowUp className="h-3.5 w-3.5" />
                                </button>
                                <button
                                  type="button"
                                  disabled={mIdx === totalMsgs - 1}
                                  onClick={() => handleMoveMessage(mIdx, 1)}
                                  aria-label={tr("Move down", "Geser turun")}
                                  className="inline-flex h-9 w-9 items-center justify-center rounded-lg border border-white/15 bg-[#181C26] disabled:opacity-30"
                                >
                                  <ArrowDown className="h-3.5 w-3.5" />
                                </button>
                                {mIdx > 0 ? (
                                  <button
                                    type="button"
                                    onClick={() => handleSplitSlideAt(mIdx)}
                                    aria-label={tr("Split slide here", "Pisah slide di sini")}
                                    className="inline-flex h-9 w-9 items-center justify-center rounded-lg border border-amber-500/40 bg-amber-500/15 text-amber-300"
                                  >
                                    <Scissors className="h-3.5 w-3.5" />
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
                                  aria-label={tr("Delete message", "Hapus pesan")}
                                  className="inline-flex h-9 w-9 items-center justify-center rounded-lg border border-rose-500/35 bg-rose-500/15 text-rose-300"
                                >
                                  <Trash2 className="h-3.5 w-3.5" />
                                </button>
                              </div>
                            </div>
                          );
                        },
                      )}
                    </div>
                  )}
                </div>
              ) : null}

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
                  autoSplitEnabled={autoSplitEnabled}
                  onAutoSplitNarration={handleAutoSplitNarration}
                  pendingCursorOffset={pendingNarrationCursor}
                  onClearPendingCursor={() => setPendingNarrationCursor(null)}
                />
              ) : selectedPanel && selectedPanel.mode === "image" ? (
                <ClassicFase4Inspector
                  seriesId={seriesId}
                  episodeId={episodeId}
                  panel={selectedPanel}
                  onPatchDoc={patchSelectedDoc}
                  onPanelsAdded={(added) => {
                    const mapped = added.map((raw) =>
                      fromServerClassicPanel(raw, aspectRatio),
                    );
                    mapped.forEach((p) => {
                      if (p.panel_uid)
                        knownServerUidsRef.current.add(p.panel_uid);
                    });
                    const next = [...panels, ...mapped];
                    commitPanels(next);
                    if (mapped.length > 0) setSelectedIdx(next.length - 1);
                  }}
                />
              ) : selectedPanel && selectedPanel.mode === "dating" ? (
                <ClassicDatingInspector
                  panel={selectedPanel}
                  cast={characters}
                  onPatchDoc={patchSelectedDoc}
                  onChangeSkin={(nextSkin) =>
                    patchSelectedPanel({ skin: nextSkin })
                  }
                />
              ) : selectedPanel && selectedPanel.mode === "search" ? (
                <ClassicSearchInspector
                  panel={selectedPanel}
                  onPatchDoc={patchSelectedDoc}
                />
              ) : selectedPanel &&
                (selectedPanel.mode === "profile" ||
                  selectedPanel.mode === "story" ||
                  selectedPanel.mode === "story_notes" ||
                  selectedPanel.mode === "live" ||
                  selectedPanel.mode === "inbox" ||
                  selectedPanel.mode === "corpo") ? (
                <div className="rounded-2xl border border-white/10 bg-[#141720] p-4">
                  <ClassicFase6Inspector
                    panel={selectedPanel}
                    cast={characters}
                    onPatchDoc={patchSelectedDoc}
                    onChangeSkin={(nextSkin) =>
                      patchSelectedPanel({ skin: nextSkin })
                    }
                  />
                </div>
              ) : (
                <form
                  ref={composerRef}
                  onSubmit={handleAddMessage}
                  className={
                    workspaceStyles.composerForm +
                    ` space-y-3 rounded-2xl border border-white/10 bg-[#141720] p-4 ${
                      mobileComposerTab !== "messages"
                        ? "hidden md:block"
                        : "block"
                    }`
                  }
                >
                  {/* Mobile compact active-sender chip so author always knows who is speaking */}
                  <div className="flex items-center justify-between gap-2 md:hidden">
                    <span className="text-[11px] text-slate-400">
                      {tr("Sending as:", "Mengirim sebagai:")}{" "}
                      <strong className="text-amber-300">
                        {activeSpeakerKey === "me"
                          ? tr("Me (Right)", "Kamu (Kanan)")
                          : characters.find(
                              (c) => c.char_key === activeSpeakerKey,
                            )?.display_name || activeSpeakerKey}
                      </strong>
                    </span>
                    <button
                      type="button"
                      onClick={() => setMobileComposerTab("contacts")}
                      className="text-[11px] font-semibold text-amber-400 hover:underline"
                    >
                      {tr("Switch", "Ganti")}
                    </button>
                  </div>
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-xs font-semibold text-slate-300">
                      {editingMsgIdx !== null
                        ? `Edit Pesan #${editingMsgIdx + 1}`
                        : insertMsgAt !== null
                          ? "Sisip pesan di posisi " + (insertMsgAt + 1)
                          : tr("Add Message", "Tambah Pesan")}
                    </span>
                    <div className="flex items-center gap-1.5">
                      {editingMsgIdx !== null ? (
                        <button
                          type="button"
                          onClick={handleCancelEditMessage}
                          className="rounded-lg border border-white/15 bg-[#181C26] px-2.5 py-1 text-[10.5px] text-slate-200 hover:bg-white/10"
                        >
                          Batal Edit
                        </button>
                      ) : null}
                      <select
                        value={msgKind}
                        onChange={(e) =>
                          setMsgKind(e.target.value as ClassicChatBubbleKind)
                        }
                        className="rounded-lg border border-white/15 bg-[#181C26] px-2 py-1 text-[11px] text-white"
                      >
                        <option value="text">Teks Normal</option>
                        <option value="separator">
                          Pemisah Waktu / Narasi
                        </option>
                        <option value="voice">Voice Note</option>
                        <option value="typing">Sedang Mengetik (...)</option>
                        <option value="call_pill">Pil Panggilan</option>
                        <option value="unsent">Pesan Ditarik</option>
                      </select>
                    </div>
                  </div>

                  {replyTargetIdx !== null ? (
                    <div className="flex items-center justify-between rounded-lg border border-amber-500/35 bg-amber-500/15 px-2.5 py-1 text-[11px] text-amber-200">
                      <span>Membalas pesan #{replyTargetIdx + 1}</span>
                      <button
                        type="button"
                        aria-label={tr("Cancel reply", "Batal balas")}
                        onClick={() => setReplyTargetIdx(null)}
                      >
                        <X className="h-3.5 w-3.5" />
                      </button>
                    </div>
                  ) : null}

                  <textarea
                    rows={2}
                    value={msgText}
                    onChange={(e) => setMsgText(e.target.value)}
                    placeholder={tr("Type dialogue...", "Ketik dialog...")}
                    onKeyDown={(e) => {
                      if (e.key === "Enter" && !e.shiftKey) {
                        e.preventDefault();
                        composerRef.current?.requestSubmit();
                      }
                    }}
                    className="w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 py-2 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
                  />

                  <div className="flex flex-wrap items-center gap-2">
                    <input
                      value={msgTime}
                      onChange={(e) => setMsgTime(e.target.value)}
                      placeholder="21:15"
                      title="Jam pesan"
                      className="w-16 rounded-xl border border-white/15 bg-[#0D0F14] px-2 py-1.5 text-xs text-white"
                    />
                    <select
                      value={msgBubbleColor}
                      onChange={(e) =>
                        setMsgBubbleColor(
                          e.target.value as "auto" | "blue" | "green" | "gray",
                        )
                      }
                      title="Warna bubble pesan ini"
                      className="rounded-xl border border-white/15 bg-[#181C26] px-2 py-1.5 text-[11px] text-white"
                    >
                      <option value="auto">Warna: Auto</option>
                      <option value="blue">Biru (iMessage)</option>
                      <option value="green">Hijau (SMS/WA)</option>
                      <option value="gray">Abu-abu (Terima)</option>
                    </select>
                    <select
                      aria-label="Status pesan"
                      value={msgStatus}
                      onChange={(e) =>
                        setMsgStatus(e.target.value as typeof msgStatus)
                      }
                      className="rounded-xl border border-white/15 bg-[#181C26] px-2 py-1.5 text-xs text-white"
                    >
                      <option value="sending">Mengirim</option>
                      <option value="sent">Terkirim</option>
                      <option value="delivered">Diterima</option>
                      <option value="read">Dibaca</option>
                    </select>
                    {msgKind === "voice" ? (
                      <input
                        value={voiceDur}
                        onChange={(e) => setVoiceDur(e.target.value)}
                        placeholder="0:14"
                        className="w-16 rounded-xl border border-white/15 bg-[#0D0F14] px-2 py-1.5 text-xs text-white"
                      />
                    ) : null}
                    <label className="inline-flex min-h-[40px] cursor-pointer items-center gap-1 rounded-xl border border-white/15 bg-[#181C26] px-2.5 py-1.5 text-[11px] hover:bg-white/10">
                      <ImagePlus className="h-3.5 w-3.5" />
                      {isUploadingPhoto
                        ? "Mengunggah..."
                        : `Foto (${msgPhotos.length}/6)`}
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
                    {selectedPanel &&
                    ["whatsapp", "ig_dm", "imessage", "imessage_glass"].includes(
                      selectedPanel.skin,
                    ) ? (
                      <button
                        type="button"
                        onClick={() => {
                          const next = !storyReplyEnabled;
                          setStoryReplyEnabled(next);
                          if (next) {
                            setStoryReplyPlatform(
                              selectedPanel.skin === "whatsapp"
                                ? "wa_status"
                                : "ig_story",
                            );
                            if (!storyReplyAuthor) {
                              const primaryChar = resolvePanelParticipant(
                                characters,
                                selectedPanel.doc_json.contactId,
                                selectedPanel.doc_json.participantNameOverrides,
                              );
                              setStoryReplyAuthor(primaryChar.display_name);
                            }
                          }
                        }}
                        className={`inline-flex min-h-[40px] items-center gap-1 rounded-xl border px-2.5 py-1.5 text-[11px] font-semibold transition ${
                          storyReplyEnabled
                            ? "border-amber-500/80 bg-amber-600/20 text-amber-200"
                            : "border-white/15 bg-[#181C26] text-slate-200 hover:bg-white/10"
                        }`}
                      >
                        {tr("Story / Status Reply", "Balas Story / Status")}
                      </button>
                    ) : null}
                    <button
                      type="submit"
                      disabled={isUploadingPhoto || isUploadingStoryReplyImg}
                      className="ml-auto inline-flex min-h-[44px] items-center gap-1 rounded-xl bg-amber-600 px-3.5 text-xs font-semibold text-white hover:bg-amber-500 disabled:opacity-50"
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

                  {/* Story / Status Reply Composer Controls */}
                  {storyReplyEnabled ? (
                    <div className="space-y-2.5 rounded-xl border border-amber-500/30 bg-[#0D0F14] p-3 text-xs">
                      <div className="flex items-center justify-between gap-2">
                        <span className="font-semibold text-amber-300">
                          {tr("Reply to Story / Status", "Balas Story / Status")}
                        </span>
                        <button
                          type="button"
                          onClick={() => setStoryReplyEnabled(false)}
                          className="inline-flex h-8 w-8 items-center justify-center rounded-lg text-slate-400 hover:bg-white/10 hover:text-white"
                          aria-label={tr("Remove story reply", "Hapus balas story")}
                        >
                          <X className="h-3.5 w-3.5" />
                        </button>
                      </div>

                      {/* Platform Toggle */}
                      <div className="grid grid-cols-2 gap-1.5 rounded-lg border border-white/10 bg-[#141720] p-1">
                        {(
                          [
                            { id: "ig_story", label: tr("IG Story", "Story IG") },
                            { id: "wa_status", label: tr("WA Status", "Status WA") },
                          ] as const
                        ).map((plat) => (
                          <button
                            key={plat.id}
                            type="button"
                            onClick={() => setStoryReplyPlatform(plat.id)}
                            className={`min-h-[38px] rounded-md px-2 text-[11px] font-semibold transition ${
                              storyReplyPlatform === plat.id
                                ? "bg-amber-600 text-white"
                                : "text-slate-300 hover:text-white"
                            }`}
                          >
                            {plat.label}
                          </button>
                        ))}
                      </div>

                      {/* 1-Click Cast Picker for Story Owner */}
                      {characters.length > 0 ? (
                        <div className="flex flex-wrap gap-1.5">
                          {characters.map((c) => {
                            const active = storyReplyAuthor === c.display_name;
                            return (
                              <button
                                key={c.char_key}
                                type="button"
                                onClick={() => setStoryReplyAuthor(c.display_name)}
                                className={`min-h-[32px] rounded-full border px-2.5 text-[11px] font-medium transition ${
                                  active
                                    ? "border-amber-400 bg-amber-500/20 text-amber-100"
                                    : "border-white/10 bg-[#1A1E2A] text-slate-300 hover:text-white"
                                }`}
                              >
                                {c.display_name}
                              </button>
                            );
                          })}
                        </div>
                      ) : null}

                      <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
                        <input
                          type="text"
                          value={storyReplyAuthor}
                          onChange={(e) => setStoryReplyAuthor(e.target.value)}
                          placeholder={tr("Story owner name", "Nama pemilik story")}
                          className="min-h-[40px] rounded-lg border border-white/15 bg-[#141720] px-2.5 text-xs text-white outline-none focus:border-amber-500"
                        />
                        <input
                          type="text"
                          value={storyReplyCaption}
                          onChange={(e) => setStoryReplyCaption(e.target.value)}
                          placeholder={tr("Story caption...", "Caption story/status...")}
                          className="min-h-[40px] rounded-lg border border-white/15 bg-[#141720] px-2.5 text-xs text-white outline-none focus:border-amber-500"
                        />
                      </div>

                      {/* Optional Image + 6 Background Presets */}
                      <div className="flex flex-wrap items-center gap-2">
                        <label className="inline-flex min-h-[38px] cursor-pointer items-center gap-1.5 rounded-lg border border-white/15 bg-[#1A1E2A] px-2.5 text-[11px] font-medium text-slate-200 hover:bg-white/10">
                          <ImagePlus className="h-3.5 w-3.5 text-amber-400" />
                          {isUploadingStoryReplyImg
                            ? tr("Uploading...", "Mengunggah...")
                            : storyReplyImageUrl
                              ? tr("Replace Thumbnail", "Ganti Foto")
                              : tr("Thumbnail Photo", "Foto Thumbnail")}
                          <input
                            type="file"
                            accept="image/*"
                            className="hidden"
                            onChange={(e) => {
                              void handleUploadStoryReplyImage(e.target.files?.[0]);
                              e.target.value = "";
                            }}
                          />
                        </label>
                        {storyReplyImageUrl ? (
                          <button
                            type="button"
                            onClick={() => setStoryReplyImageUrl("")}
                            className="min-h-[38px] rounded-lg border border-rose-500/35 bg-rose-500/10 px-2.5 text-[11px] font-semibold text-rose-300"
                          >
                            {tr("Clear Photo", "Hapus Foto")}
                          </button>
                        ) : null}
                        <div className="flex flex-wrap items-center gap-1.5">
                          {CLASSIC_STORY_BG_PRESETS.map((preset) => (
                            <button
                              key={preset.id}
                              type="button"
                              title={isId ? preset.label : preset.labelEn}
                              aria-label={isId ? preset.label : preset.labelEn}
                              onClick={() => setStoryReplyBgPreset(preset.id)}
                              style={{ background: preset.gradient }}
                              className={`h-7 w-7 rounded-full border-2 transition ${
                                storyReplyBgPreset === preset.id
                                  ? "border-amber-400 scale-110"
                                  : "border-white/20 opacity-80 hover:opacity-100"
                              }`}
                            />
                          ))}
                        </div>
                      </div>
                    </div>
                  ) : null}

                  {msgPhotos.length > 0 ? (
                    <div className="flex flex-wrap gap-2 pt-1">
                      {msgPhotos.map((p, pIdx) => (
                        <div
                          key={p + pIdx}
                          className="relative h-12 w-12 overflow-hidden rounded-lg border border-white/15"
                        >
                          <img
                            src={resolveMediaUrl(p)}
                            alt={`Lampiran ${pIdx + 1}`}
                            className="h-full w-full object-cover"
                          />
                          <button
                            type="button"
                            onClick={() =>
                              setMsgPhotos((prev) =>
                                prev.filter((_, i) => i !== pIdx),
                              )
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

              {showSettings && (
                <div
                  className={
                    workspaceStyles.drawer +
                    " " +
                    workspaceStyles.settingsDrawer
                  }
                  role="dialog"
                  aria-label="Gaya dan pengaturan"
                >
                  <div className={workspaceStyles.drawerHead}>
                    Gaya dan pengaturan
                    <button
                      className={workspaceStyles.toolbarButton}
                      onClick={() => setShowSettings(false)}
                    >
                      Tutup
                    </button>
                  </div>
                  <EpisodeMusicPanel episodeId={episodeId} />
                  {selectedPanel ? (
                    <ClassicChatAppearancePanel
                      panel={selectedPanel}
                      aspectRatio={aspectRatio}
                      isAuthorPro={isAuthorPro}
                      watermarkText={watermarkText}
                      autoSplitEnabled={autoSplitEnabled}
                      carryOverMode={carryOverMode}
                      defaultWaWallpaperUrl={defaultWaWallpaperUrl}
                      defaultEmojiStyle={defaultEmojiStyle}
                      onChangeEmojiStyle={handleChangeEmojiStyle}
                      onChangeSkin={(nextSkin) =>
                        patchSelectedPanel({ skin: nextSkin })
                      }
                      onChangeTheme={(nextTheme) =>
                        patchSelectedPanel({ theme: nextTheme })
                      }
                      onChangeAspectRatio={(r) => {
                        setAspectRatio(r);
                        const lockedAll = panels.map((p) => ({
                          ...p,
                          aspect_ratio: r,
                          needs_rerender: true,
                        }));
                        commitPanels(lockedAll, r);
                        toast.success(
                          `Rasio episode dikunci seragam (${r}) ke semua slide.`,
                        );
                      }}
                      onPatchDoc={patchSelectedDoc}
                      onChangeWatermarkText={(val) => {
                        setWatermarkText(val);
                        patchSelectedDoc({ watermarkText: val });
                      }}
                      onToggleAutoSplit={setAutoSplitEnabled}
                      onChangeCarryOver={setCarryOverMode}
                      onUploadWallpaper={handleUploadSlideWallpaper}
                      onUploadDefaultWaWallpaper={async (file) => {
                        await handleUploadDefaultWaWallpaper(file);
                      }}
                      onClearDefaultWaWallpaper={() =>
                        handleChangeDefaultWaWallpaper("")
                      }
                    />
                  ) : null}
                  {/* Slide Properties, Skin, Status Bar, Clone & Watermark */}
                  {selectedPanel ? (
                    <section className="space-y-3 rounded-2xl border border-white/10 bg-[#141720] p-4">
                      <div className="flex items-center justify-between">
                        <span className="text-xs font-semibold text-slate-300">
                          Skin & Tampilan Slide
                        </span>
                        <button
                          type="button"
                          onClick={handleApplyCloneFromPrevSlide}
                          className="inline-flex min-h-[36px] items-center gap-1 rounded-lg border border-white/15 bg-[#181C26] px-2.5 text-[10.5px] font-semibold text-slate-200 hover:bg-white/10"
                        >
                          <Copy className="h-3 w-3" /> Clone Slide Sebelumnya
                        </button>
                      </div>

                      <div className="flex flex-wrap gap-1.5">
                        {(
                          [
                            {
                              id: "chat",
                              label: "Chat",
                              skin: "imessage_glass",
                            },
                            { id: "post", label: "Post", skin: "twitter" },
                            { id: "narration", label: "Narasi", skin: "paper" },
                            {
                              id: "lockscreen",
                              label: "Lock",
                              skin: "ios_lockscreen",
                            },
                            { id: "call", label: "Call", skin: "ios_audio" },
                            {
                              id: "image",
                              label: "Foto/Cover",
                              skin: "upload_image",
                            },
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
                                    : mTab.skin,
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
                                  selectedPanel.sort_order,
                                );
                                patchSelectedPanel({
                                  mode: starter.mode,
                                  skin: starter.skin,
                                  aspect_ratio: aspectRatio,
                                  doc_json: {
                                    ...starter.doc_json,
                                    ...selectedPanel.doc_json,
                                    statusBar:
                                      selectedPanel.doc_json.statusBar ||
                                      starter.doc_json.statusBar,
                                    watermarkText:
                                      selectedPanel.doc_json.watermarkText ||
                                      starter.doc_json.watermarkText,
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
                                ? "border-amber-500 bg-amber-600/20 text-amber-200"
                                : "border-white/10 bg-black/30 text-slate-400"
                            }`}
                          >
                            {mTab.label}
                          </button>
                        ))}
                      </div>

                      <div className="grid grid-cols-2 gap-2">
                        <select
                          aria-label="Gaya slide"
                          value={selectedPanel.skin}
                          onChange={(e) =>
                            patchSelectedPanel({ skin: e.target.value })
                          }
                          className="rounded-xl border border-white/10 bg-[#151822] px-2.5 py-2 text-xs text-white"
                        >
                          {!skinOptions.some((s) => s.id === selectedPanel.skin) && (
                            <option value={selectedPanel.skin}>{selectedPanel.skin}</option>
                          )}
                          {skinOptions.map((s) => (
                            <option key={s.id} value={s.id}>
                              {s.label}
                            </option>
                          ))}
                        </select>

                        <button
                          type="button"
                          onClick={() =>
                            patchSelectedPanel({
                              theme:
                                selectedPanel.theme === "dark"
                                  ? "light"
                                  : "dark",
                            })
                          }
                          className="inline-flex items-center justify-center gap-1.5 rounded-xl border border-white/10 bg-black/30 px-2.5 py-2 text-xs"
                        >
                          {selectedPanel.theme === "dark" ? (
                            <>
                              <Moon className="h-3.5 w-3.5 text-amber-300" />{" "}
                              Mode Gelap
                            </>
                          ) : (
                            <>
                              <Sun className="h-3.5 w-3.5 text-amber-300" />{" "}
                              Mode Terang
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
                            commitPanels(lockedAll, r);
                            toast.success(
                              `Rasio episode dikunci seragam (${r}) ke semua slide.`,
                            );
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
                                e.target
                                  .value as keyof typeof STATUS_BAR_PRESETS
                              ];
                            if (preset)
                              patchSelectedDoc({ statusBar: { ...preset } });
                          }}
                          className="rounded-xl border border-white/10 bg-[#151822] px-2.5 py-2 text-xs text-white"
                        >
                          <option value="">Preset Status Bar...</option>
                          <option value="pagi_0941">Pagi · 09:41 · 100%</option>
                          <option value="malam_2115">
                            Malam · 21:15 · Wi-Fi
                          </option>
                          <option value="tengah_malam_2359">
                            Larut · 23:59 · 34%
                          </option>
                          <option value="lowbat_07">Lowbat · 01:42 · 7%</option>
                        </select>
                      </div>

                      {/* Custom iFake Status Bar Additional Settings */}
                      {(() => {
                        const sb =
                          selectedPanel.doc_json.statusBar ??
                          STATUS_BAR_PRESETS.malam_2115;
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
                                  toast.success(
                                    `Status bar (${sb.time || "21:15"}) disinkronkan ke seluruh slide.`,
                                  );
                                }}
                                className="text-[10px] font-bold text-amber-300 hover:underline"
                              >
                                Sinkron ke Semua Slide
                              </button>
                            </div>
                            <div className="grid grid-cols-3 gap-1.5">
                              <input
                                value={sb.time || "21:15"}
                                onChange={(e) =>
                                  patchSB({ time: e.target.value })
                                }
                                placeholder="Jam (21:47)"
                                className="rounded-lg border border-white/10 bg-black/40 px-2 py-1 text-white"
                              />
                              <input
                                value={sb.carrier || ""}
                                onChange={(e) =>
                                  patchSB({ carrier: e.target.value })
                                }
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
                                    battery: Math.max(
                                      0,
                                      Math.min(
                                        100,
                                        Number(e.target.value) || 0,
                                      ),
                                    ),
                                  })
                                }
                                placeholder="Baterai %"
                                className="rounded-lg border border-white/10 bg-black/40 px-2 py-1 text-white"
                              />
                            </div>
                            <div className="grid grid-cols-3 gap-1.5">
                              <select
                                value={sb.network || "Wi-Fi"}
                                onChange={(e) =>
                                  patchSB({ network: e.target.value as any })
                                }
                                className="rounded-lg border border-white/10 bg-[#151822] px-2 py-1 text-white"
                              >
                                <option value="5G">5G</option>
                                <option value="LTE">LTE / 4G</option>
                                <option value="Wi-Fi">Wi-Fi</option>
                              </select>
                              <select
                                value={sb.signalBars ?? 4}
                                onChange={(e) =>
                                  patchSB({
                                    signalBars: Number(e.target.value),
                                  })
                                }
                                className="rounded-lg border border-white/10 bg-[#151822] px-2 py-1 text-white"
                              >
                                <option value={4}>Sinyal 4/4</option>
                                <option value={3}>Sinyal 3/4</option>
                                <option value={2}>Sinyal 2/4</option>
                                <option value={1}>Sinyal 1/4</option>
                                <option value={0}>Tanpa Sinyal</option>
                              </select>
                              <select
                                value={
                                  selectedPanel.doc_json.messageArea ||
                                  "imessage"
                                }
                                onChange={(e) =>
                                  patchSelectedDoc({
                                    messageArea: e.target.value as
                                      "imessage" | "sms",
                                  })
                                }
                                className="rounded-lg border border-white/10 bg-[#151822] px-2 py-1 text-white"
                              >
                                <option value="imessage">
                                  iMessage (Biru)
                                </option>
                                <option value="sms">
                                  Text Message / SMS (Hijau)
                                </option>
                              </select>
                            </div>
                            <div className="flex flex-wrap items-center gap-3 pt-0.5 text-slate-300">
                              <label className="inline-flex items-center gap-1 cursor-pointer">
                                <input
                                  type="checkbox"
                                  checked={sb.showBatteryPercent !== false}
                                  onChange={(e) =>
                                    patchSB({
                                      showBatteryPercent: e.target.checked,
                                    })
                                  }
                                />
                                <span>Tampil % Baterai</span>
                              </label>
                              <label className="inline-flex items-center gap-1 cursor-pointer">
                                <input
                                  type="checkbox"
                                  checked={Boolean(sb.airplaneMode)}
                                  onChange={(e) =>
                                    patchSB({ airplaneMode: e.target.checked })
                                  }
                                />
                                <span>Mode Pesawat</span>
                              </label>
                              <label className="inline-flex items-center gap-1 cursor-pointer">
                                <input
                                  type="checkbox"
                                  checked={Boolean(sb.bluetooth)}
                                  onChange={(e) =>
                                    patchSB({ bluetooth: e.target.checked })
                                  }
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
                          onChange={(e) =>
                            patchSelectedDoc({ groupName: e.target.value })
                          }
                          placeholder="Nama grup chat..."
                          className="w-full rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
                        />
                      ) : null}

                      {selectedPanel.mode === "chat" && (
                        <label className="block text-xs text-slate-300">
                          Wallpaper chat (URL gambar)
                          <input
                            value={String(
                              selectedPanel.doc_json.wallpaperUrl || "",
                            )}
                            onChange={(e) =>
                              patchSelectedDoc({ wallpaperUrl: e.target.value })
                            }
                            className="mt-2 w-full rounded-xl border border-white/10 bg-black/30 px-3 py-2"
                          />
                        </label>
                      )}
                      <div>
                        <label className="mb-1 block text-[11px] text-slate-400">
                          Watermark Bawah Slide (maks 48)
                        </label>
                        <input
                          value={watermarkText}
                          onChange={(e) =>
                            setWatermarkText(e.target.value.slice(0, 48))
                          }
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
                        Template Seri ({panelTemplates.length}/12)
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
                        className="inline-flex min-h-[40px] items-center gap-1 rounded-xl border border-amber-500/45 bg-amber-600/20 px-3 text-xs font-semibold text-amber-200 hover:bg-amber-600/30 disabled:opacity-40"
                        title="Simpan panel ini ke pustaka template seri"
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
                              className="min-w-0 flex-1 text-left hover:text-amber-300"
                            >
                              <div className="truncate font-semibold text-white">
                                {tpl.name}
                              </div>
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
                        Simpan susunan chat, profil, atau email favorit biar
                        bisa dipakai ulang 1-klik.
                      </p>
                    )}
                  </section>
                </div>
              )}
            </aside>
          </div>
        )}

        {/* Confirm Delete Modal (Slide / Message) */}
        {confirmDelete ? (
          <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4">
            <div className="w-full max-w-sm space-y-4 rounded-2xl border border-white/15 bg-[#151822] p-5">
              <h2 className="text-sm font-bold text-white">
                Konfirmasi Hapus{" "}
                {confirmDelete.kind === "slide" ? "Slide" : "Pesan"}
              </h2>
              <p className="text-xs text-slate-300 leading-relaxed">
                Yakin ingin menghapus <strong>{confirmDelete.label}</strong>?
                Tindakan ini masih bisa di-Undo dengan Ctrl+Z sebelum reload.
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
          <div
            role="dialog"
            aria-modal="true"
            aria-label={tr("Quick Paste Script & Outline", "Quick Paste Naskah & Outline")}
            className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4"
            onClick={(e) => {
              if (e.target === e.currentTarget) setShowOutlineDrawer(false);
            }}
          >
            <div className="w-full max-w-lg space-y-3 rounded-2xl border border-white/10 bg-[#141720] p-5">
              <div className="flex items-center justify-between">
                <h2 className="flex items-center gap-2 text-sm font-semibold text-white">
                  <FileText className="h-4 w-4 text-amber-400" /> Quick Paste
                  Naskah & Outline
                </h2>
                <button
                  type="button"
                  aria-label={tr("Close", "Tutup")}
                  onClick={() => setShowOutlineDrawer(false)}
                  className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/15 bg-[#181C26] text-slate-200 hover:bg-white/10"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>
              <p className="text-xs text-slate-400">
                Tempel dialog format <code>Tokoh: teks</code> (gunakan{" "}
                <code>Kamu:</code> untuk bubble kanan). Otomatis dipecah menjadi
                beberapa slide carousel!
              </p>
              <textarea
                rows={8}
                autoFocus
                value={outlineDraft}
                onChange={(e) => setOutlineDraft(e.target.value)}
                placeholder={
                  "Raka: Kamu masih di kampus?\nKamu: Masih ngerjain tugas.\nRaka: Tunggu di lobby, aku jemput."
                }
                className="w-full rounded-xl border border-white/15 bg-[#0D0F14] p-3 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
              />
              <div className="flex items-center justify-between">
                <label className="flex items-center gap-2 text-xs text-slate-300">
                  Pesan / slide:
                  <input
                    type="number"
                    min={1}
                    max={20}
                    value={outlineChunkSize}
                    onChange={(e) =>
                      setOutlineChunkSize(Number(e.target.value) || 6)
                    }
                    className="w-16 rounded-lg border border-white/15 bg-[#0D0F14] px-2 py-1 text-xs"
                  />
                </label>
                <button
                  type="button"
                  onClick={handleImportOutline}
                  className="min-h-[44px] rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white hover:bg-amber-500"
                >
                  Buat Slide Otomatis
                </button>
              </div>
            </div>
          </div>
        ) : null}

        {/* Cast Add / Edit Live Modal */}
        {showCastModal ? (
          <div
            role="dialog"
            aria-modal="true"
            aria-label={castFormKey ? "Edit Tokoh Live Cast" : "Tambah Tokoh Baru"}
            className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4"
            onClick={(e) => {
              if (e.target === e.currentTarget) setShowCastModal(false);
            }}
          >
            <form
              onSubmit={handleSaveCharacterModal}
              className="w-full max-w-md space-y-3 rounded-2xl border border-white/10 bg-[#141720] p-5"
            >
              <div className="flex items-center justify-between">
                <h2 className="text-sm font-semibold text-white">
                  {castFormKey ? "Edit Tokoh Live Cast" : "Tambah Tokoh Baru"}
                </h2>
                <button
                  type="button"
                  aria-label={tr("Close", "Tutup")}
                  onClick={() => setShowCastModal(false)}
                  className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/15 bg-[#181C26] text-slate-200 hover:bg-white/10"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>
              <input
                autoFocus
                value={castName}
                onChange={(e) => setCastName(e.target.value)}
                placeholder="Nama tokoh (mis. Raka)"
                className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
              />
              <input
                value={castHandle}
                onChange={(e) => setCastHandle(e.target.value)}
                placeholder="@handle (mis. raka_p)"
                className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-base text-white outline-none focus:border-amber-500 sm:text-xs"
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
                  className="min-h-[44px] rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white hover:bg-amber-500"
                >
                  Simpan Live Cast
                </button>
              </div>
            </form>
          </div>
        ) : null}

        {/* Interactive Reader Preview (Test Read) Modal */}
        {showQcCarousel && panels.length > 0 ? (
          <div
            role="dialog"
            aria-modal="true"
            aria-label={tr("Reader Preview (Test Read)", "Pratinjau Pembaca (Coba Baca)")}
            className="fixed inset-0 z-50 flex flex-col items-center justify-center bg-black/85 p-4 backdrop-blur-xs"
          >
            <div className="mb-3 flex w-full max-w-[540px] items-center justify-between text-white">
              <div>
                <h2 className="text-sm font-bold">
                  {tr("Reader Preview (Test Read)", "Pratinjau Pembaca (Coba Baca)")}
                </h2>
                <p className="text-[11px] text-slate-300">
                  Slide {Math.min(qcIdx + 1, panels.length)} / {panels.length} ·{" "}
                  {tr("Rendered reader output (use arrow keys)", "Hasil render pembaca (gunakan panah kiri/kanan)")}
                </p>
              </div>
              <button
                type="button"
                aria-label={tr("Close preview", "Tutup pratinjau")}
                onClick={() => setShowQcCarousel(false)}
                className="rounded-lg bg-white/10 p-2 text-white hover:bg-white/20"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="relative flex w-full max-w-[540px] items-center justify-center">
              {qcRendering ? (
                <p className="p-8 text-sm text-slate-300">
                  {tr("Rendering 1080px slides for reader preview...", "Merender gambar 1080px untuk pratinjau pembaca...")}
                </p>
              ) : qcImages[qcIdx] ? (
                <img
                  src={qcImages[qcIdx]}
                  alt={tr(`Rendered slide ${qcIdx + 1}`, `Hasil render slide ${qcIdx + 1}`)}
                  className="max-h-[68dvh] max-w-full rounded-2xl border border-white/20 object-contain"
                />
              ) : (
                <p role="alert" className="p-8 text-sm text-rose-300">
                  {qcError || tr("Rendered slide preview is not available yet.", "Gambar render belum tersedia.")}
                </p>
              )}
            </div>

            {panels.length > 1 && panels.length <= 24 ? (
              <div className="mt-3 flex flex-wrap items-center justify-center gap-1.5">
                {panels.map((_, i) => (
                  <button
                    key={i}
                    type="button"
                    aria-label={`Slide ${i + 1}`}
                    onClick={() => setQcIdx(i)}
                    className={`h-2 rounded-full transition-all ${
                      i === qcIdx ? "w-5 bg-amber-400" : "w-2 bg-white/30 hover:bg-white/60"
                    }`}
                  />
                ))}
              </div>
            ) : null}

            <div className="mt-3 flex items-center gap-3">
              <button
                type="button"
                onClick={() => setQcIdx((i) => Math.max(0, i - 1))}
                disabled={qcIdx <= 0}
                className="inline-flex items-center gap-1 rounded-xl border border-white/15 bg-white/10 px-4 py-2 text-xs font-semibold text-white disabled:opacity-35"
              >
                <ChevronLeft className="h-4 w-4" />
                {tr("Previous", "Sebelumnya")}
              </button>
              <span className="text-xs font-bold tabular-nums text-slate-200">
                {Math.min(qcIdx + 1, panels.length)} / {panels.length}
              </span>
              <button
                type="button"
                onClick={() =>
                  setQcIdx((i) => Math.min(panels.length - 1, i + 1))
                }
                disabled={qcIdx >= panels.length - 1}
                className="inline-flex items-center gap-1 rounded-xl border border-white/15 bg-white/10 px-4 py-2 text-xs font-semibold text-white disabled:opacity-35"
              >
                {tr("Next", "Berikutnya")}
                <ChevronRight className="h-4 w-4" />
              </button>
            </div>
            <div className="mt-3 flex flex-wrap justify-center gap-2">
              <button
                type="button"
                className="rounded-xl border border-white/20 px-4 py-2.5 text-xs hover:bg-white/10"
                disabled={qcRendering}
                onClick={() => {
                  setSelectedIdx(qcIdx);
                  setActiveStudioTab("editor");
                  setShowQcCarousel(false);
                  setShowMessages(true);
                }}
              >
                {tr("Fix typo / edit this slide", "Tandai typo / edit slide ini")}
              </button>
              <button
                type="button"
                className="rounded-xl border border-white/20 px-4 py-2.5 text-xs hover:bg-white/10"
                disabled={qcRendering}
                onClick={() => {
                  setShowQcCarousel(false);
                  setActiveStudioTab("editor");
                  handleInsertEmptyAfter(qcIdx, "chat");
                }}
              >
                {tr("Insert slide after this", "Sisip slide setelah ini")}
              </button>
            </div>
          </div>
        ) : null}

        {/* Visual Tambah Slide Picker Modal (12 Iconic Cards + Multi-Image + 30+ Extra Skins) */}
        <ClassicSlidePickerModal
          open={showSlidePicker}
          onClose={() => setShowSlidePicker(false)}
          onSelectCard={handleSelectQuickCard}
          onSelectAnySkin={handleSelectAnySkin}
          onSelectMultiImages={handleUploadMultiImageSlides}
          onOpenQuickScript={() => setActiveStudioTab("script")}
          isUploadingImages={isUploadingMultiImages}
        />

        {/* Unified Cast Import Modal (Fase 3.2) */}
        {seriesId > 0 ? (
          <UnifiedCastImportModal
            open={showCastImportModal}
            onClose={() => setShowCastImportModal(false)}
            mode="classic"
            themeVariant="obsidian"
            seriesId={seriesId}
            currentClassicCharacters={characters}
            onImportedClassic={(nextChars, summary) => {
              setCharacters(nextChars);
              if (nextChars.length > 0 && activeSpeakerKey === "me") {
                setActiveSpeakerKey(nextChars[0].char_key);
              }
              toast.success(
                tr(
                  `${summary.importedCount} character(s) imported, ${summary.skippedCount} skipped.`,
                  `${summary.importedCount} tokoh diimpor, ${summary.skippedCount} dilewati.`,
                ),
              );
            }}
          />
        ) : null}

        {/* Safe JSON Backup & Atomic Restore Modal (Fase 3.4) */}
        <ClassicBackupRestoreModal
          open={showBackupModal}
          onClose={() => setShowBackupModal(false)}
          episodeId={episodeId}
          aspectRatio={aspectRatio}
          currentPanelCount={panels.length}
          onRestored={handleRestoredFromBackup}
        />

        {/* Mobile Bottom 4-Tab Bar (<768px) */}
        <nav
          aria-label="Navigasi bawah Classic Studio"
          className="fixed inset-x-0 bottom-0 z-40 flex items-center justify-around border-t border-white/10 bg-[#12151E]/95 px-2 py-1.5 backdrop-blur md:hidden"
        >
          {(
            [
              { id: "profil", label: tr("Profile", "Profil & POV"), icon: Users },
              { id: "script", label: tr("Script", "Tulis Cepat"), icon: FileText },
              { id: "editor", label: "Editor", icon: SlidersHorizontal },
              { id: "slides", label: tr("Grid", "Deretan"), icon: LayoutGrid },
            ] as const
          ).map((item) => {
            const Icon = item.icon;
            const active = activeStudioTab === item.id;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => setActiveStudioTab(item.id)}
                className={`flex min-h-[44px] flex-1 flex-col items-center justify-center gap-0.5 rounded-xl py-1 text-[10.5px] font-semibold transition ${
                  active ? "text-amber-400" : "text-slate-400"
                }`}
              >
                <Icon className="h-4 w-4" />
                <span>{item.label}</span>
              </button>
            );
          })}
        </nav>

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
              defaultWaWallpaperUrl={defaultWaWallpaperUrl}
              defaultEmojiStyle={defaultEmojiStyle}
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
