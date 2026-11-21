"use client";

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import Link from "next/link";
import useEmblaCarousel from "embla-carousel-react";
import {
  Bookmark,
  ChevronLeft,
  ChevronRight,
  MessageSquare,
  Send,
  Share2,
  Trash2,
  X,
} from "lucide-react";
import { toast } from "sonner";
import { panelBookmarkMap } from "@/lib/classic-bookmarks";
import {
  apiDelete,
  apiGet,
  apiPost,
  applyMediaFallbackOnError,
  resolveMediaUrl,
} from "@/lib/api-client";
import {
  buildPanelSharePath,
  clampSlideIndex,
  computePreloadSlideIndices,
  isQualifiedCarouselRead,
  resolvePanelJumpIndex,
  sanitizeCommentBody,
  type CarouselSlidePage,
} from "@/lib/classic-fase5-logic";

interface PanelCommentItem {
  id: number;
  panel_id: number;
  panel_uid?: string;
  body: string;
  created_at: string;
  author?: {
    id: number;
    name?: string;
    username?: string;
    pen_name?: string;
    avatar_url?: string | null;
  };
}

interface ClassicCarouselReaderProps {
  pages: CarouselSlidePage[];
  seriesParam: string;
  episodeParam: string;
  episodeNumber?: number | string | null;
  seriesSlug: string;
  seriesId: number;
  episodeId: number;
  initialPanelUid?: string | null;
  savedPageNumber?: number | null;
  tokens: any;
  user: any;
  prevEp?: { id: number; episode_number?: number; title?: string } | null;
  nextEp?: { id: number; episode_number?: number; title?: string } | null;
  onSaveProgress?: (
    pageIndex: number,
    progressPct: number,
    panelUid?: string | null
  ) => void;
  onQualifiedRead?: (stats: {
    dwellMs: number;
    slidesViewed: number;
    reachedEnd: boolean;
  }) => void;
}

export function ClassicCarouselReader({
  pages,
  seriesParam,
  episodeParam,
  episodeNumber,
  seriesSlug,
  seriesId,
  episodeId,
  initialPanelUid,
  savedPageNumber,
  tokens,
  user,
  prevEp,
  nextEp,
  onSaveProgress,
  onQualifiedRead,
}: ClassicCarouselReaderProps) {
  const initialIndex = useMemo(
    () => resolvePanelJumpIndex(pages, initialPanelUid, savedPageNumber),
    [pages, initialPanelUid, savedPageNumber]
  );

  const [emblaRef, emblaApi] = useEmblaCarousel({
    align: "center",
    loop: false,
    startIndex: initialIndex,
  });

  const [activeIndex, setActiveIndex] = useState(initialIndex);
  const [zoomedSlide, setZoomedSlide] = useState<{ url: string; number: number } | null>(null);
  useEffect(() => {
    if (!zoomedSlide) return;
    const close = (event: KeyboardEvent) => { if (event.key === "Escape") setZoomedSlide(null); };
    document.addEventListener("keydown", close);
    return () => document.removeEventListener("keydown", close);
  }, [zoomedSlide]);
  const [failedSlides, setFailedSlides] = useState<Record<string, boolean>>({});
  const [retryCounts, setRetryCounts] = useState<Record<string, number>>({});
  const [bookmarkedByUid, setBookmarkedByUid] = useState<Record<string, boolean>>({});
  const [panelDrawerUid, setPanelDrawerUid] = useState<string | null>(null);
  const [panelComments, setPanelComments] = useState<PanelCommentItem[]>([]);
  const [commentsLoading, setCommentsLoading] = useState(false);
  const [commentInput, setCommentInput] = useState("");
  const [submittingComment, setSubmittingComment] = useState(false);

  const mountTsRef = useRef<number>(0);
  useEffect(() => {
    mountTsRef.current = Date.now();
  }, []);
  const viewedSetRef = useRef<Set<number>>(new Set([initialIndex]));
  const qualifiedSentRef = useRef<boolean>(false);
  const jumpedRef = useRef<string | null>(null);

  // Deep-link sync if ?panel= arrives or pages load asynchronously
  useEffect(() => {
    if (!emblaApi || pages.length === 0) return;
    const key = `${episodeId}:${initialPanelUid || ""}:${savedPageNumber || ""}`;
    if (jumpedRef.current === key) return;
    jumpedRef.current = key;
    const target = resolvePanelJumpIndex(pages, initialPanelUid, savedPageNumber);
    emblaApi.scrollTo(target, true);
    setActiveIndex(target);
  }, [emblaApi, pages, episodeId, initialPanelUid, savedPageNumber]);

  const checkQualifiedTelemetry = useCallback(
    (idx: number) => {
      if (qualifiedSentRef.current || pages.length === 0) return;
      viewedSetRef.current.add(idx);
      const dwellMs = mountTsRef.current > 0 ? Date.now() - mountTsRef.current : 0;
      const reachedEnd = idx >= pages.length - 1;
      const slidesViewed = viewedSetRef.current.size;
      if (isQualifiedCarouselRead({ dwellMs, slidesViewed, reachedEnd })) {
        qualifiedSentRef.current = true;
        onQualifiedRead?.({ dwellMs, slidesViewed, reachedEnd });
      }
    },
    [onQualifiedRead, pages.length]
  );

  useEffect(() => {
    if (!emblaApi) return;
    const handleSelect = () => {
      const idx = clampSlideIndex(emblaApi.selectedScrollSnap(), pages.length);
      setActiveIndex(idx);
      const pct = pages.length > 0 ? Math.min(100, ((idx + 1) / pages.length) * 100) : 100;
      const activeUid = pages[idx]?.panel_uid ?? null;
      onSaveProgress?.(idx, pct, activeUid);
      checkQualifiedTelemetry(idx);
    };
    emblaApi.on("select", handleSelect);
    return () => {
      emblaApi.off("select", handleSelect);
    };
  }, [emblaApi, pages, onSaveProgress, checkQualifiedTelemetry]);

  // Trigger dwell timer check for single/short-dwell reads after 5.2s
  useEffect(() => {
    const timer = window.setTimeout(() => {
      checkQualifiedTelemetry(activeIndex);
    }, 5200);
    return () => window.clearTimeout(timer);
  }, [activeIndex, checkQualifiedTelemetry]);

  // +/- 1 image preloading so swipe gestures feel instant
  useEffect(() => {
    if (typeof window === "undefined" || pages.length === 0) return;
    const indices = computePreloadSlideIndices(activeIndex, pages.length);
    for (const i of indices) {
      const url = resolveMediaUrl(
        (pages[i] as any)?.image_url || pages[i]?.image_path || (pages[i] as any)?.url
      );
      if (!url) continue;
      const img = new window.Image();
      img.src = url;
    }
  }, [activeIndex, pages]);

  // Keyboard arrow navigation
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      const tag = (e.target as HTMLElement | null)?.tagName;
      if (tag === "INPUT" || tag === "TEXTAREA") return;
      if (!emblaApi) return;
      if (e.key === "ArrowRight") {
        e.preventDefault();
        emblaApi.scrollNext();
      } else if (e.key === "ArrowLeft") {
        e.preventDefault();
        emblaApi.scrollPrev();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [emblaApi]);

  const activePage = pages[activeIndex];
  const activePanelUid = activePage?.panel_uid ? String(activePage.panel_uid) : null;

  // Hydrate initial bookmarked panel badges for this series before comment drawer opens
  useEffect(() => {
    if (!user || !seriesId || seriesId <= 0) return;
    let cancelled = false;
    apiGet<any>(`reader/bookmarks/panels?series_id=${seriesId}&limit=50`).then((res) => {
      if (cancelled || !res.success) return;
      const next = panelBookmarkMap(res.data);
      if (Object.keys(next).length > 0) {
        setBookmarkedByUid((prev) => ({ ...next, ...prev }));
      }
    });
    return () => {
      cancelled = true;
    };
  }, [user, seriesId]);

  // Fetch bookmark status / comments when panel drawer is opened or active panel changes
  const fetchPanelComments = useCallback(async (uid: string) => {
    setCommentsLoading(true);
    const res = await apiGet<any>(`reader/panels/${encodeURIComponent(uid)}/comments?limit=30`);
    if (res.success && res.data) {
      setPanelComments(Array.isArray(res.data.comments) ? res.data.comments : []);
      if (typeof res.data.bookmarked === "boolean") {
        setBookmarkedByUid((prev) => ({ ...prev, [uid]: res.data.bookmarked }));
      }
    }
    setCommentsLoading(false);
  }, []);

  const handleTogglePanelBookmark = async () => {
    if (!activePanelUid) return;
    if (!user) {
      toast.info("Silakan login untuk menyimpan panel ini.");
      return;
    }
    const currentlySaved = Boolean(bookmarkedByUid[activePanelUid]);
    setBookmarkedByUid((prev) => ({ ...prev, [activePanelUid]: !currentlySaved }));
    const res = currentlySaved
      ? await apiDelete(`reader/panels/${encodeURIComponent(activePanelUid)}/bookmark`)
      : await apiPost(`reader/panels/${encodeURIComponent(activePanelUid)}/bookmark`, {});
    if (!res.success) {
      setBookmarkedByUid((prev) => ({ ...prev, [activePanelUid]: currentlySaved }));
      toast.error(res.message || "Gagal memperbarui bookmark panel.");
    } else {
      toast.success(currentlySaved ? "Bookmark panel dihapus." : "Panel disimpan ke Vault!");
    }
  };

  const handleSharePanel = async () => {
    const epRef =
      episodeNumber !== undefined &&
      episodeNumber !== null &&
      String(episodeNumber).trim() !== ""
        ? String(episodeNumber)
        : episodeParam;
    const rel = buildPanelSharePath(
      seriesSlug || seriesParam,
      epRef,
      activePanelUid
    );
    const origin =
      typeof window !== "undefined" && window.location?.origin
        ? window.location.origin
        : process.env.NEXT_PUBLIC_APP_URL || "https://altverse.web.id";
    const fullUrl = `${origin.replace(/\/+$/, "")}${rel}`;
    try {
      await navigator.clipboard.writeText(fullUrl);
      toast.success("Link slide disalin ke clipboard!");
    } catch {
      toast.info(fullUrl);
    }
  };

  const handleOpenPanelComments = () => {
    if (!activePanelUid) return;
    setPanelDrawerUid(activePanelUid);
    void fetchPanelComments(activePanelUid);
  };

  const handlePostPanelComment = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!panelDrawerUid) return;
    if (!user) {
      toast.info("Silakan login untuk berkomentar pada panel.");
      return;
    }
    const cleaned = sanitizeCommentBody(commentInput);
    if (!cleaned) {
      toast.error("Komentar tidak boleh kosong.");
      return;
    }
    setSubmittingComment(true);
    const res = await apiPost<any>(
      `reader/panels/${encodeURIComponent(panelDrawerUid)}/comments`,
      { body: cleaned }
    );
    setSubmittingComment(false);
    if (res.success && res.data?.comment) {
      setCommentInput("");
      setPanelComments((prev) => [res.data.comment, ...prev]);
      toast.success("Komentar panel terkirim!");
    } else {
      toast.error(res.message || "Gagal mengirim komentar panel.");
    }
  };

  const handleDeletePanelComment = async (commentId: number) => {
    const res = await apiDelete(`reader/panel-comments/${commentId}`);
    if (res.success) {
      setPanelComments((prev) => prev.filter((c) => c.id !== commentId));
      toast.success("Komentar dihapus.");
    } else {
      toast.error(res.message || "Gagal menghapus komentar.");
    }
  };

  if (pages.length === 0) return null;

  const isBookmarked = activePanelUid ? Boolean(bookmarkedByUid[activePanelUid]) : false;

  return (
    <div className="space-y-4 select-none">
      {zoomedSlide && <div role="dialog" aria-modal="true" aria-label={`Slide ${zoomedSlide.number} ukuran penuh`} className="fixed inset-0 z-[100] flex flex-col bg-black/95 p-4 text-white">
        <div className="flex items-center justify-between gap-4 pb-3"><p className="text-sm">Slide {zoomedSlide.number}. Gulir untuk membaca seluruh gambar.</p><button autoFocus type="button" onClick={() => setZoomedSlide(null)} className="rounded-xl bg-white/15 px-4 py-3">Tutup</button></div>
        <div className="min-h-0 flex-1 overflow-auto"><img src={zoomedSlide.url} alt={`Slide ${zoomedSlide.number} ukuran penuh`} className="mx-auto h-auto max-w-none" style={{ width: "max(100%, 1080px)" }} /></div>
      </div>}
      {/* Carousel Frame */}
      <div className="relative mx-auto w-full max-w-[540px]">
        <div
          ref={emblaRef}
          className="overflow-hidden rounded-2xl border shadow-xl bg-black/5"
          style={{ borderColor: tokens.border }}
        >
          <div className="flex touch-pan-y">
            {pages.map((p, idx) => {
              const url = resolveMediaUrl(
                (p as any)?.image_url || p.image_path || (p as any)?.url || (p as any)?.path
              );
              const slideKey = String(p.id || p.panel_uid || idx);
              const retry = retryCounts[slideKey] || 0;
              const effectiveUrl =
                url && retry > 0
                  ? `${url}${url.includes("?") ? "&" : "?"}retry=${retry}`
                  : url;
              const isNear = Math.abs(idx - activeIndex) <= 2;
              return (
                <div
                  key={p.id || p.panel_uid || idx}
                  className="min-w-0 shrink-0 grow-0 basis-full flex items-center justify-center bg-neutral-950/90"
                >
                  {url ? (
                    failedSlides[slideKey] ? (
                      <div className="w-full h-[55vh] flex flex-col items-center justify-center gap-3 text-center px-6 text-white/80">
                        <p className="text-xs font-bold">
                          Gambar slide {idx + 1} gagal dimuat
                        </p>
                        <button
                          type="button"
                          onClick={() => {
                            setFailedSlides((prev) => {
                              const next = { ...prev };
                              delete next[slideKey];
                              return next;
                            });
                            setRetryCounts((prev) => ({
                              ...prev,
                              [slideKey]: (prev[slideKey] || 0) + 1,
                            }));
                          }}
                          className="px-4 py-2 rounded-xl bg-white/15 hover:bg-white/25 text-xs font-extrabold text-white transition cursor-pointer"
                        >
                          Muat Ulang Panel
                        </button>
                      </div>
                    ) : (
                      <button type="button" aria-label={`Perbesar slide ${idx + 1}`} onClick={() => setZoomedSlide({ url: effectiveUrl, number: idx + 1 })} className="flex w-full items-center justify-center cursor-zoom-in">
                      <img
                        src={effectiveUrl}
                        alt={`Slide ${idx + 1}`}
                        loading={isNear ? "eager" : "lazy"}
                        decoding="async"
                        draggable={false}
                        onError={(e) => {
                          if (!applyMediaFallbackOnError(e.currentTarget)) {
                            setFailedSlides((prev) => ({ ...prev, [slideKey]: true }));
                          }
                        }}
                        className="w-full h-auto max-h-[78vh] object-contain"
                      />
                      </button>
                    )
                  ) : (
                    <div className="aspect-[4/5] w-full flex items-center justify-center text-xs text-slate-400">
                      Slide {idx + 1} belum tersedia
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </div>

        {/* Desktop Arrow Buttons */}
        <button
          type="button"
          onClick={() => emblaApi?.scrollPrev()}
          disabled={activeIndex <= 0}
          aria-label="Slide sebelumnya"
          className="hidden sm:flex absolute left-2 top-1/2 -translate-y-1/2 h-9 w-9 items-center justify-center rounded-full bg-black/55 text-white backdrop-blur-xs hover:bg-black/75 disabled:opacity-25 cursor-pointer transition"
        >
          <ChevronLeft className="w-5 h-5" />
        </button>
        <button
          type="button"
          onClick={() => emblaApi?.scrollNext()}
          disabled={activeIndex >= pages.length - 1}
          aria-label="Slide berikutnya"
          className="hidden sm:flex absolute right-2 top-1/2 -translate-y-1/2 h-9 w-9 items-center justify-center rounded-full bg-black/55 text-white backdrop-blur-xs hover:bg-black/75 disabled:opacity-25 cursor-pointer transition"
        >
          <ChevronRight className="w-5 h-5" />
        </button>
      </div>

      {/* Indicator & Per-Panel Engagement Bar */}
      <div
        className="mx-auto max-w-[540px] rounded-2xl border px-3.5 py-2.5 flex items-center justify-between gap-3"
        style={{ backgroundColor: tokens.surfaceAlt, borderColor: tokens.border }}
      >
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => emblaApi?.scrollPrev()}
            disabled={activeIndex <= 0}
            className="sm:hidden p-1.5 rounded-lg border disabled:opacity-30 cursor-pointer"
            style={{ borderColor: tokens.border }}
          >
            <ChevronLeft className="w-4 h-4" />
          </button>
          <span className="text-xs font-extrabold tabular-nums">
            Slide {activeIndex + 1} / {pages.length}
          </span>
          <button
            type="button"
            onClick={() => emblaApi?.scrollNext()}
            disabled={activeIndex >= pages.length - 1}
            className="sm:hidden p-1.5 rounded-lg border disabled:opacity-30 cursor-pointer"
            style={{ borderColor: tokens.border }}
          >
            <ChevronRight className="w-4 h-4" />
          </button>
        </div>

        {/* Quick Scrubber Dots (compact for <= 12 slides, progress bar otherwise) */}
        {pages.length <= 12 ? (
          <div className="hidden sm:flex items-center gap-1">
            {pages.map((_, idx) => (
              <button
                key={idx}
                type="button"
                aria-label={`Ke slide ${idx + 1}`}
                onClick={() => emblaApi?.scrollTo(idx)}
                className={`h-1.5 rounded-full transition-all cursor-pointer ${
                  idx === activeIndex ? "w-5" : "w-1.5 opacity-35 hover:opacity-70"
                }`}
                style={{ backgroundColor: tokens.accent }}
              />
            ))}
          </div>
        ) : (
          <div className="hidden sm:block flex-1 max-w-[140px] h-1.5 rounded-full bg-black/15 overflow-hidden">
            <div
              className="h-full rounded-full transition-all"
              style={{
                width: `${Math.round(((activeIndex + 1) / pages.length) * 100)}%`,
                backgroundColor: tokens.accent,
              }}
            />
          </div>
        )}

        <div className="flex items-center gap-1.5">
          {activePanelUid ? (
            <>
              <button
                type="button"
                onClick={handleTogglePanelBookmark}
                title="Simpan Slide"
                className="p-2 rounded-xl border text-xs font-bold inline-flex items-center gap-1 cursor-pointer"
                style={{
                  borderColor: isBookmarked ? tokens.accent : tokens.border,
                  backgroundColor: isBookmarked ? tokens.accent : tokens.surface,
                  color: isBookmarked ? "#fff" : tokens.textPrimary,
                }}
              >
                <Bookmark className="w-3.5 h-3.5" />
              </button>
              <button
                type="button"
                onClick={handleOpenPanelComments}
                title="Komentar Slide"
                className="p-2 rounded-xl border text-xs font-bold inline-flex items-center gap-1 cursor-pointer"
                style={{
                  borderColor: tokens.border,
                  backgroundColor: tokens.surface,
                }}
              >
                <MessageSquare className="w-3.5 h-3.5" />
              </button>
            </>
          ) : null}
          <button
            type="button"
            onClick={handleSharePanel}
            title="Salin Link Slide"
            className="p-2 rounded-xl border text-xs font-bold inline-flex items-center gap-1 cursor-pointer"
            style={{
              borderColor: tokens.border,
              backgroundColor: tokens.surface,
            }}
          >
            <Share2 className="w-3.5 h-3.5" />
          </button>
        </div>
      </div>

      {/* End-of-slide Next/Prev quick card when on the final slide */}
      {activeIndex >= pages.length - 1 && (prevEp || nextEp) ? (
        <div
          className="mx-auto max-w-[540px] rounded-2xl border p-4 flex items-center justify-between gap-3"
          style={{ backgroundColor: tokens.surface, borderColor: tokens.border }}
        >
          <div>
            <p className="text-xs font-extrabold">Akhir Episode</p>
            <p className="text-[11px]" style={{ color: tokens.textSecondary }}>
              Geser atau lanjutkan membaca episode berikutnya
            </p>
          </div>
          {nextEp ? (
            <Link
              href={`/series/${seriesSlug}/${nextEp.episode_number || nextEp.id}`}
              className="pop-btn-primary px-4 py-2 text-xs font-bold shrink-0"
            >
              Lanjut Part Berikutnya
            </Link>
          ) : null}
        </div>
      ) : null}

      {/* Per-Panel Comments Drawer */}
      {panelDrawerUid ? (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-end sm:items-center justify-center p-0 sm:p-4">
          <div
            className="w-full sm:max-w-md rounded-t-2xl sm:rounded-2xl border max-h-[82vh] flex flex-col shadow-2xl"
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
              color: tokens.textPrimary,
            }}
          >
            <div
              className="px-4 py-3 border-b flex items-center justify-between"
              style={{ borderColor: tokens.border }}
            >
              <span className="font-display font-extrabold text-sm">
                Komentar Slide #{activeIndex + 1}
              </span>
              <button
                type="button"
                onClick={() => setPanelDrawerUid(null)}
                className="p-1.5 rounded-lg hover:opacity-70 cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="flex-1 overflow-y-auto p-4 space-y-3">
              {commentsLoading ? (
                <p className="text-xs" style={{ color: tokens.textSecondary }}>
                  Memuat komentar slide...
                </p>
              ) : panelComments.length === 0 ? (
                <p className="text-xs" style={{ color: tokens.textSecondary }}>
                  Belum ada komentar untuk slide ini. Jadilah yang pertama!
                </p>
              ) : (
                panelComments.map((c) => (
                  <div
                    key={c.id}
                    className="rounded-xl border p-3 space-y-1"
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-xs font-extrabold">
                        {c.author?.pen_name || c.author?.name || c.author?.username || "Pembaca"}
                      </span>
                      {user && Number(user.id) === Number(c.author?.id) ? (
                        <button
                          type="button"
                          onClick={() => handleDeletePanelComment(c.id)}
                          className="text-rose-400 hover:text-rose-300 cursor-pointer"
                        >
                          <Trash2 className="w-3.5 h-3.5" />
                        </button>
                      ) : null}
                    </div>
                    <p className="text-xs leading-relaxed whitespace-pre-wrap">
                      {c.body}
                    </p>
                  </div>
                ))
              )}
            </div>

            <form
              onSubmit={handlePostPanelComment}
              className="p-3 border-t flex items-center gap-2"
              style={{ borderColor: tokens.border }}
            >
              <input
                type="text"
                maxLength={1000}
                value={commentInput}
                onChange={(e) => setCommentInput(e.target.value)}
                placeholder={
                  user ? "Tulis komentar untuk slide ini..." : "Login untuk berkomentar..."
                }
                disabled={!user || submittingComment}
                className="pop-input flex-1 text-xs"
              />
              <button
                type="submit"
                disabled={!user || submittingComment}
                className="pop-btn-primary p-2.5 cursor-pointer disabled:opacity-50"
              >
                <Send className="w-4 h-4" />
              </button>
            </form>
          </div>
        </div>
      ) : null}
    </div>
  );
}

