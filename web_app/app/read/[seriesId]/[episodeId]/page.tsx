"use client";

import React, { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import {
  ArrowLeft,
  Heart,
  MessageSquare,
  Lock,
  Coins,
  Volume2,
  VolumeX,
  Play,
  Pause,
  Sun,
  Moon,
  ChevronLeft,
  ChevronRight,
  Send,
  Trash2,
  X,
} from "lucide-react";
import { toast } from "sonner";
import { ClassicAuRenderer } from "@/components/reader/classic-au-renderer";
import { ModernPhonePlayer } from "@/components/reader/modern-phone-player";
import {
  apiDelete,
  apiGet,
  apiPost,
  parseJsonSafe,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function ReadingPage() {
  const params = useParams();
  const router = useRouter();
  const seriesId = Number(params?.seriesId);
  const episodeId = Number(params?.episodeId);
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const [episode, setEpisode] = useState<any>(null);
  const [pages, setPages] = useState<any[]>([]);
  const [previewPages, setPreviewPages] = useState<any[]>([]);
  const [auType, setAuType] = useState<string>("classic");
  const [phoneConfig, setPhoneConfig] = useState<any>({});
  const [auScript, setAuScript] = useState<any>(null);
  const [characters, setCharacters] = useState<any[]>([]);
  const [isLocked, setIsLocked] = useState<boolean>(false);
  const [isUnlocking, setIsUnlocking] = useState<boolean>(false);
  const [isLiked, setIsLiked] = useState<boolean>(false);
  const [likeCount, setLikeCount] = useState<number>(0);
  const [allEpisodes, setAllEpisodes] = useState<any[]>([]);
  const [isLoading, setIsLoading] = useState<boolean>(true);
  const [readerDarkOverride, setReaderDarkOverride] = useState<boolean | null>(
    null
  );

  // Music Player state
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const [isPlayingMusic, setIsPlayingMusic] = useState(false);
  const [isMuted, setIsMuted] = useState(false);

  // Comment Drawer state
  const [showComments, setShowComments] = useState(false);
  const [comments, setComments] = useState<any[]>([]);
  const [commentText, setCommentText] = useState("");
  const [isPostingComment, setIsPostingComment] = useState(false);

  useEffect(() => {
    if (!seriesId || !episodeId) return;
    let mounted = true;

    async function loadEpisode() {
      setIsLoading(true);
      const readEpEndpoint = user
        ? `reader/series/${seriesId}/episodes/${episodeId}`
        : `episodes/${episodeId}/read`;
      const listEpEndpoint = user
        ? `reader/series/${seriesId}/episodes`
        : `series/${seriesId}/episodes`;

      const [epRes, listRes] = await Promise.all([
        apiGet(readEpEndpoint),
        apiGet(listEpEndpoint),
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
        setEpisode(epObj ?? { id: episodeId });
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
        setEpisode(epObj);
        setIsLocked(lockedFlag);
        if (Array.isArray(payload.preview_pages)) {
          setPreviewPages(payload.preview_pages);
        }
        setPages(
          Array.isArray(payload.pages)
            ? payload.pages
            : Array.isArray(epObj.pages)
            ? epObj.pages
            : []
        );
        setAuType(
          String(
            payload.au_type || epObj.au_type || payload.series?.au_type || "classic"
          ).toLowerCase()
        );
        setPhoneConfig(
          parseJsonSafe(payload.phone_config ?? epObj.phone_config, {})
        );
        setAuScript(
          parseJsonSafe(payload.au_script ?? epObj.au_script, {})
        );
        setCharacters(
          parseJsonSafe(
            payload.characters ?? epObj.characters ?? payload.series?.characters,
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

        // Record reading progress & analytics asynchronously
        if (user && !lockedFlag) {
          apiPost(`reader/series/${seriesId}/episodes/${episodeId}/progress`, {
            last_read_page: 1,
            progress_percentage: 100,
          }).catch(() => null);
          apiPost("track/read", {
            episode_id: episodeId,
            last_page: 1,
            progress: 100,
          }).catch(() => null);
        }
      }
      setIsLoading(false);
    }

    loadEpisode();
    return () => {
      mounted = false;
    };
  }, [seriesId, episodeId, user]);

  // Prefetch first 3 comic pages in browser cache
  useEffect(() => {
    if (pages.length === 0 || typeof window === "undefined") return;
    pages.slice(0, 3).forEach((p: any) => {
      const url = resolveMediaUrl(p?.image_url || p?.url);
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
    setIsUnlocking(true);
    try {
      const res = await apiPost(`reader/episodes/${episodeId}/unlock`, {});
      if (res.success) {
        toast.success("Episode berhasil dibuka!");
        setIsLocked(false);
        await refreshProfile();
        window.location.reload();
      } else {
        toast.error(res.message || "Koin tidak mencukupi untuk membuka episode");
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
      `reader/series/${seriesId}/episodes/${episodeId}/like`,
      {}
    );
    if (!res.success) {
      setIsLiked(prev);
      setLikeCount((c) => (prev ? c + 1 : Math.max(0, c - 1)));
    }
  };

  const loadComments = async () => {
    setShowComments(true);
    const res = await apiGet(`episodes/${episodeId}/comments`);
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
    if (!commentText.trim()) return;
    setIsPostingComment(true);
    try {
      const res = await apiPost(`episodes/${episodeId}/comments`, {
        content: commentText.trim(),
      });
      if (res.success) {
        setCommentText("");
        loadComments();
        toast.success("Komentar terkirim");
      } else {
        toast.error(res.message || "Gagal mengirim komentar");
      }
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

  const musicUrl = resolveMediaUrl(
    episode?.music_path || episode?.music_url || episode?.audio_url
  );
  const blocks: any[] = Array.isArray(auScript)
    ? auScript
    : Array.isArray(auScript?.blocks)
    ? auScript.blocks
    : [];
  const hasModernCheckpoints =
    auType === "modern" ||
    (Array.isArray(auScript?.checkpoints) && auScript.checkpoints.length > 0) ||
    Object.keys(phoneConfig || {}).length > 0;

  const currentIdx = allEpisodes.findIndex((e) => Number(e.id) === episodeId);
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
            href={`/series/${seriesId}`}
            className="p-2 rounded-xl hover:opacity-80 transition"
            style={{ backgroundColor: tokens.surfaceAlt }}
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
              {hasModernCheckpoints
                ? "Mode Simulasi HP Modern"
                : blocks.length > 0
                ? "Mode Cerita AU Klasik"
                : `${pages.length} Halaman Komik`}
            </div>
          </div>
        </div>

        {/* Reader Toolbar Controls */}
        <div className="flex items-center gap-2">
          {musicUrl && (
            <>
              <audio ref={audioRef} src={musicUrl} loop />
              <button
                onClick={() => {
                  if (!audioRef.current) return;
                  if (isPlayingMusic) {
                    audioRef.current.pause();
                    setIsPlayingMusic(false);
                  } else {
                    audioRef.current.play().catch(() => null);
                    setIsPlayingMusic(true);
                  }
                }}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-2.5 py-1.5 rounded-xl border text-xs font-bold flex items-center gap-1 cursor-pointer"
              >
                {isPlayingMusic ? (
                  <Pause className="w-3.5 h-3.5 text-amber-400" />
                ) : (
                  <Play className="w-3.5 h-3.5" />
                )}
                <span className="hidden sm:inline">BGM</span>
              </button>
              <button
                onClick={() => {
                  if (!audioRef.current) return;
                  audioRef.current.muted = !isMuted;
                  setIsMuted(!isMuted);
                }}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="p-2 rounded-xl border cursor-pointer"
              >
                {isMuted ? (
                  <VolumeX className="w-4 h-4" />
                ) : (
                  <Volume2 className="w-4 h-4" />
                )}
              </button>
            </>
          )}

          <button
            onClick={() =>
              setReaderDarkOverride((prev) =>
                prev === null ? !tokens.isDark : !prev
              )
            }
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-2 rounded-xl border cursor-pointer"
            title="Ubah Terang / Gelap Kanvas Baca"
          >
            {(readerDarkOverride ?? tokens.isDark) ? (
              <Sun className="w-4 h-4 text-amber-400" />
            ) : (
              <Moon className="w-4 h-4 text-indigo-500" />
            )}
          </button>

          <button
            onClick={handleToggleLike}
            style={{
              backgroundColor: isLiked
                ? "rgba(244,63,94,0.15)"
                : tokens.surfaceAlt,
              borderColor: isLiked ? "#f43f5e" : tokens.border,
              color: isLiked ? "#f43f5e" : tokens.textPrimary,
            }}
            className="px-3 py-1.5 rounded-xl border text-xs font-bold flex items-center gap-1 cursor-pointer"
          >
            <Heart className={`w-4 h-4 ${isLiked ? "fill-current" : ""}`} />
            <span>{likeCount}</span>
          </button>

          <button
            onClick={loadComments}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="px-3 py-1.5 rounded-xl border text-xs font-bold flex items-center gap-1 cursor-pointer"
          >
            <MessageSquare className="w-4 h-4" />
            <span className="hidden sm:inline">Komentar</span>
          </button>
        </div>
      </header>

      {/* ─── Reading Canvas Body ─── */}
      <main className="flex-1 max-w-4xl w-full mx-auto px-2 sm:px-4 py-6">
        {isLoading ? (
          <div className="space-y-4 max-w-xl mx-auto">
            <div
              style={{ backgroundColor: tokens.surface }}
              className="h-96 rounded-2xl animate-pulse"
            />
          </div>
        ) : isLocked ? (
          /* Preview Pages + Paywall Card */
          <div className="space-y-6">
            {previewPages.length > 0 && (
              <div className="max-w-2xl mx-auto space-y-2">
                <div className="text-center text-xs font-extrabold uppercase tracking-wider text-amber-500">
                  Cuplikan Gratis ({previewPages.length} Halaman Pertama)
                </div>
                {previewPages.map((p: any, idx: number) => {
                  const imgUrl = resolveMediaUrl(p.image_url || p.url);
                  if (!imgUrl) return null;
                  return (
                    <img
                      key={p.id ?? idx}
                      src={imgUrl}
                      alt={`Cuplikan Halaman ${idx + 1}`}
                      className="w-full h-auto block select-none rounded-xl opacity-95"
                    />
                  );
                })}
              </div>
            )}
            <div className="max-w-md mx-auto my-12 pop-card p-8 text-center space-y-5">
              <div
                style={{ backgroundColor: tokens.surfaceAlt }}
                className="w-16 h-16 rounded-2xl mx-auto flex items-center justify-center text-amber-400"
              >
                <Lock className="w-8 h-8" />
              </div>
              <div className="space-y-1.5">
                <h2 className="font-display text-xl font-extrabold">
                  Episode Terkunci
                </h2>
                <p style={{ color: tokens.textSecondary }} className="text-xs">
                  Buka episode ini menggunakan koin untuk melanjutkan membaca dan mendukung kreator secara langsung.
                </p>
              </div>
              <div className="p-3.5 rounded-xl bg-amber-500/10 border border-amber-500/30 text-amber-400 font-extrabold text-sm flex items-center justify-center gap-2">
                <Coins className="w-4 h-4" />
                <span>
                  Harga:{" "}
                  {episode?.coin_price ??
                    episode?.price_coins ??
                    episode?.price ??
                    15}{" "}
                  Koin
                </span>
              </div>
              <button
                onClick={handleUnlockEpisode}
                disabled={isUnlocking}
                className="pop-btn-primary w-full py-3 text-xs cursor-pointer"
              >
                {isUnlocking ? "Membuka Episode..." : "Buka Episode Sekarang"}
              </button>
              <Link
                href="/wallet"
                style={{ color: tokens.accent }}
                className="block text-xs font-bold hover:underline"
              >
                Top-Up atau Klaim Koin Harian di Dompet
              </Link>
            </div>
          </div>
        ) : (
          <div className="space-y-8">
            {/* 1. Modern Phone Interactive Player */}
            {hasModernCheckpoints && (
              <ModernPhonePlayer
                seriesId={seriesId}
                phoneConfig={phoneConfig}
                auScript={auScript}
              />
            )}

            {/* 2. Classic AU Blocks */}
            {blocks.length > 0 && (
              <ClassicAuRenderer blocks={blocks} characters={characters} />
            )}

            {/* 3. Comic / Image Pages */}
            {pages.length > 0 && (
              <div className="max-w-2xl mx-auto flex flex-col items-center">
                {pages.map((p: any, idx: number) => {
                  const imgUrl = resolveMediaUrl(p.image_url || p.url);
                  return (
                    <img
                      key={p.id ?? idx}
                      src={imgUrl}
                      alt={`Halaman ${p.page_number ?? idx + 1}`}
                      loading={idx < 2 ? "eager" : "lazy"}
                      className="w-full h-auto select-none"
                    />
                  );
                })}
              </div>
            )}

            {!hasModernCheckpoints && blocks.length === 0 && pages.length === 0 && (
              <div className="pop-card p-10 text-center text-xs">
                Episode ini belum memiliki halaman komik atau blok skrip AU.
              </div>
            )}
          </div>
        )}
      </main>

      {/* ─── Prev / Next Episode Footer Bar ─── */}
      <footer
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
          color: tokens.textPrimary,
        }}
        className="border-t px-4 py-4"
      >
        <div className="max-w-3xl mx-auto flex items-center justify-between gap-4">
          {prevEp ? (
            <Link
              href={`/read/${seriesId}/${prevEp.id}`}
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
            href={`/series/${seriesId}`}
            style={{ color: tokens.accent }}
            className="text-xs font-extrabold hover:underline"
          >
            Daftar Episode
          </Link>

          {nextEp ? (
            <Link
              href={`/read/${seriesId}/${nextEp.id}`}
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

      {/* ─── Slide-Over Comment Drawer ─── */}
      {showComments && (
        <div className="fixed inset-0 z-50 bg-black/65 flex justify-end">
          <div
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
              color: tokens.textPrimary,
            }}
            className="w-full max-w-md h-full border-l flex flex-col"
          >
            <div
              style={{ borderColor: tokens.border }}
              className="p-4 border-b flex items-center justify-between"
            >
              <h3 className="font-display font-extrabold text-sm">
                Komentar Episode ({comments.length})
              </h3>
              <button
                onClick={() => setShowComments(false)}
                className="p-1 cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="flex-1 p-4 space-y-3 overflow-y-auto">
              {comments.length === 0 ? (
                <div
                  style={{ color: tokens.textSecondary }}
                  className="text-center text-xs py-12"
                >
                  Belum ada komentar. Jadilah yang pertama berkomentar!
                </div>
              ) : (
                comments.map((c: any) => {
                  const cu = c.user ?? {};
                  const cname =
                    cu.display_name || cu.name || cu.username || "Reader";
                  return (
                    <div
                      key={c.id}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="p-3 rounded-xl border space-y-1.5 text-xs"
                    >
                      <div className="flex items-center justify-between">
                        <span className="font-extrabold">{cname}</span>
                        {user && Number(user.id) === Number(c.user_id ?? cu.id) && (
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
