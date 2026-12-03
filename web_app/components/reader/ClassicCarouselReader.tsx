"use client";

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import Link from "next/link";
import useEmblaCarousel from "embla-carousel-react";
import {
  ArrowRight,
  ChevronLeft,
  ChevronRight,
  Columns2,
  Maximize2,
  Rows2,
  X,
} from "lucide-react";
import {
  applyMediaFallbackOnError,
  resolveMediaUrl,
} from "@/lib/api-client";
import {
  clampSlideIndex,
  computePreloadSlideIndices,
  isQualifiedCarouselRead,
  resolvePanelJumpIndex,
  type CarouselSlidePage,
} from "@/lib/classic-fase5-logic";
import { useTranslation } from "@/lib/use-translation";

export type ClassicReadMode = "horizontal" | "vertical";

const READ_MODE_STORAGE_KEY = "altverse_classic_read_mode";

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
  prevEp?: { id: number; episode_number?: number; title?: string; coin_price?: number; is_unlocked?: boolean } | null;
  nextEp?: { id: number; episode_number?: number; title?: string; coin_price?: number; is_unlocked?: boolean } | null;
  onRequestNextEpisode?: () => void;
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
  seriesSlug,
  seriesId,
  episodeId,
  initialPanelUid,
  savedPageNumber,
  tokens,
  prevEp,
  nextEp,
  onRequestNextEpisode,
  onSaveProgress,
  onQualifiedRead,
}: ClassicCarouselReaderProps) {
  const { tr } = useTranslation();

  const [readMode, setReadMode] = useState<ClassicReadMode>("horizontal");
  const [zoomedImageUrl, setZoomedImageUrl] = useState<string | null>(null);

  useEffect(() => {
    if (typeof window === "undefined") return;
    try {
      const saved = window.localStorage.getItem(READ_MODE_STORAGE_KEY);
      if (saved === "horizontal" || saved === "vertical") {
        setReadMode(saved);
      }
    } catch {
      // ignore storage errors
    }
  }, []);

  const handleSetReadMode = useCallback((mode: ClassicReadMode) => {
    setReadMode(mode);
    if (typeof window !== "undefined") {
      try {
        window.localStorage.setItem(READ_MODE_STORAGE_KEY, mode);
      } catch {
        // ignore
      }
    }
  }, []);

  const initialSlideIndex = useMemo(() => {
    const jumpIdx = resolvePanelJumpIndex(pages, initialPanelUid);
    if (jumpIdx >= 0) return jumpIdx;
    if (savedPageNumber && savedPageNumber > 1) {
      return clampSlideIndex(savedPageNumber - 1, pages.length);
    }
    return 0;
  }, [pages, initialPanelUid, savedPageNumber]);

  const [activeIndex, setActiveIndex] = useState<number>(initialSlideIndex);
  const [emblaRef, emblaApi] = useEmblaCarousel({
    loop: false,
    align: "center",
    startIndex: initialSlideIndex,
    skipSnaps: false,
  });

  // Qualified read analytics tracking
  const mountTimeRef = useRef<number>(0);
  const viewedSlidesRef = useRef<Set<number>>(new Set([initialSlideIndex]));
  const qualifiedSentRef = useRef<boolean>(false);
  const verticalItemRefs = useRef<(HTMLDivElement | null)[]>([]);

  useEffect(() => {
    mountTimeRef.current = Date.now();
    viewedSlidesRef.current = new Set([initialSlideIndex]);
    qualifiedSentRef.current = false;
    setActiveIndex(initialSlideIndex);
  }, [episodeId, initialSlideIndex]);

  const activePage = pages[activeIndex] || pages[0];
  const aspectRatioCss = useMemo(() => {
    const raw = String((activePage as any)?.aspect_ratio || "4:5").trim();
    if (raw === "1:1") return "1 / 1";
    if (raw === "9:16") return "9 / 16";
    return "4 / 5";
  }, [(activePage as any)?.aspect_ratio]);

  // Preload active +/- 1 slides
  useEffect(() => {
    const indices = computePreloadSlideIndices(activeIndex, pages.length);
    indices.forEach((idx) => {
      const p = pages[idx];
      if (!p) return;
      const src = resolveMediaUrl(
        (p as any).image_url || (p as any).url || p.image_path
      );
      if (src && typeof window !== "undefined") {
        const img = new window.Image();
        img.src = src;
      }
    });
  }, [activeIndex, pages]);

  // Sync Embla carousel events when in horizontal mode
  useEffect(() => {
    if (!emblaApi || readMode !== "horizontal") return;
    emblaApi.scrollTo(activeIndex, true);

    const onSelect = () => {
      const idx = emblaApi.selectedScrollSnap();
      setActiveIndex(idx);
      viewedSlidesRef.current.add(idx);

      const total = Math.max(1, pages.length);
      const pct = Math.min(100, Math.round(((idx + 1) / total) * 100));
      onSaveProgress?.(idx + 1, pct, pages[idx]?.panel_uid ?? null);

      const dwellMs =
        mountTimeRef.current > 0 ? Date.now() - mountTimeRef.current : 0;
      const reachedEnd = idx >= pages.length - 1;
      if (
        !qualifiedSentRef.current &&
        isQualifiedCarouselRead({
          dwellMs,
          slidesViewed: viewedSlidesRef.current.size,
          reachedEnd,
        })
      ) {
        qualifiedSentRef.current = true;
        onQualifiedRead?.({
          dwellMs,
          slidesViewed: viewedSlidesRef.current.size,
          reachedEnd,
        });
      }
    };

    emblaApi.on("select", onSelect);
    return () => {
      emblaApi.off("select", onSelect);
    };
  }, [emblaApi, readMode, pages, onSaveProgress, onQualifiedRead]);

  // Track active slide in vertical scroll mode via IntersectionObserver
  useEffect(() => {
    if (readMode !== "vertical" || pages.length === 0) return;
    const observer = new IntersectionObserver(
      (entries) => {
        let bestIdx = -1;
        let bestRatio = 0;
        for (const entry of entries) {
          if (entry.isIntersecting && entry.intersectionRatio > bestRatio) {
            const idx = Number((entry.target as HTMLElement).dataset.slideIdx);
            if (!Number.isNaN(idx)) {
              bestIdx = idx;
              bestRatio = entry.intersectionRatio;
            }
          }
        }
        if (bestIdx >= 0) {
          setActiveIndex(bestIdx);
          viewedSlidesRef.current.add(bestIdx);
          const total = Math.max(1, pages.length);
          const pct = Math.min(100, Math.round(((bestIdx + 1) / total) * 100));
          onSaveProgress?.(bestIdx + 1, pct, pages[bestIdx]?.panel_uid ?? null);

          const dwellMs =
            mountTimeRef.current > 0 ? Date.now() - mountTimeRef.current : 0;
          const reachedEnd = bestIdx >= pages.length - 1;
          if (
            !qualifiedSentRef.current &&
            isQualifiedCarouselRead({
              dwellMs,
              slidesViewed: viewedSlidesRef.current.size,
              reachedEnd,
            })
          ) {
            qualifiedSentRef.current = true;
            onQualifiedRead?.({
              dwellMs,
              slidesViewed: viewedSlidesRef.current.size,
              reachedEnd,
            });
          }
        }
      },
      { threshold: [0.35, 0.6] }
    );

    verticalItemRefs.current.forEach((el) => {
      if (el) observer.observe(el);
    });

    return () => observer.disconnect();
  }, [readMode, pages, onSaveProgress, onQualifiedRead]);

  const handleNext = useCallback(() => {
    if (activeIndex < pages.length - 1) {
      emblaApi?.scrollNext();
    } else if (nextEp && onRequestNextEpisode) {
      onRequestNextEpisode();
    }
  }, [activeIndex, pages.length, emblaApi, nextEp, onRequestNextEpisode]);

  const handlePrev = useCallback(() => {
    if (activeIndex > 0) {
      emblaApi?.scrollPrev();
    }
  }, [activeIndex, emblaApi]);

  // Keyboard navigation (horizontal mode + lightbox close)
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      const target = e.target as HTMLElement | null;
      if (
        target &&
        (target.tagName === "INPUT" ||
          target.tagName === "TEXTAREA" ||
          target.isContentEditable)
      ) {
        return;
      }
      if (e.key === "Escape" && zoomedImageUrl) {
        setZoomedImageUrl(null);
        return;
      }
      if (readMode !== "horizontal") return;
      if (e.key === "ArrowRight" || e.key === " ") {
        e.preventDefault();
        handleNext();
      } else if (e.key === "ArrowLeft") {
        e.preventDefault();
        handlePrev();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [readMode, handleNext, handlePrev, zoomedImageUrl]);

  const progressPct =
    pages.length > 0 ? Math.round(((activeIndex + 1) / pages.length) * 100) : 0;

  if (pages.length === 0) {
    return null;
  }

  return (
    <div className="w-full max-w-[540px] mx-auto select-none">
      {/* Top Reader Controls Strip: Slide Counter + Horizontal/Vertical Toggle */}
      <div className="flex items-center justify-between gap-2 mb-3 px-1">
        <div className="flex items-center gap-2">
          <span
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
              color: tokens.textPrimary,
            }}
            className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full border text-xs font-extrabold tabular-nums shadow-xs"
          >
            <span>
              {activeIndex + 1} / {pages.length}
            </span>
          </span>
          <span
            style={{ color: tokens.textSecondary }}
            className="text-[11px] font-semibold hidden sm:inline"
          >
            {readMode === "horizontal"
              ? tr("Swipe or use arrow keys", "Geser atau pakai tombol panah")
              : tr("Vertical scroll mode", "Mode gulir vertikal")}
          </span>
        </div>

        {/* Mode Toggle: Geser (Default) vs Vertikal */}
        <div
          style={{
            backgroundColor: tokens.surface,
            borderColor: tokens.border,
          }}
          className="inline-flex items-center p-0.5 rounded-xl border shadow-xs"
          role="group"
          aria-label={tr("Reading mode", "Mode baca")}
        >
          <button
            type="button"
            onClick={() => handleSetReadMode("horizontal")}
            style={{
              backgroundColor:
                readMode === "horizontal" ? tokens.accent : "transparent",
              color:
                readMode === "horizontal" ? "#ffffff" : tokens.textSecondary,
            }}
            className="inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg text-[11px] font-bold transition cursor-pointer"
            title={tr("Horizontal swipe mode", "Mode geser horizontal")}
          >
            <Columns2 className="w-3.5 h-3.5" />
            <span>{tr("Swipe", "Geser")}</span>
          </button>
          <button
            type="button"
            onClick={() => handleSetReadMode("vertical")}
            style={{
              backgroundColor:
                readMode === "vertical" ? tokens.accent : "transparent",
              color:
                readMode === "vertical" ? "#ffffff" : tokens.textSecondary,
            }}
            className="inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg text-[11px] font-bold transition cursor-pointer"
            title={tr("Vertical scroll mode", "Mode gulir vertikal")}
          >
            <Rows2 className="w-3.5 h-3.5" />
            <span>{tr("Vertical", "Vertikal")}</span>
          </button>
        </div>
      </div>

      {/* Mode 1: Horizontal Carousel (Default) */}
      {readMode === "horizontal" ? (
        <div className="space-y-3">
          <div className="relative group">
            <div
              ref={emblaRef}
              className="overflow-hidden rounded-2xl border shadow-lg bg-zinc-950"
              style={{ borderColor: tokens.border }}
            >
              <div className="flex">
                {pages.map((page, idx) => {
                  const imgUrl = resolveMediaUrl(
                    (page as any).image_url || (page as any).url || page.image_path
                  );
                  return (
                    <div
                      key={page.id ?? page.panel_uid ?? idx}
                      className="flex-[0_0_100%] min-w-0 relative flex items-center justify-center bg-zinc-950"
                      style={{ aspectRatio: aspectRatioCss }}
                    >
                      {imgUrl ? (
                        <>
                          <img
                            src={imgUrl}
                            alt={`Slide ${idx + 1}`}
                            loading={idx <= 1 ? "eager" : "lazy"}
                            draggable={false}
                            onError={(e) => {
                              applyMediaFallbackOnError(e.currentTarget);
                            }}
                            className="w-full h-full object-contain"
                          />
                          <button
                            type="button"
                            onClick={() => setZoomedImageUrl(imgUrl)}
                            aria-label={tr("Zoom slide", "Perbesar slide")}
                            className="absolute top-3 right-3 p-2 rounded-full bg-black/55 hover:bg-black/75 text-white opacity-0 group-hover:opacity-100 focus:opacity-100 transition cursor-pointer backdrop-blur-xs"
                          >
                            <Maximize2 className="w-3.5 h-3.5" />
                          </button>
                        </>
                      ) : (
                        <div className="p-8 text-center text-xs text-zinc-400">
                          {tr("Slide image unavailable", "Gambar slide tidak tersedia")}
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            </div>

            {/* Prev Slide Arrow */}
            {activeIndex > 0 && (
              <button
                type="button"
                onClick={handlePrev}
                aria-label={tr("Previous slide", "Slide sebelumnya")}
                className="absolute left-2.5 top-1/2 -translate-y-1/2 w-10 h-10 rounded-full bg-black/60 hover:bg-black/80 text-white flex items-center justify-center shadow-md backdrop-blur-xs transition cursor-pointer"
              >
                <ChevronLeft className="w-5 h-5" />
              </button>
            )}

            {/* Next Slide Arrow (or Next Episode trigger on last slide) */}
            {(activeIndex < pages.length - 1 || nextEp) && (
              <button
                type="button"
                onClick={handleNext}
                aria-label={
                  activeIndex < pages.length - 1
                    ? tr("Next slide", "Slide berikutnya")
                    : tr("Next episode", "Episode berikutnya")
                }
                style={
                  activeIndex === pages.length - 1 && nextEp
                    ? { backgroundColor: tokens.accent }
                    : undefined
                }
                className="absolute right-2.5 top-1/2 -translate-y-1/2 w-10 h-10 rounded-full bg-black/60 hover:bg-black/80 text-white flex items-center justify-center shadow-md backdrop-blur-xs transition cursor-pointer"
              >
                {activeIndex === pages.length - 1 && nextEp ? (
                  <ArrowRight className="w-5 h-5" />
                ) : (
                  <ChevronRight className="w-5 h-5" />
                )}
              </button>
            )}
          </div>

          {/* Clean Progress Bar + Quick Slide Dots (NO per-slide bookmark/comment/share) */}
          <div className="px-1 space-y-2">
            <div
              className="h-1.5 w-full rounded-full overflow-hidden"
              style={{ backgroundColor: tokens.surfaceAlt }}
            >
              <div
                className="h-full rounded-full transition-all duration-200"
                style={{
                  width: `${progressPct}%`,
                  backgroundColor: tokens.accent,
                }}
              />
            </div>

            {pages.length > 1 && pages.length <= 20 && (
              <div className="flex items-center justify-center gap-1.5 flex-wrap pt-0.5">
                {pages.map((p, idx) => {
                  const isActive = idx === activeIndex;
                  return (
                    <button
                      key={p.id ?? p.panel_uid ?? idx}
                      type="button"
                      onClick={() => emblaApi?.scrollTo(idx)}
                      aria-label={`Slide ${idx + 1}`}
                      style={{
                        backgroundColor: isActive
                          ? tokens.accent
                          : tokens.border,
                      }}
                      className={`h-1.5 rounded-full transition-all cursor-pointer ${
                        isActive ? "w-5" : "w-1.5 opacity-60 hover:opacity-100"
                      }`}
                    />
                  );
                })}
              </div>
            )}
          </div>

          {/* End-of-slide Next Episode Prompt Banner when on the last slide */}
          {activeIndex === pages.length - 1 && (
            <div
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
              }}
              className="rounded-2xl border p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-3 shadow-xs"
            >
              <div className="min-w-0">
                <div
                  style={{ color: tokens.textSecondary }}
                  className="text-[11px] font-bold uppercase tracking-wider"
                >
                  {tr("End of Episode", "Akhir Episode")}
                </div>
                <div className="font-display font-extrabold text-sm truncate mt-0.5">
                  {nextEp
                    ? `${tr("Up next", "Selanjutnya")}: Ep. ${
                        nextEp.episode_number ?? nextEp.id
                      }${nextEp.title ? ` · ${nextEp.title}` : ""}`
                    : tr(
                        "You have reached the latest episode!",
                        "Kamu sudah sampai di episode terbaru!"
                      )}
                </div>
              </div>
              <div className="flex items-center gap-2 shrink-0">
                {prevEp && (
                  <Link
                    href={`/series/${seriesSlug || seriesId}/${
                      prevEp.episode_number ?? prevEp.id
                    }`}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="px-3 py-2 rounded-xl border text-xs font-bold hover:opacity-90 transition"
                  >
                    {tr("Prev", "Sebelumnya")}
                  </Link>
                )}
                {nextEp && onRequestNextEpisode ? (
                  <button
                    type="button"
                    onClick={onRequestNextEpisode}
                    className="pop-btn-primary px-4 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer"
                  >
                    <span>{tr("Next Episode", "Episode Berikutnya")}</span>
                    <ArrowRight className="w-3.5 h-3.5" />
                  </button>
                ) : (
                  <Link
                    href={`/series/${seriesSlug || seriesId}`}
                    className="pop-btn-primary px-4 py-2 text-xs inline-flex items-center gap-1.5"
                  >
                    <span>{tr("Back to Series", "Kembali ke Seri")}</span>
                  </Link>
                )}
              </div>
            </div>
          )}
        </div>
      ) : (
        /* Mode 2: Vertical Scroll Stack */
        <div className="space-y-3">
          {pages.map((page, idx) => {
            const imgUrl = resolveMediaUrl(
              (page as any).image_url || (page as any).url || page.image_path
            );
            return (
              <div
                key={page.id ?? page.panel_uid ?? idx}
                ref={(el) => {
                  verticalItemRefs.current[idx] = el;
                }}
                data-slide-idx={idx}
                style={{ borderColor: tokens.border }}
                className="relative rounded-2xl overflow-hidden border bg-zinc-950 shadow-sm group"
              >
                {imgUrl ? (
                  <>
                    <img
                      src={imgUrl}
                      alt={`Slide ${idx + 1}`}
                      loading={idx <= 2 ? "eager" : "lazy"}
                      onError={(e) => {
                        applyMediaFallbackOnError(e.currentTarget);
                      }}
                      className="w-full h-auto block object-contain"
                    />
                    <button
                      type="button"
                      onClick={() => setZoomedImageUrl(imgUrl)}
                      aria-label={tr("Zoom slide", "Perbesar slide")}
                      className="absolute top-3 right-3 p-2 rounded-full bg-black/55 hover:bg-black/75 text-white opacity-0 group-hover:opacity-100 focus:opacity-100 transition cursor-pointer backdrop-blur-xs"
                    >
                      <Maximize2 className="w-3.5 h-3.5" />
                    </button>
                  </>
                ) : (
                  <div className="p-10 text-center text-xs text-zinc-400">
                    {tr("Slide image unavailable", "Gambar slide tidak tersedia")}
                  </div>
                )}
              </div>
            );
          })}

          {/* Bottom End-of-Episode Card in Vertical Mode */}
          <div
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
            }}
            className="rounded-2xl border p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-3 shadow-xs"
          >
            <div className="min-w-0">
              <div
                style={{ color: tokens.textSecondary }}
                className="text-[11px] font-bold uppercase tracking-wider"
              >
                {tr("End of Episode", "Akhir Episode")}
              </div>
              <div className="font-display font-extrabold text-sm truncate mt-0.5">
                {nextEp
                  ? `${tr("Up next", "Selanjutnya")}: Ep. ${
                      nextEp.episode_number ?? nextEp.id
                    }${nextEp.title ? ` · ${nextEp.title}` : ""}`
                  : tr(
                      "You have reached the latest episode!",
                      "Kamu sudah sampai di episode terbaru!"
                    )}
              </div>
            </div>
            <div className="flex items-center gap-2 shrink-0">
              {nextEp && onRequestNextEpisode ? (
                <button
                  type="button"
                  onClick={onRequestNextEpisode}
                  className="pop-btn-primary px-4 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer"
                >
                  <span>{tr("Next Episode", "Episode Berikutnya")}</span>
                  <ArrowRight className="w-3.5 h-3.5" />
                </button>
              ) : (
                <Link
                  href={`/series/${seriesSlug || seriesId}`}
                  className="pop-btn-primary px-4 py-2 text-xs inline-flex items-center gap-1.5"
                >
                  <span>{tr("Back to Series", "Kembali ke Seri")}</span>
                </Link>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Fullscreen Zoom Lightbox */}
      {zoomedImageUrl && (
        <div
          className="fixed inset-0 z-50 bg-black/90 backdrop-blur-sm flex items-center justify-center p-4"
          onClick={() => setZoomedImageUrl(null)}
        >
          <button
            type="button"
            onClick={() => setZoomedImageUrl(null)}
            aria-label={tr("Close zoom", "Tutup perbesaran")}
            className="absolute top-4 right-4 p-2.5 rounded-full bg-white/15 hover:bg-white/25 text-white transition cursor-pointer"
          >
            <X className="w-5 h-5" />
          </button>
          <img
            src={zoomedImageUrl}
            alt={tr("Zoomed slide", "Slide diperbesar")}
            onClick={(e) => e.stopPropagation()}
            className="max-w-full max-h-[90dvh] object-contain rounded-xl shadow-2xl"
          />
        </div>
      )}
    </div>
  );
}
