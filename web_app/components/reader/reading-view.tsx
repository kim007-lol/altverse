"use client";

import React, { useCallback, useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import {
  ArrowLeft,
  ArrowRight,
  Bookmark,
  Eye,
  Heart,
  List,
  MessageSquare,
  Lock,
  Coins,
  Share2,
  Sun,
  Moon,
  ChevronLeft,
  ChevronRight,
  X,
  RotateCcw,
} from "lucide-react";
import { toast } from "sonner";
import { ClassicAuRenderer } from "@/components/reader/classic-au-renderer";
import { ClassicCarouselReader } from "@/components/reader/ClassicCarouselReader";
import { EpisodeCommentDrawer } from "@/components/reader/episode-comment-drawer";
import { ModernPhonePlayer } from "@/components/reader/modern-phone-player";
import { ModernExternalWrapper } from "@/components/reader/modern-external-wrapper";
import { EpisodeBackgroundMusic } from "@/components/reader/episode-background-music";
import {
  apiGet,
  apiPost,
  apiPut,
  applyMediaFallbackOnError,
  invalidateApiCache,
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
import { useTranslation } from "@/lib/use-translation";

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
  const { tr, formatNumber } = useTranslation();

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
  const [viewsCount, setViewsCount] = useState<number>(0);
  const [commentsCount, setCommentsCount] = useState<number>(0);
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
  const [showEpisodeSwitcher, setShowEpisodeSwitcher] = useState(false);
  const [showNextEpisodeModal, setShowNextEpisodeModal] = useState(false);

  // Bookmark & External Read state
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

  const actualSeriesId = Number(
    episode?.series_id ||
      episode?.series?.id ||
      (Number(seriesParam) ? Number(seriesParam) : 0)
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
    if (!isInitialized) return;
    if (!user?.id) {
      setIsBookmarked(false);
      return;
    }
    if (!actualSeriesId) return;
    void apiGet<any>(`reader/bookmarks/${actualSeriesId}/check`, undefined, {
      forceRefresh: true,
    }).then((response) => {
      if (!cancelled && response.success) {
        setIsBookmarked(
          Boolean(response.data?.bookmarked ?? response.data?.is_bookmarked)
        );
      }
    });
    return () => { cancelled = true; };
  }, [isInitialized, user?.id, actualSeriesId]);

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
        setEpisode({
          ...epObj,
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
        setViewsCount(
          Number(
            payload.views_count ??
              payload.total_views ??
              epObj.total_views ??
              epObj.views_count ??
              0
          )
        );
        setCommentsCount(
          Number(
            payload.comments_count ??
              epObj.comments_count ??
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

        const resolvedAuType = String(
          payload.au_type ||
            epObj.au_type ||
            payload.series?.au_type ||
            "classic"
        ).toLowerCase();
        const resolvedSeriesId = Number(epObj.series_id || actualSeriesId || 0);
        const resolvedEpId = Number(epObj.id || actualEpisodeId || 0);
        if (
          user &&
          !lockedFlag &&
          !requiresPin &&
          !isExternal &&
          epPages.length === 0 &&
          resolvedAuType !== "modern"
        ) {
          if (resolvedSeriesId && resolvedEpId) {
            apiPost(
              `reader/series/${resolvedSeriesId}/episodes/${resolvedEpId}/progress?by=id`,
              {
                last_read_page: 1,
                progress_percentage: 100,
              }
            ).catch(() => null);
          }
          if (resolvedEpId) {
            apiPost("track/read", {
              episode_id: resolvedEpId,
              last_page: 1,
              progress: 100,
            }).catch(() => null);
          }
        } else if (user && !lockedFlag && epPages.length > 0 && resolvedSeriesId && resolvedEpId) {
          apiGet<any>(
            `reader/series/${resolvedSeriesId}/episodes/${resolvedEpId}/au-progress?by=id`,
            undefined,
            { forceRefresh: true }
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
          epRes.message ||
            tr(
              "Failed to load episode. Please try again.",
              "Gagal memuat episode. Silakan coba lagi."
            )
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
    if (user && !isLocked && actualSeriesId && actualEpisodeId) {
      apiPut(
        `reader/series/${actualSeriesId}/episodes/${actualEpisodeId}/au-progress?by=id`,
        {
          mode: "classic",
          last_read_block: 0,
          progress_percent: 0,
        }
      ).catch(() => null);
    }
    setSavedCarouselPage(1);
    setInitialPanelUid(null);
    setCarouselVersion((v) => v + 1);
    setShowClassicRestartModal(false);
    toast.success(
      tr("Reading restarted from the beginning.", "Bacaan diulang dari awal.")
    );
  };

  const handleSaveCarouselProgress = useCallback(
    (pageNumberOneBased: number, progressPct: number) => {
      const pageNum = Math.max(1, Math.trunc(pageNumberOneBased));
      const zeroBasedBlock = Math.max(0, pageNum - 1);
      if (typeof window !== "undefined") {
        try {
          window.localStorage.setItem(
            `altverse_classic_carousel_${seriesParam}_${episodeParam}`,
            String(pageNum)
          );
        } catch {}
      }
      if (!user || isLocked || !actualSeriesId || !actualEpisodeId) return;
      apiPost(
        `reader/series/${actualSeriesId}/episodes/${actualEpisodeId}/progress?by=id`,
        {
          last_read_page: pageNum,
          progress_percentage: progressPct,
        }
      ).catch(() => null);
      apiPut(
        `reader/series/${actualSeriesId}/episodes/${actualEpisodeId}/au-progress?by=id`,
        {
          mode: "classic",
          last_read_block: zeroBasedBlock,
          progress_percent: progressPct,
        }
      ).catch(() => null);
    },
    [user, isLocked, seriesParam, episodeParam, actualSeriesId, actualEpisodeId]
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
      toast.info(
        tr(
          "Please sign in to unlock this episode",
          "Silakan login untuk membuka episode ini"
        )
      );
      router.push("/login");
      return;
    }
    const epIdToUnlock = episode?.id || actualEpisodeId;
    if (!epIdToUnlock) return;
    setIsUnlocking(true);
    try {
      const res = await apiPost(`reader/episodes/${epIdToUnlock}/unlock`, {});
      if (res.success) {
        toast.success(tr("Episode unlocked!", "Episode berhasil dibuka!"));
        setShowUnlockConfirm(false);
        await refreshProfile();
        setReloadNonce((n) => n + 1);
      } else {
        toast.error(
          res.message ||
            tr(
              "Insufficient coins to unlock this episode",
              "Koin tidak mencukupi untuk membuka episode"
            )
        );
      }
    } finally {
      setIsUnlocking(false);
    }
  };

  const handleToggleLike = async () => {
    if (!user) {
      toast.info(
        tr(
          "Please sign in to like this episode",
          "Silakan login untuk menyukai episode"
        )
      );
      return;
    }
    const epId = Number(episode?.id || actualEpisodeId || 0);
    if (!epId) return;
    const prev = isLiked;
    const prevCount = likeCount;
    setIsLiked(!prev);
    setLikeCount(prev ? Math.max(0, prevCount - 1) : prevCount + 1);
    const res = await apiPost(`episodes/${epId}/like`, {});
    if (res.success && res.data) {
      const serverLiked = Boolean(res.data.liked ?? !prev);
      const serverCount = Number(
        res.data.like_count ??
          res.data.likes_count ??
          (serverLiked ? prevCount + 1 : Math.max(0, prevCount - 1))
      );
      setIsLiked(serverLiked);
      setLikeCount(serverCount);
    } else if (!res.success) {
      setIsLiked(prev);
      setLikeCount(prevCount);
      toast.error(
        res.message ||
          tr("Failed to update episode like", "Gagal memperbarui suka episode")
      );
    }
  };

  const handleToggleBookmark = async () => {
    if (!user) {
      toast.info(
        tr(
          "Please sign in to save this story",
          "Silakan login untuk menyimpan cerita ini"
        )
      );
      return;
    }
    if (!actualSeriesId) return;
    const prev = isBookmarked;
    setIsBookmarked(!prev);
    const res = await apiPost(`reader/bookmarks/${actualSeriesId}/toggle`, {});
    if (res.success) {
      const next = Boolean(res.data?.bookmarked ?? res.data?.is_bookmarked ?? !prev);
      setIsBookmarked(next);
      invalidateApiCache(`reader/bookmarks/${actualSeriesId}/check`);
      invalidateApiCache("reader/bookmarks");
      toast.success(
        next
          ? tr("Saved to your library", "Disimpan ke perpustakaan")
          : tr("Removed from your library", "Dihapus dari perpustakaan")
      );
    } else {
      setIsBookmarked(prev);
      toast.error(
        res.message || tr("Failed to update bookmark", "Gagal menyimpan cerita")
      );
    }
  };

  const handleShareEpisode = async () => {
    if (typeof window === "undefined") return;
    const cleanPath = buildEpisodeReadHref({
      seriesId: actualSeriesId,
      seriesSlug,
      episodeNumber: episode?.episode_number,
      episodeId: actualEpisodeId,
    });
    const shareUrl = `${window.location.origin}${cleanPath}`;
    const shareTitle =
      episode?.title || `Episode ${episode?.episode_number ?? ""}`;
    try {
      if (navigator.share) {
        await navigator.share({ title: shareTitle, url: shareUrl });
      } else {
        await navigator.clipboard.writeText(shareUrl);
        toast.success(tr("Episode link copied!", "Tautan episode disalin!"));
      }
    } catch {
      // User cancelled share dialog
    }
  };

  const openComments = () => {
    const epId = episode?.id || actualEpisodeId;
    if (!epId) return;
    setShowComments(true);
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

  // Fullscreen Edge-to-Edge Mode for AU Modern
  if (!isLoading && !isLocked && !isExternal && hasModernCheckpoints) {
    return (
      <div className="min-h-dvh flex flex-col bg-[#09090D]">
        <EpisodeBackgroundMusic source={musicSource} title={episode?.music_title} episodeKey={String(actualEpisodeId)} floating />
        <div className="flex-1 flex flex-col min-h-0">
          <ModernPhonePlayer
            key={`${user?.id ?? "guest"}:${actualSeriesId}:${actualEpisodeId}`}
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
        </div>

        {/* Non-Overlapping Episode Engagement Dock for AU Modern */}
        <div
          style={{
            backgroundColor: "rgba(18, 16, 15, 0.96)",
            borderColor: "rgba(255, 255, 255, 0.12)",
          }}
          className="sticky bottom-0 z-30 border-t px-3 py-2.5 backdrop-blur-md"
        >
          <div className="max-w-lg mx-auto text-white flex flex-wrap items-center justify-between gap-2 text-xs font-bold">
            <div className="flex items-center gap-1.5">
              <span
                className="inline-flex items-center gap-1 px-2 py-1 text-zinc-300 tabular-nums"
                title={tr("Episode views", "Jumlah tayangan episode")}
              >
                <Eye className="w-3.5 h-3.5" />
                <span>{formatNumber(viewsCount)}</span>
              </span>

              <button
                type="button"
                onClick={handleToggleLike}
                className={`inline-flex items-center gap-1 px-2.5 py-1.5 rounded-xl transition cursor-pointer tabular-nums ${
                  isLiked
                    ? "bg-rose-500/25 text-rose-400"
                    : "bg-white/5 hover:bg-white/10 text-white"
                }`}
                title={tr("Like episode", "Sukai episode")}
              >
                <Heart className={`w-3.5 h-3.5 ${isLiked ? "fill-current" : ""}`} />
                <span>{formatNumber(likeCount)}</span>
              </button>

              <button
                type="button"
                onClick={openComments}
                className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-xl bg-white/5 hover:bg-white/10 transition cursor-pointer tabular-nums"
                title={tr("Episode comments", "Komentar episode")}
              >
                <MessageSquare className="w-3.5 h-3.5" />
                <span>{formatNumber(commentsCount)}</span>
              </button>
            </div>

            <div className="flex items-center gap-1.5">
              <button
                type="button"
                onClick={handleToggleBookmark}
                className={`inline-flex items-center gap-1 px-2.5 py-1.5 rounded-xl transition cursor-pointer ${
                  isBookmarked
                    ? "text-amber-400 bg-amber-500/15"
                    : "bg-white/5 hover:bg-white/10"
                }`}
                title={
                  isBookmarked
                    ? tr("Saved in library", "Tersimpan di perpustakaan")
                    : tr("Save story", "Simpan cerita")
                }
              >
                <Bookmark
                  className={`w-3.5 h-3.5 ${isBookmarked ? "fill-current" : ""}`}
                />
              </button>

              <button
                type="button"
                onClick={handleShareEpisode}
                className="p-1.5 rounded-xl bg-white/5 hover:bg-white/10 transition cursor-pointer"
                title={tr("Share episode", "Bagikan episode")}
              >
                <Share2 className="w-3.5 h-3.5" />
              </button>

              {allEpisodes.length > 0 && (
                <button
                  type="button"
                  onClick={() => setShowEpisodeSwitcher(true)}
                  className="p-1.5 rounded-xl bg-white/5 hover:bg-white/10 transition cursor-pointer"
                  title={tr("Episode list", "Daftar episode")}
                >
                  <List className="w-3.5 h-3.5" />
                </button>
              )}

              {nextEp && (
                <button
                  type="button"
                  onClick={() => setShowNextEpisodeModal(true)}
                  style={{ backgroundColor: tokens.accent }}
                  className="inline-flex items-center gap-1 px-3 py-1.5 rounded-xl text-white text-[11px] font-extrabold hover:opacity-90 transition cursor-pointer"
                >
                  <span>{tr("Next", "Lanjut")}</span>
                  <ArrowRight className="w-3.5 h-3.5" />
                </button>
              )}
            </div>
          </div>
        </div>

        <EpisodeCommentDrawer
          open={showComments}
          episodeId={Number(episode?.id || actualEpisodeId || 0)}
          episodeTitle={
            episode?.title || `Episode #${episode?.episode_number ?? ""}`
          }
          tokens={tokens}
          user={user}
          onClose={() => setShowComments(false)}
          onCountChange={(count) => setCommentsCount(count)}
        />

        {showEpisodeSwitcher && (
          <div
            className="fixed inset-0 z-50 bg-black/70 backdrop-blur-xs flex items-end sm:items-stretch sm:justify-end"
            onClick={() => setShowEpisodeSwitcher(false)}
          >
            <div
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
                color: tokens.textPrimary,
              }}
              onClick={(e) => e.stopPropagation()}
              className="w-full sm:max-w-sm h-[78dvh] sm:h-full rounded-t-3xl sm:rounded-none sm:border-l border-t sm:border-t-0 flex flex-col shadow-2xl overflow-hidden"
            >
              <div
                style={{ borderColor: tokens.border }}
                className="px-4 py-3.5 border-b flex items-center justify-between gap-2 shrink-0"
              >
                <div className="flex items-center gap-2 min-w-0">
                  <List style={{ color: tokens.accent }} className="w-4 h-4 shrink-0" />
                  <h3 className="font-display font-extrabold text-sm truncate">
                    {tr("Episodes", "Daftar Episode")} ({allEpisodes.length})
                  </h3>
                </div>
                <button
                  type="button"
                  onClick={() => setShowEpisodeSwitcher(false)}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="p-2 rounded-xl border cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>
              <div className="flex-1 overflow-y-auto p-3 space-y-2">
                {allEpisodes.map((ep: any, idx: number) => {
                  const isCurrent =
                    Number(ep.id) === Number(actualEpisodeId) ||
                    idx === currentIdx;
                  return (
                    <Link
                      key={ep.id ?? idx}
                      href={buildEpisodeReadHref({
                        seriesId: actualSeriesId,
                        seriesSlug,
                        episodeNumber: ep.episode_number,
                        episodeId: ep.id,
                      })}
                      onClick={() => setShowEpisodeSwitcher(false)}
                      style={{
                        backgroundColor: isCurrent
                          ? tokens.accent
                          : tokens.surfaceAlt,
                        borderColor: isCurrent ? tokens.accent : tokens.border,
                        color: isCurrent ? "#ffffff" : tokens.textPrimary,
                      }}
                      className="flex items-center justify-between gap-3 px-3.5 py-3 rounded-xl border transition hover:opacity-90"
                    >
                      <div className="min-w-0">
                        <div className="text-xs font-extrabold truncate">
                          Ep. {ep.episode_number ?? idx + 1}
                          {ep.title ? ` · ${ep.title}` : ""}
                        </div>
                        <div
                          className={`text-[10px] font-semibold mt-0.5 ${
                            isCurrent ? "opacity-90" : "opacity-65"
                          }`}
                        >
                          {isCurrent
                            ? tr("Currently reading", "Sedang dibaca")
                            : ep.is_last_read
                            ? tr("Last read", "Terakhir dibaca")
                            : ep.is_read
                            ? tr("Read", "Sudah dibaca")
                            : ""}
                        </div>
                      </div>
                    </Link>
                  );
                })}
              </div>
            </div>
          </div>
        )}

        {showNextEpisodeModal && nextEp && (
          <div
            className="fixed inset-0 z-50 bg-black/70 backdrop-blur-xs flex items-center justify-center p-4"
            onClick={() => setShowNextEpisodeModal(false)}
          >
            <div
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
                color: tokens.textPrimary,
              }}
              onClick={(e) => e.stopPropagation()}
              className="pop-card p-6 max-w-sm w-full space-y-4 border shadow-2xl"
            >
              <h3 className="font-display font-extrabold text-base">
                {tr("Jump to the next episode?", "Lanjut ke episode berikutnya?")}
              </h3>
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs leading-relaxed"
              >
                Episode #{nextEp.episode_number ?? nextEp.id}
                {nextEp.title ? ` · ${nextEp.title}` : ""}
              </p>
              <div className="flex gap-2">
                <button
                  type="button"
                  onClick={() => setShowNextEpisodeModal(false)}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="flex-1 py-2.5 rounded-xl border text-xs font-bold cursor-pointer"
                >
                  {tr("Cancel", "Batal")}
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setShowNextEpisodeModal(false);
                    router.push(
                      buildEpisodeReadHref({
                        seriesId: actualSeriesId,
                        seriesSlug,
                        episodeNumber: nextEp.episode_number,
                        episodeId: nextEp.id,
                      })
                    );
                  }}
                  className="flex-1 pop-btn-primary py-2.5 text-xs font-extrabold cursor-pointer"
                >
                  {tr("Next Episode", "Lanjut Episode")}
                </button>
              </div>
            </div>
          </div>
        )}
      </div>
    );
  }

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
      {/* Sticky Reading Top Bar */}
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
            title={tr("Back to Episode List", "Kembali ke Daftar Episode")}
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
                ? tr("Loading content...", "Memuat konten...")
                : isLocked
                ? readerFormatLabel(auType, true)
                : auType === "modern"
                ? readerFormatLabel(auType)
                : blocks.length > 0
                ? tr(
                    "AU Classic Story Mode (Auto-Save)",
                    "Mode Cerita AU Classic (Auto-Save)"
                  )
                : pages.length > 0
                ? tr(
                    `${pages.length} AU Classic Pages`,
                    `${pages.length} Halaman AU Classic`
                  )
                : "AU Classic"}
            </div>
          </div>
        </div>

        {/* Reader Toolbar Controls */}
        <div className="flex items-center gap-1.5 sm:gap-2 shrink-0">
          {allEpisodes.length > 0 && (
            <button
              type="button"
              onClick={() => setShowEpisodeSwitcher(true)}
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="px-2.5 py-2 rounded-xl border inline-flex items-center gap-1.5 text-xs font-bold hover:opacity-85 transition cursor-pointer"
              title={tr("Quick Episode List", "Daftar Episode Cepat")}
            >
              <List className="w-4 h-4" />
              <span className="hidden sm:inline">
                {tr("Episodes", "Episode")}
              </span>
              <span
                style={{ color: tokens.textSecondary }}
                className="text-[10px] font-extrabold tabular-nums"
              >
                ({allEpisodes.length})
              </span>
            </button>
          )}

          <button
            type="button"
            onClick={() => setShowClassicRestartModal(true)}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-2 rounded-xl border hover:opacity-85 transition cursor-pointer"
            title={tr("Restart from Beginning", "Ulangi dari Awal")}
          >
            <RotateCcw className="w-4 h-4" />
          </button>

          <button
            type="button"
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
            className="p-2 rounded-xl border hover:opacity-85 transition cursor-pointer"
            title={tr("Switch Reading Theme", "Ubah Tema Baca")}
          >
            {bgOverride === "#09090D" ? (
              <Sun className="w-4 h-4 text-amber-400" />
            ) : (
              <Moon className="w-4 h-4 text-indigo-400" />
            )}
          </button>
        </div>
      </header>

      {/* Main Content Canvas */}
      {!isLoading && !isLocked && musicUrl && (
        <div className="mx-auto flex w-full max-w-3xl justify-end px-4 pt-3">
          <EpisodeBackgroundMusic
            source={musicSource}
            title={episode?.music_title}
            episodeKey={String(actualEpisodeId)}
            external={isExternal}
          />
        </div>
      )}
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
            {previewPages.length > 0 && (
              <div className="max-w-[540px] mx-auto space-y-3">
                <div className="text-xs font-bold tracking-wider uppercase opacity-60 text-center">
                  {tr(
                    `Free Preview (First ${previewPages.length} Pages)`,
                    `Pratinjau Gratis (${previewPages.length} Halaman Pertama)`
                  )}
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
                        alt={tr(
                          `Preview Page ${idx + 1}`,
                          `Pratinjau Halaman ${idx + 1}`
                        )}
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
                  {tr("This Episode Is Locked", "Episode Ini Terkunci")}
                </h3>
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs sm:text-sm mt-1"
                >
                  {tr(
                    "Unlock this episode to read all pages and continue the story.",
                    "Buka episode ini untuk membaca seluruh halaman dan alur cerita selanjutnya."
                  )}
                </p>
              </div>

              <div
                style={{ backgroundColor: tokens.surfaceAlt }}
                className="p-3 rounded-xl flex items-center justify-between text-xs font-bold"
              >
                <span>{tr("Unlock Cost:", "Biaya Pembukaan:")}</span>
                <span
                  style={{ color: tokens.accent }}
                  className="flex items-center gap-1 font-extrabold"
                >
                  <Coins className="w-4 h-4 fill-current" />
                  <span>
                    {Number(episode?.coin_price ?? episode?.price ?? 10)}{" "}
                    {tr("Coins", "Koin")}
                  </span>
                </span>
              </div>

              <button
                type="button"
                onClick={() => {
                  if (!user) {
                    toast.info(
                      tr(
                        "Please sign in to unlock this episode",
                        "Silakan login untuk membuka episode ini"
                      )
                    );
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
                  {isUnlocking
                    ? tr("Unlocking...", "Membuka...")
                    : tr("Buy & Unlock Now", "Beli & Buka Sekarang")}
                </span>
              </button>

              {showUnlockConfirm &&
                (() => {
                  const unlockPrice = Number(
                    episode?.coin_price ?? episode?.price ?? 10
                  );
                  const userCoins = Number(
                    user?.coins ?? user?.coin_balance ?? 0
                  );
                  const sufficient = userCoins >= unlockPrice;
                  return (
                    <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4 text-left">
                      <div className="pop-card w-full max-w-sm p-6 space-y-4">
                        <div className="flex items-center justify-between">
                          <h4 className="font-display font-extrabold text-base flex items-center gap-2">
                            <Coins className="w-5 h-5 text-amber-400" />
                            <span>
                              {tr(
                                "Confirm Episode Unlock",
                                "Konfirmasi Buka Episode"
                              )}
                            </span>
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
                            <span style={{ color: tokens.textSecondary }}>
                              {tr("Episode Price", "Harga Episode")}
                            </span>
                            <strong className="text-amber-400">
                              {unlockPrice} {tr("Coins", "Koin")}
                            </strong>
                          </div>
                          <div className="flex justify-between">
                            <span style={{ color: tokens.textSecondary }}>
                              {tr("Your Coin Balance", "Saldo Koinmu")}
                            </span>
                            <strong>
                              {formatNumber(userCoins)} {tr("Coins", "Koin")}
                            </strong>
                          </div>
                          {sufficient && (
                            <div
                              className="flex justify-between border-t pt-1.5"
                              style={{ borderColor: tokens.border }}
                            >
                              <span style={{ color: tokens.textSecondary }}>
                                {tr("Balance After Unlock", "Sisa Setelah Buka")}
                              </span>
                              <strong>
                                {formatNumber(userCoins - unlockPrice)}{" "}
                                {tr("Coins", "Koin")}
                              </strong>
                            </div>
                          )}
                        </div>
                        {!sufficient && (
                          <div className="p-3 rounded-xl border border-rose-500/40 bg-rose-500/10 text-xs space-y-2">
                            <p className="font-bold text-rose-400">
                              {tr(
                                `You need ${unlockPrice - userCoins} more Coins to unlock this episode.`,
                                `Saldo koinmu kurang ${unlockPrice - userCoins} Koin untuk membuka episode ini.`
                              )}
                            </p>
                            <Link
                              href="/wallet"
                              className="pop-btn-primary inline-flex items-center gap-1.5 px-3 py-1.5 text-[11px]"
                            >
                              {tr("Top Up Coins Now", "Top-Up Koin Sekarang")}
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
                            {tr("Cancel", "Batal")}
                          </button>
                          <button
                            type="button"
                            disabled={!sufficient || isUnlocking}
                            onClick={handleUnlockEpisode}
                            className="pop-btn-primary px-4 py-2 text-xs font-extrabold cursor-pointer disabled:opacity-50"
                          >
                            {isUnlocking
                              ? tr("Unlocking...", "Membuka...")
                              : tr(
                                  `Unlock (-${unlockPrice} Coins)`,
                                  `Buka (-${unlockPrice} Koin)`
                                )}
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
                  {tr("Back to Episode List", "Kembali ke Daftar Episode")}
                </Link>
              </div>
            </div>
          </div>
        ) : isExternal ? (
          <ModernExternalWrapper
            key={externalRequestKey + ":" + String(episode.external_revision || "")}
            source={episode}
            title={episode.title || "AU Modern"}
            onQualifiedRead={() => {
              if (!episode.external_read_token || externalReadBusy.current === externalRequestKey) return;
              externalReadBusy.current = externalRequestKey;
              void apiPost<any>(
                `reader/series/${actualSeriesId}/episodes/${actualEpisodeId}/external-read`,
                { token: episode.external_read_token }
              )
                .then((response) => {
                  if (externalReadContext.current !== externalRequestKey) return;
                  if (
                    [401, 402, 403, 404, 409, 410].includes(response.statusCode) &&
                    externalReadRefreshes.current < 1
                  ) {
                    externalReadRefreshes.current++;
                    setReloadNonce((value) => value + 1);
                  }
                })
                .catch(() => null)
                .finally(() => {
                  if (externalReadBusy.current === externalRequestKey)
                    externalReadBusy.current = null;
                });
            }}
            onReport={async (reason, description) => {
              if (!user)
                return tr(
                  "Please sign in to submit a report.",
                  "Silakan masuk untuk mengirim laporan."
                );
              const response = await apiPost("reports", {
                reportable_type: "episode",
                reportable_id: actualEpisodeId,
                reason,
                description,
              });
              if (!response.success)
                return (
                  response.message ||
                  tr("Report could not be sent.", "Laporan belum terkirim.")
                );
              toast.success(
                tr("Report sent for review.", "Laporan terkirim untuk ditinjau.")
              );
              return null;
            }}
            actions={
              <div className="flex flex-wrap gap-2">
                <button
                  type="button"
                  className="pop-btn-outline px-3 py-2 text-xs"
                  onClick={async () => {
                    if (!user) {
                      toast.info(
                        tr(
                          "Please sign in to bookmark this story.",
                          "Silakan masuk untuk menyimpan cerita."
                        )
                      );
                      return;
                    }
                    const response = await apiPost<any>(
                      `reader/bookmarks/${actualSeriesId}/toggle`,
                      {}
                    );
                    if (response.success) {
                      const next = Boolean(
                        response.data?.bookmarked ?? response.data?.is_bookmarked
                      );
                      setIsBookmarked(next);
                      invalidateApiCache(`reader/bookmarks/${actualSeriesId}/check`);
                      invalidateApiCache("reader/bookmarks");
                    }
                  }}
                >
                  {isBookmarked
                    ? tr("Saved", "Tersimpan")
                    : tr("Save story", "Simpan cerita")}
                </button>
                <button
                  type="button"
                  className="pop-btn-outline px-3 py-2 text-xs"
                  onClick={async () => {
                    try {
                      if (navigator.share)
                        await navigator.share({
                          title: episode.title,
                          url: window.location.href,
                        });
                      else {
                        await navigator.clipboard.writeText(window.location.href);
                        toast.success(
                          tr("Episode link copied.", "Tautan episode disalin.")
                        );
                      }
                    } catch {}
                  }}
                >
                  {tr("Share episode", "Bagikan episode")}
                </button>
              </div>
            }
          />
        ) : pages.length > 0 ? (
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
            onRequestNextEpisode={() => {
              if (nextEp) setShowNextEpisodeModal(true);
            }}
            onSaveProgress={handleSaveCarouselProgress}
            onQualifiedRead={handleQualifiedCarouselRead}
          />
        ) : blocks.length > 0 ? (
          <ClassicAuRenderer blocks={blocks} characters={characters} />
        ) : loadError ? (
          <div className="text-center py-20 space-y-3">
            <p className="opacity-80 text-xs">{loadError}</p>
            <button
              type="button"
              onClick={() => window.location.reload()}
              style={{ borderColor: tokens.border, color: tokens.accent }}
              className="px-4 py-1.5 rounded-lg border text-xs font-bold cursor-pointer hover:opacity-80"
            >
              {tr("Reload Episode", "Muat Ulang Episode")}
            </button>
          </div>
        ) : (
          <div className="text-center py-20 opacity-60 text-xs">
            {tr(
              "No visual pages or script available for this episode yet.",
              "Belum ada halaman visual atau naskah pada episode ini."
            )}
          </div>
        )}
        {/* Unified Episode Engagement Bar (Views · Like · Comment · Save · Share) */}
        {!isLoading && episode && (
          <div className="w-full max-w-[540px] mx-auto mt-5">
            <div
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
                color: tokens.textPrimary,
              }}
              className="rounded-2xl border px-3 sm:px-4 py-2.5 shadow-sm flex flex-wrap items-center justify-between gap-2"
            >
              {/* Left Group: Views + Like + Comments */}
              <div className="flex items-center gap-1.5 sm:gap-2">
                <div
                  style={{ color: tokens.textSecondary }}
                  className="inline-flex items-center gap-1.5 px-2 py-1.5 text-xs font-bold tabular-nums"
                  title={tr("Episode views", "Jumlah tayangan episode")}
                >
                  <Eye className="w-4 h-4" />
                  <span>{formatNumber(viewsCount)}</span>
                </div>

                <button
                  type="button"
                  onClick={handleToggleLike}
                  style={{
                    backgroundColor: isLiked
                      ? "rgba(244, 63, 94, 0.14)"
                      : tokens.surfaceAlt,
                    borderColor: isLiked ? "#f43f5e" : tokens.border,
                    color: isLiked ? "#f43f5e" : tokens.textPrimary,
                  }}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl border text-xs font-bold transition active:scale-95 cursor-pointer tabular-nums"
                  title={
                    isLiked
                      ? tr("Unlike episode", "Batal sukai episode")
                      : tr("Like episode", "Sukai episode")
                  }
                >
                  <Heart
                    className={`w-4 h-4 ${isLiked ? "fill-current" : ""}`}
                  />
                  <span>{formatNumber(likeCount)}</span>
                </button>

                <button
                  type="button"
                  onClick={openComments}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                    color: tokens.textPrimary,
                  }}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl border text-xs font-bold transition hover:opacity-85 active:scale-95 cursor-pointer tabular-nums"
                  title={tr("Episode comments", "Komentar episode")}
                >
                  <MessageSquare className="w-4 h-4" />
                  <span>{formatNumber(commentsCount)}</span>
                </button>
              </div>

              {/* Right Group: Save/Bookmark + Share Episode */}
              <div className="flex items-center gap-1.5 sm:gap-2">
                <button
                  type="button"
                  onClick={handleToggleBookmark}
                  style={{
                    backgroundColor: isBookmarked
                      ? tokens.accent
                      : tokens.surfaceAlt,
                    borderColor: isBookmarked ? tokens.accent : tokens.border,
                    color: isBookmarked ? "#ffffff" : tokens.textPrimary,
                  }}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl border text-xs font-bold transition hover:opacity-90 active:scale-95 cursor-pointer"
                  title={
                    isBookmarked
                      ? tr("Saved in library", "Tersimpan di perpustakaan")
                      : tr("Save story", "Simpan cerita")
                  }
                >
                  <Bookmark
                    className={`w-4 h-4 ${isBookmarked ? "fill-current" : ""}`}
                  />
                  <span className="hidden xs:inline">
                    {isBookmarked
                      ? tr("Saved", "Tersimpan")
                      : tr("Save", "Simpan")}
                  </span>
                </button>

                <button
                  type="button"
                  onClick={handleShareEpisode}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                    color: tokens.textPrimary,
                  }}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl border text-xs font-bold transition hover:opacity-85 active:scale-95 cursor-pointer"
                  title={tr("Share episode", "Bagikan episode")}
                >
                  <Share2 className="w-4 h-4" />
                  <span className="hidden sm:inline">
                    {tr("Share", "Bagikan")}
                  </span>
                </button>
              </div>
            </div>
          </div>
        )}
      </main>

      {/* Reading Sticky Bottom Bar */}
      <footer
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
          color: tokens.textPrimary,
        }}
        className="border-t px-4 py-3.5"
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
              className="px-4 py-2.5 rounded-xl border text-xs font-bold flex items-center gap-1.5 hover:opacity-85 transition"
            >
              <ChevronLeft className="w-4 h-4" />
              <span>{tr("Previous Episode", "Episode Sebelumnya")}</span>
            </Link>
          ) : (
            <span />
          )}

          <button
            type="button"
            onClick={() => setShowEpisodeSwitcher(true)}
            style={{ color: tokens.accent }}
            className="text-xs font-extrabold hover:underline inline-flex items-center gap-1.5 cursor-pointer"
          >
            <List className="w-3.5 h-3.5" />
            <span>{tr("Episode List", "Daftar Episode")}</span>
          </button>

          {nextEp ? (
            <button
              type="button"
              onClick={() => setShowNextEpisodeModal(true)}
              className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-1.5 cursor-pointer"
            >
              <span>{tr("Next Episode", "Episode Selanjutnya")}</span>
              <ChevronRight className="w-4 h-4" />
            </button>
          ) : (
            <span />
          )}
        </div>
      </footer>

      {/* Classic Restart Confirmation Modal */}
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
                <span>{tr("Restart Reading?", "Ulangi Bacaan?")}</span>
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
              {tr(
                "Your saved reading position will be reset and you will return to the start of this episode.",
                "Posisi baca tersimpan akan di-reset dan kamu akan kembali ke awal episode ini."
              )}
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
                {tr("Cancel", "Batal")}
              </button>
              <button
                type="button"
                onClick={handleRestartClassicFromTop}
                className="flex-1 pop-btn-primary py-2.5 text-xs font-bold cursor-pointer"
              >
                {tr("Yes, Restart", "Ya, Ulangi")}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Next Episode Confirmation Modal */}
      {showNextEpisodeModal && nextEp && (
        <div
          className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4"
          onClick={() => setShowNextEpisodeModal(false)}
        >
          <div
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
              color: tokens.textPrimary,
            }}
            onClick={(e) => e.stopPropagation()}
            className="pop-card p-6 max-w-sm w-full space-y-4 border shadow-2xl"
          >
            <div className="flex items-start justify-between gap-2">
              <div className="space-y-1">
                <span
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                    color: tokens.accent,
                  }}
                  className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full border text-[10px] font-extrabold uppercase tracking-wider"
                >
                  <ArrowRight className="w-3 h-3" />
                  <span>{tr("Continue Reading", "Lanjut Baca")}</span>
                </span>
                <h3 className="font-display font-extrabold text-base leading-snug">
                  {tr(
                    "Jump to the next episode?",
                    "Lanjut ke episode berikutnya?"
                  )}
                </h3>
              </div>
              <button
                type="button"
                onClick={() => setShowNextEpisodeModal(false)}
                className="p-1.5 rounded-xl hover:bg-black/5 cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="rounded-xl border p-3.5 space-y-1.5"
            >
              <div className="flex items-center justify-between gap-2">
                <span className="text-xs font-extrabold">
                  Episode #{nextEp.episode_number ?? nextEp.id}
                </span>
                {Number(nextEp.coin_price ?? 0) > 0 && !nextEp.is_unlocked ? (
                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-amber-500/15 text-amber-500 text-[10px] font-extrabold">
                    <Coins className="w-3 h-3" />
                    <span>{formatNumber(nextEp.coin_price)}</span>
                  </span>
                ) : (
                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-emerald-500/15 text-emerald-500 text-[10px] font-extrabold">
                    {tr("Free", "Gratis")}
                  </span>
                )}
              </div>
              {nextEp.title && (
                <div
                  style={{ color: tokens.textSecondary }}
                  className="text-xs font-semibold line-clamp-2"
                >
                  {nextEp.title}
                </div>
              )}
            </div>

            <p
              style={{ color: tokens.textSecondary }}
              className="text-[11px] leading-relaxed"
            >
              {tr(
                "You can jump directly to the next episode without returning to the series page.",
                "Kamu bisa langsung lanjut ke episode berikutnya tanpa perlu kembali ke halaman detail seri."
              )}
            </p>

            <div className="flex flex-col gap-2 pt-1">
              <button
                type="button"
                onClick={() => {
                  setShowNextEpisodeModal(false);
                  router.push(
                    buildEpisodeReadHref({
                      seriesId: actualSeriesId,
                      seriesSlug,
                      episodeNumber: nextEp.episode_number,
                      episodeId: nextEp.id,
                    })
                  );
                }}
                className="w-full pop-btn-primary py-2.5 text-xs font-extrabold inline-flex items-center justify-center gap-1.5 cursor-pointer"
              >
                <span>{tr("Yes, Next Episode", "Ya, Lanjut Episode Berikutnya")}</span>
                <ArrowRight className="w-4 h-4" />
              </button>
              <div className="flex gap-2">
                <button
                  type="button"
                  onClick={() => {
                    setShowNextEpisodeModal(false);
                    setShowEpisodeSwitcher(true);
                  }}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="flex-1 py-2 rounded-xl border text-xs font-bold cursor-pointer hover:opacity-85 transition"
                >
                  {tr("Episode List", "Daftar Episode")}
                </button>
                <button
                  type="button"
                  onClick={() => setShowNextEpisodeModal(false)}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="flex-1 py-2 rounded-xl border text-xs font-bold cursor-pointer hover:opacity-85 transition"
                >
                  {tr("Stay Here", "Tetap di Sini")}
                </button>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Quick Episode Switcher Drawer */}
      {showEpisodeSwitcher && (
        <div
          className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-end sm:items-stretch sm:justify-end"
          onClick={() => setShowEpisodeSwitcher(false)}
        >
          <div
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
              color: tokens.textPrimary,
            }}
            onClick={(e) => e.stopPropagation()}
            className="w-full sm:max-w-sm h-[78dvh] sm:h-full rounded-t-3xl sm:rounded-none sm:border-l border-t sm:border-t-0 flex flex-col shadow-2xl overflow-hidden"
          >
            <div className="sm:hidden flex justify-center pt-2.5 pb-1">
              <div
                style={{ backgroundColor: tokens.border }}
                className="w-10 h-1 rounded-full opacity-70"
              />
            </div>

            <div
              style={{ borderColor: tokens.border }}
              className="px-4 py-3.5 border-b flex items-center justify-between gap-2 shrink-0"
            >
              <div className="flex items-center gap-2 min-w-0">
                <List
                  style={{ color: tokens.accent }}
                  className="w-4 h-4 shrink-0"
                />
                <h3 className="font-display font-extrabold text-sm truncate">
                  {tr("Episodes", "Daftar Episode")} ({allEpisodes.length})
                </h3>
              </div>
              <button
                type="button"
                onClick={() => setShowEpisodeSwitcher(false)}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="p-2 rounded-xl border cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="flex-1 overflow-y-auto p-3 space-y-2">
              {allEpisodes.map((ep: any, idx: number) => {
                const isCurrent =
                  Number(ep.id) === Number(actualEpisodeId) ||
                  idx === currentIdx;
                const isPaidLocked =
                  Number(ep.coin_price ?? ep.price ?? 0) > 0 &&
                  !ep.is_unlocked &&
                  ep.is_locked !== false;
                return (
                  <Link
                    key={ep.id ?? idx}
                    href={buildEpisodeReadHref({
                      seriesId: actualSeriesId,
                      seriesSlug,
                      episodeNumber: ep.episode_number,
                      episodeId: ep.id,
                    })}
                    onClick={() => setShowEpisodeSwitcher(false)}
                    style={{
                      backgroundColor: isCurrent
                        ? tokens.accent
                        : tokens.surfaceAlt,
                      borderColor: isCurrent ? tokens.accent : tokens.border,
                      color: isCurrent ? "#ffffff" : tokens.textPrimary,
                    }}
                    className="flex items-center justify-between gap-3 px-3.5 py-3 rounded-xl border transition hover:opacity-90"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-extrabold truncate">
                        Ep. {ep.episode_number ?? idx + 1}
                        {ep.title ? ` · ${ep.title}` : ""}
                      </div>
                      <div
                        className={`text-[10px] font-semibold mt-0.5 flex items-center gap-2 ${
                          isCurrent ? "opacity-90" : "opacity-65"
                        }`}
                      >
                        {isCurrent ? (
                          <span>{tr("Currently reading", "Sedang dibaca")}</span>
                        ) : ep.is_last_read ? (
                          <span style={{ color: tokens.accent }} className="font-extrabold">
                            {tr("Last read", "Terakhir dibaca")}
                          </span>
                        ) : ep.is_read ? (
                          <span className="text-emerald-500 font-bold">
                            {tr("Read", "Sudah dibaca")}
                          </span>
                        ) : null}
                        {Number(ep.total_views ?? ep.views_count ?? 0) > 0 && (
                          <span>
                            {formatNumber(ep.total_views ?? ep.views_count)}{" "}
                            {tr("views", "tayangan")}
                          </span>
                        )}
                      </div>
                    </div>
                    {isPaidLocked ? (
                      <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-amber-500/20 text-amber-400 text-[10px] font-extrabold shrink-0">
                        <Lock className="w-3 h-3" />
                        <span>{formatNumber(ep.coin_price ?? ep.price)}</span>
                      </span>
                    ) : null}
                  </Link>
                );
              })}
            </div>

            <div
              style={{ borderColor: tokens.border }}
              className="p-3 border-t shrink-0"
            >
              <Link
                href={`/series/${seriesSlug}`}
                onClick={() => setShowEpisodeSwitcher(false)}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="w-full py-2.5 rounded-xl border text-xs font-extrabold flex items-center justify-center gap-1.5 hover:opacity-85 transition"
              >
                <ArrowLeft className="w-3.5 h-3.5" />
                <span>{tr("Back to Series Detail", "Kembali ke Detail Seri")}</span>
              </Link>
            </div>
          </div>
        </div>
      )}

      {/* Unified Episode Comment Drawer (Mobile Parity) */}
      <EpisodeCommentDrawer
        open={showComments}
        episodeId={Number(episode?.id || actualEpisodeId || 0)}
        episodeTitle={
          episode?.title || `Episode #${episode?.episode_number ?? ""}`
        }
        tokens={tokens}
        user={user}
        onClose={() => setShowComments(false)}
        onCountChange={(count) => setCommentsCount(count)}
      />
    </div>
  );
}
