"use client";

import React, { useCallback, useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import {
  ArrowLeft,
  Heart,
  MessageSquare,
  Lock,
  Coins,
  Sun,
  Moon,
  ChevronLeft,
  ChevronRight,
  Send,
  Trash2,
  X,
  RotateCcw,
} from "lucide-react";
import { toast } from "sonner";
import { ClassicAuRenderer } from "@/components/reader/classic-au-renderer";
import { ClassicCarouselReader } from "@/components/reader/ClassicCarouselReader";
import { ModernPhonePlayer } from "@/components/reader/modern-phone-player";
import { ModernExternalWrapper } from "@/components/reader/modern-external-wrapper";
import { EpisodeBackgroundMusic } from "@/components/reader/episode-background-music";
import { UserNameplate } from "@/components/shared/user-nameplate";
import {
  apiDelete,
  apiGet,
  apiPost,
  apiPut,
  applyMediaFallbackOnError,
  parseJsonSafe,
  resolveMediaUrl,
} from "@/lib/api-client";
import {
  buildEpisodeReadHref,
  findEpisodeIndex,
  readerFormatLabel,
  shouldRenderModernPlayer,
} from "@/lib/reader-logic";
import { useAuthStore } from "@/lib/auth-store";
import { characterList } from "@/lib/modern-document";
import { useThemeStore } from "@/lib/theme-store";

interface ReadingViewProps {
  seriesParam?: string;
  episodeParam?: string;
}

export function ReadingView({
  seriesParam: propSeries,
  episodeParam: propEpisode,
}: ReadingViewProps) {
  const params = useParams();
  const router = useRouter();

  const seriesParam = String(
    propSeries ?? params?.id ?? params?.seriesId ?? ""
  );
  const episodeParam = String(
    propEpisode ?? params?.episode ?? params?.episodeId ?? ""
  );

  const { user, isInitialized, refreshProfile } = useAuthStore();
  const [loadError, setLoadError] = useState<string | null>(null);
  const tokens = useThemeStore((s) => s.tokens);

  const [episode, setEpisode] = useState<any>(null);
  const [pages, setPages] = useState<any[]>([]);
  const [previewPages, setPreviewPages] = useState<any[]>([]);
  const [auType, setAuType] = useState<string>("classic");
  const [phoneConfig, setPhoneConfig] = useState<any>({});
  const [auScript, setAuScript] = useState<any>(null);
  const [modernPasscodeRequired, setModernPasscodeRequired] = useState(false);
  const [legacyPasscodeRequired, setLegacyPasscodeRequired] = useState(false);
  const [characters, setCharacters] = useState<any[]>([]);
  const [isLocked, setIsLocked] = useState<boolean>(false);
  const [isUnlocking, setIsUnlocking] = useState<boolean>(false);
  const [showUnlockConfirm, setShowUnlockConfirm] = useState<boolean>(false);
  const [reloadNonce, setReloadNonce] = useState<number>(0);
  const [isLiked, setIsLiked] = useState<boolean>(false);
  const [likeCount, setLikeCount] = useState<number>(0);
  const [allEpisodes, setAllEpisodes] = useState<any[]>([]);
  const [seriesSlugMeta, setSeriesSlugMeta] = useState<string>("");
  const [initialPanelUid, setInitialPanelUid] = useState<string | null>(null);
  const [savedCarouselPage, setSavedCarouselPage] = useState<number | null>(null);
  const [carouselVersion, setCarouselVersion] = useState(0);
  const [isLoading, setIsLoading] = useState<boolean>(true);
  const trackedView = useRef("");
  const [readerDarkOverride, setReaderDarkOverride] = useState<boolean | null>(
    null
  );
  const [showClassicRestartModal, setShowClassicRestartModal] = useState(false);

  // Music Player state
  const [isBookmarked, setIsBookmarked] = useState(false);
  const externalReadBusy = useRef<string | null>(null);
  const externalReadRefreshes = useRef(0);
  const externalReadContext = useRef("");

  useEffect(() => {
    if (isLoading || !episode?.id || isLocked || modernPasscodeRequired || legacyPasscodeRequired || episode.modern_source_type === "external_link") return;
    const key = `${episode.id}:${user?.id ?? "guest"}`;
    if (trackedView.current === key) return;
    trackedView.current = key;
    void apiPost("track/view", { episode_id: Number(episode.id) });
  }, [isLoading, episode?.id, episode?.modern_source_type, isLocked, modernPasscodeRequired, legacyPasscodeRequired, user?.id]);

  // Comment Drawer state
  const [showComments, setShowComments] = useState(false);
  const [comments, setComments] = useState<any[]>([]);
  const [commentText, setCommentText] = useState("");
  const [isPostingComment, setIsPostingComment] = useState(false);

  const actualSeriesId = Number(
    episode?.series_id || (Number(seriesParam) ? Number(seriesParam) : 0)
  );
  const actualEpisodeId = Number(
    episode?.id || (Number(episodeParam) ? Number(episodeParam) : 0)
  );
  const seriesSlug = seriesSlugMeta || episode?.series?.slug || seriesParam;

  const classicScrollKey = `au_classic_state_${actualSeriesId || seriesParam}_${actualEpisodeId || episodeParam}`;

  const externalReaderKey = `${user?.id ?? "guest"}:${seriesParam}:${episodeParam}`;
  const externalRequestKey = `${externalReaderKey}:${episode?.external_read_token ?? ""}`;
  externalReadContext.current = externalRequestKey;
  useEffect(() => { externalReadRefreshes.current = 0; }, [externalReaderKey]);
  useEffect(() => {
    let cancelled = false;
    if (user && actualSeriesId) void apiGet<any>(`reader/bookmarks/${actualSeriesId}/check`).then((response) => {
      if (!cancelled && response.success) setIsBookmarked(Boolean(response.data?.bookmarked));
    });
    return () => { cancelled = true; };
  }, [user?.id, actualSeriesId]);

  useEffect(() => {
    if (!seriesParam || !episodeParam || !isInitialized) return;
    let mounted = true;

    async function loadEpisode() {
      setIsLoading(true);
      setLoadError(null);
      setIsLocked(false);
      setEpisode(null);
      setPages([]);
      setPreviewPages([]);
      setAuScript(null);
      setPhoneConfig({});
      setModernPasscodeRequired(false);
      setLegacyPasscodeRequired(false);
      setCharacters([]);
      setSavedCarouselPage(null);
      const readEpEndpoint = `reader/series/${seriesParam}/episodes/${episodeParam}`;
      const listEpEndpoint = `reader/series/${seriesParam}/episodes`;

      const [epRes, listRes] = await Promise.all([
        apiGet(readEpEndpoint, undefined, { forceRefresh: true }),
        apiGet(listEpEndpoint, { per_page: 100 }, { forceRefresh: true }),
      ]);

      if (!mounted) return;

      if (listRes.success) {
        const list = Array.isArray(listRes.data)
          ? listRes.data
          : Array.isArray(listRes.data?.episodes)
          ? listRes.data.episodes
          : [];
        setAllEpisodes(list);
      }

      if (
        epRes.statusCode === 402 ||
        epRes.statusCode === 403 ||
        epRes.data?.locked ||
        epRes.data?.is_locked
      ) {
        const payload = epRes.data ?? {};
        const epObj = payload.episode ?? payload;
        setIsLocked(true);
        setEpisode(epObj ?? { id: actualEpisodeId || episodeParam });
        if (payload.series_slug || payload.series?.slug || epObj?.series?.slug) {
          setSeriesSlugMeta(
            String(payload.series_slug || payload.series?.slug || epObj?.series?.slug)
          );
        }
        setAuType(
          String(
            payload.au_type ||
              epObj?.au_type ||
              payload.series?.au_type ||
              epObj?.series?.au_type ||
              "classic"
          )
        );
        if (Array.isArray(payload.preview_pages)) {
          setPreviewPages(payload.preview_pages);
        }
        setIsLoading(false);
        return;
      }

      if (epRes.success && epRes.data) {
        const payload = epRes.data;
        const epObj = payload.episode ?? payload;
        const lockedFlag = Boolean(
          payload.locked ??
            payload.is_locked ??
            epObj.locked ??
            epObj.is_locked
        );
        const isExternal = (payload.modern_source_type ?? epObj.modern_source_type) === "external_link";
        setEpisode({ ...epObj,
          music_path: payload.music_path ?? epObj.music_path ?? epObj.music_url,
          music_title: payload.music_title ?? epObj.music_title,
          modern_source_type: payload.modern_source_type ?? epObj.modern_source_type,
          external_url: payload.external_url,
          external_domain: payload.external_domain,
          external_embeddable: payload.external_embeddable,
          external_review_status: payload.external_review_status ?? epObj.external_review_status,
          external_revision: payload.external_revision ?? epObj.external_revision,
          external_read_token: payload.external_read_token,
        });
        if (payload.series_slug || payload.series?.slug || epObj?.series?.slug) {
          setSeriesSlugMeta(
            String(payload.series_slug || payload.series?.slug || epObj?.series?.slug)
          );
        }
        setIsLocked(lockedFlag);
        setPreviewPages(
          lockedFlag && Array.isArray(payload.preview_pages)
            ? payload.preview_pages
            : []
        );
        const requiresLegacyPin = payload.legacy_passcode_required === true;
        const requiresPin = requiresLegacyPin || payload.modern_passcode_required === true;
        setModernPasscodeRequired(requiresPin);
        setLegacyPasscodeRequired(requiresLegacyPin);
        const payloadPages = Array.isArray(payload.pages) ? payload.pages : [];
        const epObjPages = Array.isArray(epObj.pages) ? epObj.pages : [];
        const epPages = requiresPin ? [] : payloadPages.length > 0 ? payloadPages : epObjPages;
        setPages(epPages);
        setAuType(
          String(
            payload.au_type ||
              epObj.au_type ||
              payload.series?.au_type ||
              "classic"
          ).toLowerCase()
        );
        const modernDocument = parseJsonSafe<any>(payload.modern_document ?? epObj.modern_document, null);
        setPhoneConfig(parseJsonSafe(modernDocument?.phone ?? payload.phone_config ?? epObj.phone_config, {}));
        setAuScript(requiresPin ? {} : parseJsonSafe(modernDocument?.script ?? payload.au_script ?? epObj.au_script, {}));
        setCharacters(
          parseJsonSafe(
            payload.characters ??
              epObj.characters ??
              payload.series?.characters,
            []
          )
        );
        setIsLiked(Boolean(payload.is_liked ?? epObj.is_liked));
        setLikeCount(
          Number(
            payload.like_count ??
              payload.likes_count ??
              epObj.likes_count ??
              epObj.total_likes ??
              0
          )
        );

        if (typeof window !== "undefined") {
          const params = new URLSearchParams(window.location.search);
          setInitialPanelUid(params.get("panel"));
          try {
            const rawSaved = window.localStorage.getItem(
              `altverse_classic_carousel_${seriesParam}_${episodeParam}`
            );
            if (rawSaved) {
              const num = Number(rawSaved);
              if (
                Number.isFinite(num) &&
                num >= 1 &&
                (epPages.length <= 1 || num < epPages.length)
              ) {
                setSavedCarouselPage(num);
              }
            }
          } catch {}
        }

        if (user && !lockedFlag && !requiresPin && !isExternal && epPages.length === 0) {
          apiPost(
            `reader/series/${seriesParam}/episodes/${episodeParam}/progress`,
            {
              last_read_page: 1,
              progress_percentage: 100,
            }
          ).catch(() => null);
          const epIdToTrack = epObj.id || actualEpisodeId;
          if (epIdToTrack) {
            apiPost("track/read", {
              episode_id: epIdToTrack,
              last_page: 1,
              progress: 100,
            }).catch(() => null);
          }
        } else if (user && !lockedFlag && epPages.length > 0) {
          apiGet<any>(
            `reader/series/${seriesParam}/episodes/${episodeParam}/au-progress`
          )
            .then((pRes) => {
              const blk = pRes?.data?.au_state?.last_read_block;
              if (
                typeof blk === "number" &&
                blk >= 0 &&
                (epPages.length <= 1 || blk + 1 < epPages.length)
              ) {
                setSavedCarouselPage((prev) => prev ?? blk + 1);
              }
            })
            .catch(() => null);
        }
      } else {
        setEpisode(null);
        setPages([]);
        setLoadError(
          epRes.message || "Gagal memuat episode. Silakan coba lagi."
        );
      }
      setIsLoading(false);
    }

    loadEpisode();
    return () => {
      mounted = false;
    };
  }, [seriesParam, episodeParam, user?.id, isInitialized, reloadNonce]);

  // Restore & Auto-Save scroll position for AU Classic
  useEffect(() => {
    if (isLoading || isLocked || typeof window === "undefined") return;
    try {
      const savedY = Number(window.localStorage.getItem(classicScrollKey) || 0);
      if (savedY > 20) {
        setTimeout(() => {
          window.scrollTo({ top: savedY, behavior: "instant" as ScrollBehavior });
        }, 120);
      }
    } catch {
      // ignore
    }

    const onScroll = () => {
      try {
        window.localStorage.setItem(classicScrollKey, String(window.scrollY));
      } catch {
        // ignore
      }
    };
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, [isLoading, isLocked, classicScrollKey]);

  const handleRestartClassicFromTop = () => {
    if (typeof window !== "undefined") {
      window.localStorage.removeItem(classicScrollKey);
      window.localStorage.removeItem(
        `altverse_classic_carousel_${seriesParam}_${episodeParam}`
      );
      window.scrollTo({ top: 0, behavior: "smooth" });
    }
    setSavedCarouselPage(1);
    setInitialPanelUid(null);
    setCarouselVersion((v) => v + 1);
    setShowClassicRestartModal(false);
    toast.success("Bacaan diulang dari awal.");
  };

  const handleSaveCarouselProgress = useCallback(
    (pageIndex: number, progressPct: number) => {
      const pageNum = pageIndex + 1;
      if (typeof window !== "undefined") {
        try {
          window.localStorage.setItem(
            `altverse_classic_carousel_${seriesParam}_${episodeParam}`,
            String(pageNum)
          );
        } catch {}
      }
      if (!user || isLocked) return;
      apiPost(`reader/series/${seriesParam}/episodes/${episodeParam}/progress`, {
        last_read_page: pageNum,
        progress_percentage: progressPct,
      }).catch(() => null);
      apiPut(`reader/series/${seriesParam}/episodes/${episodeParam}/au-progress`, {
        mode: "classic",
        last_read_block: pageIndex,
        progress_percent: progressPct,
      }).catch(() => null);
    },
    [user, isLocked, seriesParam, episodeParam]
  );

  const handleQualifiedCarouselRead = useCallback(
    (stats: { dwellMs: number; slidesViewed: number; reachedEnd: boolean }) => {
      if (!user || isLocked) return;
      const epIdToTrack = episode?.id || actualEpisodeId;
      if (!epIdToTrack) return;
      apiPost("track/read", {
        episode_id: epIdToTrack,
        last_page: Math.max(1, stats.slidesViewed),
        progress: stats.reachedEnd ? 100 : 50,
        dwell_ms: Math.round(stats.dwellMs),
        slides_viewed: stats.slidesViewed,
        qualified: true,
      }).catch(() => null);
    },
    [user, isLocked, episode?.id, actualEpisodeId]
  );

  // Prefetch first 3 visual pages in browser cache
  useEffect(() => {
    if (pages.length === 0 || typeof window === "undefined") return;
    pages.slice(0, 3).forEach((p: any) => {
      const url = resolveMediaUrl(
        p?.image_url || p?.image_path || p?.url || p?.path
      );
      if (url) {
        const img = new window.Image();
        img.src = url;
      }
    });
  }, [pages]);

  const handleUnlockEpisode = async () => {
    if (!user) {
      toast.info("Silakan login untuk membuka episode ini");
      router.push("/login");
      return;
    }
    const epIdToUnlock = episode?.id || actualEpisodeId;
    if (!epIdToUnlock) return;
    setIsUnlocking(true);
    try {
      const res = await apiPost(`reader/episodes/${epIdToUnlock}/unlock`, {});
      if (res.success) {
        toast.success("Episode berhasil dibuka!");
        setShowUnlockConfirm(false);
        await refreshProfile();
        setReloadNonce((n) => n + 1);
      } else {
        toast.error(
          res.message || "Koin tidak mencukupi untuk membuka episode"
        );
      }
    } finally {
      setIsUnlocking(false);
    }
  };

  const handleToggleLike = async () => {
    if (!user) {
      toast.info("Silakan login untuk menyukai episode");
      return;
    }
    const prev = isLiked;
    setIsLiked(!prev);
    setLikeCount((c) => (prev ? Math.max(0, c - 1) : c + 1));
    const res = await apiPost(
      `reader/series/${seriesParam}/episodes/${episodeParam}/like`,
      {}
    );
    if (!res.success) {
      setIsLiked(prev);
      setLikeCount((c) => (prev ? c + 1 : Math.max(0, c - 1)));
    }
  };

  const loadComments = async () => {
    const epId = episode?.id || actualEpisodeId;
    if (!epId) return;
    setShowComments(true);
    const res = await apiGet(`episodes/${epId}/comments`);
    if (res.success) {
      const list = Array.isArray(res.data)
        ? res.data
        : Array.isArray(res.data?.comments)
        ? res.data.comments
        : [];
      setComments(list);
    }
  };

  const handlePostComment = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!user) {
      toast.info("Silakan login untuk berkomentar");
      return;
    }
    const epId = episode?.id || actualEpisodeId;
    const text = commentText.trim();
    if (!epId || !text) return;

    // Optimistic comment
    const tempId = Date.now();
    const optimisticComment = {
      id: tempId,
      user_id: user.id,
      episode_id: epId,
      content: text,
      created_at: new Date().toISOString(),
      user: {
        id: user.id,
        name: user.name || user.display_name,
        display_name: user.display_name || user.name,
        username: user.username,
        avatar_url: user.avatar_url,
        author_tier: user.author_tier || "bronze",
        role: user.role,
      },
    };

    setComments((prev) => [optimisticComment, ...prev]);
    setCommentText("");
    setIsPostingComment(true);
    try {
      const res = await apiPost(`episodes/${epId}/comments`, {
        content: text,
      });
      if (res.success) {
        toast.success("Komentar terkirim");
        const cRes = await apiGet(`episodes/${epId}/comments`);
        if (cRes.success) {
          const list = Array.isArray(cRes.data)
            ? cRes.data
            : Array.isArray(cRes.data?.comments)
            ? cRes.data.comments
            : [];
          setComments(list);
        }
      } else {
        setComments((prev) => prev.filter((c) => c.id !== tempId));
        setCommentText(text);
        toast.error(res.message || "Gagal mengirim komentar");
      }
    } catch {
      setComments((prev) => prev.filter((c) => c.id !== tempId));
      setCommentText(text);
      toast.error("Gagal mengirim komentar");
    } finally {
      setIsPostingComment(false);
    }
  };

  const handleDeleteComment = async (commentId: number) => {
    const res = await apiDelete(`comments/${commentId}`);
    if (res.success) {
      setComments((prev) => prev.filter((c) => c.id !== commentId));
      toast.success("Komentar dihapus");
    }
  };

  const isExternal = episode?.modern_source_type === "external_link";
  const musicSource = episode?.music_path || episode?.music_url || episode?.audio_url;
  const musicUrl = resolveMediaUrl(musicSource);
  const blocks: any[] = Array.isArray(auScript)
    ? auScript
    : Array.isArray(auScript?.blocks)
    ? auScript.blocks
    : [];
  const hasModernCheckpoints = modernPasscodeRequired || shouldRenderModernPlayer({
    auType,
    auScript,
    phoneConfig,
    pages,
  });

  // Fullscreen Edge-to-Edge Mode for AU Modern
  if (!isLoading && !isLocked && !isExternal && hasModernCheckpoints) {
    return (
      <>
        <EpisodeBackgroundMusic source={musicSource} title={episode?.music_title} episodeKey={String(actualEpisodeId)} floating />
        <ModernPhonePlayer
          key={`${user?.id ?? 'guest'}:${actualSeriesId}:${actualEpisodeId}`}
          seriesId={actualSeriesId}
          episodeId={actualEpisodeId}
          episodeTitle={episode?.title}
          phoneConfig={phoneConfig}
          auScript={auScript}
          modernPasscodeRequired={modernPasscodeRequired}
          legacyPasscodeRequired={legacyPasscodeRequired}
          onReaderDocumentLoaded={(document) => {
            setPhoneConfig(document.phone);
            setAuScript(document.script);
            setCharacters(characterList(document.phone));
            void apiPost("track/view", { episode_id: actualEpisodeId });
          }}
          onLegacyStoryLoaded={({ phone, script, characters }) => {
            setPhoneConfig(phone);
            setAuScript(script);
            setCharacters(parseJsonSafe(characters, []));
            void apiPost("track/view", { episode_id: actualEpisodeId });
          }}
          fullScreen={true}
          onBack={() => router.push(`/series/${seriesSlug}`)}
        />
      </>
    );
  }

  const currentIdx = findEpisodeIndex(
    allEpisodes,
    episodeParam,
    Number(episode?.id) || 0
  );
  const prevEp = currentIdx > 0 ? allEpisodes[currentIdx - 1] : null;
  const nextEp =
    currentIdx >= 0 && currentIdx < allEpisodes.length - 1
      ? allEpisodes[currentIdx + 1]
      : null;

  const bgOverride =
    readerDarkOverride === null
      ? tokens.readerBackground
      : readerDarkOverride
      ? "#09090D"
      : "#FAF8F5";
  const textOverride =
    readerDarkOverride === null
      ? tokens.textPrimary
      : readerDarkOverride
      ? "#F8FAFC"
      : "#18181B";

  return (
    <div
      style={{ backgroundColor: bgOverride, color: textOverride }}
      className="min-h-dvh flex flex-col"
    >
      {/* ─── Sticky Reading Top Bar ─── */}
      <header
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
          color: tokens.textPrimary,
        }}
        className="sticky top-0 z-30 border-b px-4 py-3 flex items-center justify-between gap-3"
      >
        <div className="flex items-center gap-3 min-w-0">
          <Link
            href={`/series/${seriesSlug}`}
            className="p-2 rounded-xl hover:opacity-80 transition"
            style={{ backgroundColor: tokens.surfaceAlt }}
            title="Kembali ke Daftar Episode"
          >
            <ArrowLeft className="w-4 h-4" />
          </Link>
          <div className="min-w-0">
            <div className="text-xs sm:text-sm font-extrabold truncate">
              {episode?.title || `Episode #${episode?.episode_number ?? ""}`}
            </div>
            <div
              style={{ color: tokens.textSecondary }}
              className="text-[11px] truncate"
            >
              {isLoading
                ? "Memuat konten..."
                : isLocked
                ? readerFormatLabel(auType, true)
                : auType === "modern"
                ? readerFormatLabel(auType)
                : blocks.length > 0
                ? "Mode Cerita AU Classic (Auto-Save)"
                : pages.length > 0
                ? `${pages.length} Halaman AU Classic`
                : "AU Classic"}
            </div>
          </div>
        </div>

        {/* Reader Toolbar Controls */}
        <div className="flex items-center gap-2">
          {/* Minimalist Restart Icon Button */}
          <button
            type="button"
            onClick={() => setShowClassicRestartModal(true)}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-2 rounded-xl border cursor-pointer"
            title="Ulangi dari Awal"
          >
            <RotateCcw className="w-4 h-4" />
          </button>

          {/* Reader Theme Switcher */}
          <button
            onClick={() => {
              if (readerDarkOverride === null) {
                setReaderDarkOverride(!tokens.isDark);
              } else {
                setReaderDarkOverride(!readerDarkOverride);
              }
            }}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-2 rounded-xl border"
            title="Ubah Tema Baca"
          >
            {bgOverride === "#09090D" ? (
              <Sun className="w-4 h-4 text-amber-400" />
            ) : (
              <Moon className="w-4 h-4 text-indigo-400" />
            )}
          </button>

          {/* Comments Toggle */}
          <button
            onClick={loadComments}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-2 rounded-xl border flex items-center gap-1.5 text-xs font-bold"
            title="Komentar Pembaca"
          >
            <MessageSquare className="w-4 h-4" />
            <span className="hidden sm:inline">Komentar</span>
          </button>
        </div>
      </header>

      {/* ─── Main Content Canvas ─── */}
      {!isLoading && !isLocked && musicUrl && <div className="mx-auto flex w-full max-w-3xl justify-end px-4 pt-3"><EpisodeBackgroundMusic source={musicSource} title={episode?.music_title} episodeKey={String(actualEpisodeId)} external={isExternal} /></div>}
      <main className="flex-1 max-w-3xl w-full mx-auto px-4 py-6">
        {isLoading ? (
          <div className="space-y-4 animate-pulse">
            <div
              style={{ backgroundColor: tokens.surfaceAlt }}
              className="h-96 rounded-2xl w-full"
            />
            <div
              style={{ backgroundColor: tokens.surfaceAlt }}
              className="h-96 rounded-2xl w-full"
            />
          </div>
        ) : isLocked ? (
          <div className="space-y-6">
            {/* Blurred Preview Pages */}
            {previewPages.length > 0 && (
              <div className="max-w-[540px] mx-auto space-y-3">
                <div className="text-xs font-bold tracking-wider uppercase opacity-60 text-center">
                  Pratinjau Gratis ({previewPages.length} Halaman Pertama)
                </div>
                {previewPages.map((p: any, idx: number) => {
                  const url = resolveMediaUrl(
                    p?.image_url || p?.image_path || p?.url || p?.path
                  );
                  return (
                    <div
                      key={p.id ?? idx}
                      className="rounded-2xl overflow-hidden shadow-sm"
                    >
                      <img
                        src={url}
                        alt={`Pratinjau Halaman ${idx + 1}`}
                        onError={(e) => {
                          applyMediaFallbackOnError(e.currentTarget);
                        }}
                        className="w-full h-auto object-contain"
                      />
                    </div>
                  );
                })}
              </div>
            )}

            {/* Paywall Banner */}
            <div
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
              }}
              className="pop-card p-6 sm:p-8 text-center space-y-4 max-w-md mx-auto my-8 border"
            >
              <div
                style={{
                  backgroundColor: tokens.accent,
                  color: "#ffffff",
                }}
                className="w-14 h-14 rounded-2xl mx-auto flex items-center justify-center shadow-md"
              >
                <Lock className="w-7 h-7" />
              </div>
              <div>
                <h3 className="font-display font-extrabold text-lg sm:text-xl">
                  Episode Ini Terkunci
                </h3>
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs sm:text-sm mt-1"
                >
                  Buka episode ini untuk membaca seluruh halaman dan alur cerita
                  selanjutnya.
                </p>
              </div>

              <div
                style={{ backgroundColor: tokens.surfaceAlt }}
                className="p-3 rounded-xl flex items-center justify-between text-xs font-bold"
              >
                <span>Biaya Pembukaan:</span>
                <span
                  style={{ color: tokens.accent }}
                  className="flex items-center gap-1 font-extrabold"
                >
                  <Coins className="w-4 h-4 fill-current" />
                  <span>
                    {Number(episode?.coin_price ?? episode?.price ?? 10)} Koin
                  </span>
                </span>
              </div>

              <button
                type="button"
                onClick={() => {
                  if (!user) {
                    toast.info("Silakan login untuk membuka episode ini");
                    router.push("/login");
                    return;
                  }
                  setShowUnlockConfirm(true);
                }}
                disabled={isUnlocking}
                className="pop-btn-primary w-full py-3 text-xs font-extrabold flex items-center justify-center gap-2 cursor-pointer"
              >
                <Coins className="w-4 h-4 fill-current" />
                <span>
                  {isUnlocking ? "Membuka..." : "Beli & Buka Sekarang"}
                </span>
              </button>

              {showUnlockConfirm && (() => {
                const unlockPrice = Number(episode?.coin_price ?? episode?.price ?? 10);
                const userCoins = Number(user?.coins ?? user?.coin_balance ?? 0);
                const sufficient = userCoins >= unlockPrice;
                return (
                  <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4 text-left">
                    <div className="pop-card w-full max-w-sm p-6 space-y-4">
                      <div className="flex items-center justify-between">
                        <h4 className="font-display font-extrabold text-base flex items-center gap-2">
                          <Coins className="w-5 h-5 text-amber-400" />
                          <span>Konfirmasi Buka Episode</span>
                        </h4>
                        <button
                          type="button"
                          onClick={() => setShowUnlockConfirm(false)}
                          className="p-1 cursor-pointer"
                        >
                          <X className="w-4 h-4" />
                        </button>
                      </div>
                      <div
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="p-3.5 rounded-xl border space-y-1.5 text-xs"
                      >
                        <div className="flex justify-between">
                          <span style={{ color: tokens.textSecondary }}>Harga Episode</span>
                          <strong className="text-amber-400">{unlockPrice} Koin</strong>
                        </div>
                        <div className="flex justify-between">
                          <span style={{ color: tokens.textSecondary }}>Saldo Koinmu</span>
                          <strong>{userCoins.toLocaleString("id-ID")} Koin</strong>
                        </div>
                        {sufficient && (
                          <div className="flex justify-between border-t pt-1.5" style={{ borderColor: tokens.border }}>
                            <span style={{ color: tokens.textSecondary }}>Sisa Setelah Buka</span>
                            <strong>{(userCoins - unlockPrice).toLocaleString("id-ID")} Koin</strong>
                          </div>
                        )}
                      </div>
                      {!sufficient && (
                        <div className="p-3 rounded-xl border border-rose-500/40 bg-rose-500/10 text-xs space-y-2">
                          <p className="font-bold text-rose-400">
                            Saldo koinmu kurang {unlockPrice - userCoins} Koin untuk membuka episode ini.
                          </p>
                          <Link
                            href="/wallet"
                            className="pop-btn-primary inline-flex items-center gap-1.5 px-3 py-1.5 text-[11px]"
                          >
                            Top-Up Koin Sekarang
                          </Link>
                        </div>
                      )}
                      <div className="flex justify-end gap-2 pt-1">
                        <button
                          type="button"
                          onClick={() => setShowUnlockConfirm(false)}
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
                          disabled={!sufficient || isUnlocking}
                          onClick={handleUnlockEpisode}
                          className="pop-btn-primary px-4 py-2 text-xs font-extrabold cursor-pointer disabled:opacity-50"
                        >
                          {isUnlocking ? "Membuka..." : `Buka (-${unlockPrice} Koin)`}
                        </button>
                      </div>
                    </div>
                  </div>
                );
              })()}

              <div className="pt-2">
                <Link
                  href={`/series/${seriesSlug}`}
                  style={{ color: tokens.textSecondary }}
                  className="text-xs hover:underline"
                >
                  Kembali ke Daftar Episode
                </Link>
              </div>
            </div>
          </div>
        ) : isExternal ? (
          <ModernExternalWrapper key={externalRequestKey + ":" + String(episode.external_revision || "")}
            source={episode} title={episode.title || "AU Modern"}
            onQualifiedRead={() => {
              if (!episode.external_read_token || externalReadBusy.current === externalRequestKey) return;
              externalReadBusy.current = externalRequestKey;
              void apiPost<any>(`reader/series/${actualSeriesId}/episodes/${actualEpisodeId}/external-read`, { token: episode.external_read_token })
                .then((response) => {
                  if (externalReadContext.current !== externalRequestKey) return;
                  if ([401, 402, 403, 404, 409, 410].includes(response.statusCode) && externalReadRefreshes.current < 1) {
                    externalReadRefreshes.current++;
                    setReloadNonce((value) => value + 1);
                  }
                  // Early 425/network errors do not trigger a polling loop or instant XP.
                }).catch(() => null).finally(() => {
                  if (externalReadBusy.current === externalRequestKey) externalReadBusy.current = null;
                });
            }}
            onReport={async (reason, description) => {
              if (!user) return "Silakan masuk untuk mengirim laporan.";
              const response = await apiPost("reports", { reportable_type: "episode",
                reportable_id: actualEpisodeId, reason, description });
              if (!response.success) return response.message || "Laporan belum terkirim.";
              toast.success("Laporan terkirim untuk ditinjau.");
              return null;
            }}
            actions={<div className="flex flex-wrap gap-2">
              <button type="button" className="pop-btn-outline px-3 py-2 text-xs" onClick={async () => {
                if (!user) { toast.info("Silakan masuk untuk menyimpan cerita."); return; }
                const response = await apiPost<any>(`reader/bookmarks/${actualSeriesId}/toggle`, {});
                if (response.success) setIsBookmarked(Boolean(response.data?.bookmarked));
              }}>{isBookmarked ? "Tersimpan" : "Simpan cerita"}</button>
              <button type="button" className="pop-btn-outline px-3 py-2 text-xs" onClick={async () => {
                try {
                  if (navigator.share) await navigator.share({ title: episode.title, url: window.location.href });
                  else { await navigator.clipboard.writeText(window.location.href); toast.success("Tautan episode disalin."); }
                } catch {}
              }}>Bagikan episode</button>
            </div>}
          />
        ) : pages.length > 0 ? (
          /* Unified Horizontal Swipe Carousel (covers both Studio & Upload slides 1:1) */
          <ClassicCarouselReader
            key={`${seriesParam}-${episodeParam}-${actualEpisodeId}-${carouselVersion}`}
            pages={pages}
            seriesParam={String(seriesParam)}
            episodeParam={String(episodeParam)}
            episodeNumber={episode?.episode_number}
            seriesSlug={String(seriesSlug)}
            seriesId={Number(actualSeriesId || 0)}
            episodeId={Number(episode?.id || actualEpisodeId || 0)}
            initialPanelUid={initialPanelUid}
            savedPageNumber={savedCarouselPage}
            tokens={tokens}
            user={user}
            prevEp={prevEp}
            nextEp={nextEp}
            onSaveProgress={handleSaveCarouselProgress}
            onQualifiedRead={handleQualifiedCarouselRead}
          />
        ) : blocks.length > 0 ? (
          /* Legacy fallback ONLY when episode has zero rendered/uploaded slide pages */
          <ClassicAuRenderer
            blocks={blocks}
            characters={characters}
          />
        ) : loadError ? (
          <div className="text-center py-20 space-y-3">
            <p className="opacity-80 text-xs">{loadError}</p>
            <button
              type="button"
              onClick={() => window.location.reload()}
              style={{ borderColor: tokens.border, color: tokens.accent }}
              className="px-4 py-1.5 rounded-lg border text-xs font-bold cursor-pointer hover:opacity-80"
            >
              Muat Ulang Episode
            </button>
          </div>
        ) : (
          <div className="text-center py-20 opacity-60 text-xs">
            Belum ada halaman visual atau naskah pada episode ini.
          </div>
        )}
      </main>

      {/* ─── Reading Sticky Bottom Bar ─── */}
      <footer
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
          color: tokens.textPrimary,
        }}
        className="border-t px-4 py-4"
      >
        <div className="max-w-3xl mx-auto flex flex-wrap items-center justify-between gap-3">
          {prevEp ? (
            <Link
              href={buildEpisodeReadHref({
                seriesId: actualSeriesId,
                seriesSlug,
                episodeNumber: prevEp.episode_number,
                episodeId: prevEp.id,
              })}
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="px-4 py-2.5 rounded-xl border text-xs font-bold flex items-center gap-1.5"
            >
              <ChevronLeft className="w-4 h-4" />
              <span>Episode Sebelumnya</span>
            </Link>
          ) : (
            <span />
          )}

          <Link
            href={`/series/${seriesSlug}`}
            style={{ color: tokens.accent }}
            className="text-xs font-extrabold hover:underline"
          >
            Daftar Episode
          </Link>

          {nextEp ? (
            <Link
              href={buildEpisodeReadHref({
                seriesId: actualSeriesId,
                seriesSlug,
                episodeNumber: nextEp.episode_number,
                episodeId: nextEp.id,
              })}
              className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-1.5"
            >
              <span>Episode Selanjutnya</span>
              <ChevronRight className="w-4 h-4" />
            </Link>
          ) : (
            <span />
          )}
        </div>
      </footer>

      {/* ─── Floating Quick Action Bar ─── */}
      <div className="fixed bottom-20 right-4 z-20 flex flex-col gap-2">
        <button
          onClick={handleToggleLike}
          style={{
            backgroundColor: isLiked ? "#f43f5e" : tokens.surface,
            color: isLiked ? "#ffffff" : tokens.textPrimary,
            borderColor: tokens.border,
          }}
          className="w-11 h-11 rounded-2xl border shadow-md flex flex-col items-center justify-center cursor-pointer transition-transform active:scale-95"
          title={isLiked ? "Batal Suka" : "Sukai Episode"}
          aria-label={isLiked ? "Batal Suka" : "Sukai Episode"}
        >
          <Heart className={`w-4 h-4 ${isLiked ? "fill-current" : ""}`} />
          {likeCount > 0 && (
            <span className="text-[9px] font-black">{likeCount}</span>
          )}
        </button>

        <button
          onClick={loadComments}
          style={{
            backgroundColor: tokens.surface,
            color: tokens.textPrimary,
            borderColor: tokens.border,
          }}
          className="w-11 h-11 rounded-2xl border shadow-md flex items-center justify-center cursor-pointer transition-transform active:scale-95"
          title="Komentar"
        >
          <MessageSquare className="w-4 h-4" />
        </button>
      </div>

      {/* ─── Classic Restart Confirmation Modal ─── */}
      {showClassicRestartModal && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4">
          <div
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
              color: tokens.textPrimary,
            }}
            className="pop-card p-6 max-w-sm w-full space-y-4 border shadow-xl"
          >
            <div className="flex items-center justify-between">
              <h3 className="font-display font-extrabold text-sm sm:text-base flex items-center gap-2">
                <RotateCcw className="w-4 h-4 text-amber-500" />
                <span>Ulangi Bacaan?</span>
              </h3>
              <button
                onClick={() => setShowClassicRestartModal(false)}
                className="p-1 rounded-lg hover:opacity-70 cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>
            <p
              style={{ color: tokens.textSecondary }}
              className="text-xs leading-relaxed"
            >
              Posisi baca tersimpan akan di-reset dan kamu akan kembali ke awal
              episode ini.
            </p>
            <div className="flex gap-2 pt-1">
              <button
                type="button"
                onClick={() => setShowClassicRestartModal(false)}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="flex-1 py-2.5 rounded-xl border text-xs font-bold cursor-pointer"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={handleRestartClassicFromTop}
                className="flex-1 pop-btn-primary py-2.5 text-xs font-bold cursor-pointer"
              >
                Ya, Ulangi
              </button>
            </div>
          </div>
        </div>
      )}

      {/* ─── Slide-Over Comment Drawer ─── */}
      {showComments && (
        <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-xs flex justify-end">
          <div
            style={{
              backgroundColor: tokens.surface,
              color: tokens.textPrimary,
            }}
            className="w-full max-w-md h-full flex flex-col shadow-2xl animate-in slide-in-from-right duration-200"
          >
            <div
              style={{ borderColor: tokens.border }}
              className="p-4 border-b flex items-center justify-between"
            >
              <div className="flex items-center gap-2">
                <MessageSquare className="w-4 h-4" />
                <span className="font-display font-extrabold text-sm">
                  Komentar ({comments.length})
                </span>
              </div>
              <button
                onClick={() => setShowComments(false)}
                className="p-1.5 rounded-xl hover:opacity-70 cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="flex-1 overflow-y-auto p-4 space-y-3">
              {comments.length === 0 ? (
                <div className="text-center py-12 text-xs opacity-60">
                  Belum ada komentar. Jadilah yang pertama berkomentar!
                </div>
              ) : (
                comments.map((c: any) => {
                  const cu = c.user ?? {};
                  return (
                    <div
                      key={c.id}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="p-3 rounded-xl border space-y-1.5 text-xs"
                    >
                      <div className="flex items-center justify-between gap-2">
                        <UserNameplate
                          name={cu.name || "Reader"}
                          username={cu.username}
                          nameplateId={cu.nameplate_id}
                          authorTier={cu.author_tier}
                          role={cu.role}
                          size="xs"
                          showHandle={false}
                        />
                        {user &&
                          Number(user.id) === Number(c.user_id ?? cu.id) && (
                            <button
                              onClick={() => handleDeleteComment(c.id)}
                              style={{ color: tokens.danger }}
                              className="cursor-pointer"
                            >
                              <Trash2 className="w-3.5 h-3.5" />
                            </button>
                          )}
                      </div>
                      <p className="leading-relaxed">{c.content || c.text}</p>
                    </div>
                  );
                })
              )}
            </div>

            <form
              onSubmit={handlePostComment}
              style={{ borderColor: tokens.border }}
              className="p-3 border-t flex gap-2"
            >
              <input
                type="text"
                placeholder="Tulis komentar..."
                value={commentText}
                onChange={(e) => setCommentText(e.target.value)}
                className="pop-input flex-1 text-xs"
              />
              <button
                type="submit"
                disabled={isPostingComment}
                className="pop-btn-primary px-3.5 py-2 text-xs flex items-center gap-1 cursor-pointer"
              >
                <Send className="w-3.5 h-3.5" />
              </button>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}
