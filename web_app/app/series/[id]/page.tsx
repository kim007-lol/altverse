"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import {
  ArrowLeft,
  Heart,
  Bookmark,
  FolderPlus,
  Coins,
  Flag,
  Play,
  Lock,
  Unlock,
  Eye,
  Smartphone,
  MessageSquare,
  User,
  Share2,
  X,
  Users,
  Layers,
  BookOpen,
  ExternalLink,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import {
  apiGet,
  apiPost,
  applyMediaFallbackOnError,
  getCached,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function SeriesDetailPage() {
  const params = useParams();
  const router = useRouter();
  const rawId = String(params?.id || "");
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

  const cachedSeries =
    getCached(`reader/series/${rawId}`) ?? getCached(`series/${rawId}`);
  const cachedEps =
    getCached(`reader/series/${rawId}/episodes`) ??
    getCached(`series/${rawId}/episodes`);

  const extractSeriesObj = (d: any) => d?.series ?? d;
  const extractEpisodes = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.episodes)) return d.episodes;
    if (Array.isArray(d.items)) return d.items;
    if (Array.isArray(d.data)) return d.data;
    return [];
  };

  const [series, setSeries] = useState<any>(() =>
    extractSeriesObj(cachedSeries?.data)
  );
  const seriesId = Number(series?.id || (Number(rawId) ? Number(rawId) : 0));
  const seriesSlug = series?.slug || rawId;

  const [episodes, setEpisodes] = useState<any[]>(() =>
    extractEpisodes(cachedEps?.data)
  );
  const [episodeSectionTab, setEpisodeSectionTab] = useState<"episodes" | "masterlist">("episodes");
  const [masterlistData, setMasterlistData] = useState<any>(null);
  const [isBookmarked, setIsBookmarked] = useState<boolean>(false);
  const [isLiked, setIsLiked] = useState<boolean>(false);
  const [likesCount, setLikesCount] = useState<number>(0);
  const [isLoading, setIsLoading] = useState<boolean>(!cachedSeries?.data);

  // Modals: Collection, Tip, Report
  const [showCollectionModal, setShowCollectionModal] = useState(false);
  const [collections, setCollections] = useState<any[]>([]);
  const [newCollectionName, setNewCollectionName] = useState("");

  const [showTipModal, setShowTipModal] = useState(false);
  const [tipAmount, setTipAmount] = useState<number>(10);
  const [tipMessage, setTipMessage] = useState("");
  const [isSendingTip, setIsSendingTip] = useState(false);

  const [showReportModal, setShowReportModal] = useState(false);
  const [reportReason, setReportReason] = useState("Konten tidak pantas / spam");
  const [reportDesc, setReportDesc] = useState("");
  const [isReporting, setIsReporting] = useState(false);

  useEffect(() => {
    if (!rawId) return;
    let mounted = true;

    async function loadDetail() {
      const sEndpoint = user ? `reader/series/${rawId}` : `series/${rawId}`;
      const epEndpoint = user
        ? `reader/series/${rawId}/episodes`
        : `series/${rawId}/episodes`;

      const reqs: Promise<any>[] = [
        apiGet(sEndpoint, undefined, { forceRefresh: true }),
        apiGet(epEndpoint, { per_page: 100 }, { forceRefresh: true }),
      ];
      if (user && seriesId) {
        reqs.push(apiGet(`reader/bookmarks/${seriesId}/check`));
      }

      const [sRes, epRes, bmRes] = await Promise.all(reqs);
      if (!mounted) return;

      if (sRes?.success && sRes.data) {
        const sObj = extractSeriesObj(sRes.data);
        setSeries(sObj);
        setLikesCount(Number(sObj?.total_likes || sObj?.likes_count || 0));
        setIsLiked(Boolean(sObj?.is_liked));
        apiGet(`reader/series/${encodeURIComponent(rawId)}/masterlist`)
          .then((mlRes) => {
            if (mounted && mlRes?.success && mlRes.data) {
              setMasterlistData(mlRes.data);
            }
          })
          .catch(() => null);
      }
      if (epRes?.success && epRes.data) {
        setEpisodes(extractEpisodes(epRes.data));
      }
      if (bmRes?.success) {
        setIsBookmarked(Boolean(bmRes.data?.bookmarked ?? bmRes.data?.is_bookmarked));
      }
      setIsLoading(false);
    }

    loadDetail();
    return () => {
      mounted = false;
    };
  }, [rawId, seriesId, user]);

  const handleToggleLike = async () => {
    if (!user) {
      toast.info("Silakan login untuk menyukai karya ini");
      return;
    }
    const prev = isLiked;
    setIsLiked(!prev);
    setLikesCount((c) => (prev ? Math.max(0, c - 1) : c + 1));
    const res = await apiPost(`reader/series/${seriesId}/like`, {});
    if (!res.success) {
      setIsLiked(prev);
      setLikesCount((c) => (prev ? c + 1 : Math.max(0, c - 1)));
      toast.error(res.message);
    }
  };

  const handleToggleBookmark = async () => {
    if (!user) {
      toast.info("Silakan login untuk menyimpan ke bookmark");
      return;
    }
    const prev = isBookmarked;
    setIsBookmarked(!prev);
    const res = await apiPost(`reader/bookmarks/${seriesId}/toggle`, {});
    if (res.success) {
      toast.success(
        !prev ? "Ditambahkan ke Tersimpan" : "Dihapus dari Tersimpan"
      );
    } else {
      setIsBookmarked(prev);
      toast.error(res.message);
    }
  };

  const openCollectionPicker = async () => {
    if (!user) {
      toast.info("Silakan login untuk menyimpan ke Koleksi");
      return;
    }
    setShowCollectionModal(true);
    const res = await apiGet("reader/collections");
    if (res.success) {
      const list = Array.isArray(res.data)
        ? res.data
        : Array.isArray(res.data?.collections)
        ? res.data.collections
        : [];
      setCollections(list);
    }
  };

  const handleCreateAndAddCollection = async () => {
    if (!newCollectionName.trim()) return;
    const res = await apiPost("reader/collections", {
      name: newCollectionName.trim(),
    });
    if (res.success && res.data?.id) {
      await apiPost(`reader/collections/${res.data.id}/series`, {
        series_id: seriesId,
      });
      toast.success(`Ditambahkan ke koleksi "${newCollectionName.trim()}"`);
      setNewCollectionName("");
      setShowCollectionModal(false);
    } else {
      toast.error(res.message || "Gagal membuat koleksi");
    }
  };

  const handleAddToCollection = async (colId: number, colName: string) => {
    const res = await apiPost(`reader/collections/${colId}/series`, {
      series_id: seriesId,
    });
    if (res.success) {
      toast.success(`Ditambahkan ke koleksi "${colName}"`);
      setShowCollectionModal(false);
    } else {
      toast.error(res.message || "Gagal menambahkan ke koleksi");
    }
  };

  const handleSendTip = async (e: React.FormEvent) => {
    e.preventDefault();
    const authorId = series?.author_id ?? series?.author?.id;
    if (!authorId) return;
    const currentCoins = Number(user?.coins ?? user?.coin_balance ?? 0);
    if (tipAmount > currentCoins) {
      toast.error(
        `Saldo koinmu (${currentCoins}) tidak mencukupi untuk kirim tip ${tipAmount} Koin.`
      );
      return;
    }
    setIsSendingTip(true);
    try {
      const res = await apiPost("wallet/tip", {
        author_id: Number(authorId),
        series_id: seriesId,
        amount: Number(tipAmount),
        message: tipMessage.trim(),
      });
      if (res.success) {
        toast.success(`Berhasil mengirim ${tipAmount} Koin ke kreator!`);
        setShowTipModal(false);
        setTipMessage("");
        await refreshProfile();
      } else {
        toast.error(res.message || "Gagal mengirim tip");
      }
    } finally {
      setIsSendingTip(false);
    }
  };

  const handleReportSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isReporting) return;
    if (!user) {
      toast.info("Silakan login untuk mengirim laporan");
      return;
    }
    setIsReporting(true);
    try {
      const res = await apiPost("reports", {
        reportable_type: "series",
        reportable_id: seriesId,
        target_type: "series",
        target_id: seriesId,
        reason: reportReason,
        description: reportDesc.trim(),
      });
      if (res.success) {
        toast.success("Laporan berhasil dikirim ke tim moderasi");
        setShowReportModal(false);
        setReportDesc("");
      } else {
        toast.error(res.message || "Gagal mengirim laporan");
      }
    } finally {
      setIsReporting(false);
    }
  };

  if (isLoading && !series) {
    return (
      <AppShell>
        <div className="space-y-4">
          <div
            style={{ backgroundColor: tokens.surface }}
            className="h-64 rounded-2xl animate-pulse"
          />
          <div
            style={{ backgroundColor: tokens.surface }}
            className="h-96 rounded-2xl animate-pulse"
          />
        </div>
      </AppShell>
    );
  }

  if (!series) {
    return (
      <AppShell>
        <div className="pop-card p-10 text-center space-y-3">
          <div className="font-display font-bold text-base">
            Karya tidak ditemukan
          </div>
          <Link href="/" className="pop-btn-primary inline-block px-5 py-2 text-xs">
            Kembali ke Beranda
          </Link>
        </div>
      </AppShell>
    );
  }

  const cover = resolveMediaUrl(series.cover_url || series.cover_image);
  const author = series.author ?? {};
  const authorId = series.author_id ?? author.id;
  const authorName =
    author.pen_name || author.display_name || author.name || author.username || "Kreator Altverse";
  const auType = String(series.au_type || "classic").toLowerCase();
  const genres = Array.isArray(series.genres) ? series.genres : [];
  const firstEpisode = episodes[0];
  const rawSourceUrl = String(series.source_url || "").trim();
  const normalizedSourceUrl = rawSourceUrl
    ? rawSourceUrl.startsWith("http://") || rawSourceUrl.startsWith("https://")
      ? rawSourceUrl
      : `https://${rawSourceUrl}`
    : "";
  const isWattpadSource = rawSourceUrl.toLowerCase().includes("wattpad");
  const sourceBadgeLabel = isWattpadSource
    ? "TERSEDIA DI WATTPAD"
    : "LINK REFERENSI CERITA";
  const sourceCardTitle = isWattpadSource
    ? "Baca Karya Referensi di Wattpad"
    : "Buka Tautan Karya / Referensi";
  const sourceCardSubtitle = isWattpadSource
    ? "Series ini memiliki tautan resmi ke karya Wattpad kreator"
    : "Kreator mencantumkan link referensi eksternal untuk series ini";
  const sourceCtaLabel = isWattpadSource ? "Buka Wattpad" : "Buka Link";

  return (
    <AppShell>
      <div className="space-y-6">
        <button
          onClick={() => router.back()}
          style={{ color: tokens.textSecondary }}
          className="inline-flex items-center gap-2 text-xs font-bold hover:underline cursor-pointer"
        >
          <ArrowLeft className="w-4 h-4" />
          <span>Kembali</span>
        </button>

        {/* ─── Series Header Card ─── */}
        <div className="pop-card p-5 sm:p-8 flex flex-col md:flex-row gap-6">
          <div
            style={{ backgroundColor: tokens.surfaceAlt }}
            className="w-40 sm:w-52 aspect-[3/4] rounded-2xl overflow-hidden shrink-0 mx-auto md:mx-0 border"
          >
            {cover ? (
              <img
                src={cover}
                alt={series.title}
                onError={(e) => {
                  applyMediaFallbackOnError(e.currentTarget);
                }}
                className="w-full h-full object-cover"
              />
            ) : null}
          </div>

          <div className="flex-1 flex flex-col justify-between space-y-4">
            <div className="space-y-3">
              <div className="flex flex-wrap items-center gap-2">
                <span
                  style={{
                    backgroundColor: tokens.accent,
                    color: "#fff",
                  }}
                  className="px-2.5 py-1 rounded-md border border-black/15 text-[11px] font-extrabold uppercase tracking-wider inline-flex items-center gap-1"
                >
                  {auType === "modern" ? (
                    <>
                      <Smartphone className="w-3.5 h-3.5" />
                      <span>AU Modern Phone</span>
                    </>
                  ) : (
                    <>
                      <MessageSquare className="w-3.5 h-3.5" />
                      <span>AU Classic</span>
                    </>
                  )}
                </span>

                {genres.map((g: any, idx: number) => (
                  <span
                    key={g?.id ?? idx}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="px-2.5 py-1 rounded-lg border text-[11px] font-bold"
                  >
                    {g?.name || g}
                  </span>
                ))}

                {normalizedSourceUrl && (
                  <a
                    href={normalizedSourceUrl}
                    target="_blank"
                    rel="noopener noreferrer"
                    style={{
                      backgroundColor: "#FF6122",
                      color: "#ffffff",
                    }}
                    className="px-2.5 py-1 rounded-md text-[11px] font-extrabold uppercase tracking-wider inline-flex items-center gap-1.5 hover:opacity-90 transition-opacity"
                  >
                    <BookOpen className="w-3.5 h-3.5" />
                    <span>{sourceBadgeLabel}</span>
                    <ExternalLink className="w-3 h-3" />
                  </a>
                )}
              </div>

              <h1 className="font-display text-2xl sm:text-3xl font-extrabold leading-tight">
                {series.title}
              </h1>

              {authorId ? (
                <Link
                  href={`/author-profile/${authorId}`}
                  className="inline-flex items-center gap-2 text-xs font-bold hover:underline"
                  style={{ color: tokens.accent }}
                >
                  <User className="w-4 h-4" />
                  <span>oleh {authorName}</span>
                </Link>
              ) : (
                <div className="text-xs font-bold">oleh {authorName}</div>
              )}

              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs sm:text-sm leading-relaxed whitespace-pre-line"
              >
                {series.synopsis ||
                  series.description ||
                  "Belum ada sinopsis untuk karya ini."}
              </p>

              {normalizedSourceUrl && (
                <a
                  href={normalizedSourceUrl}
                  target="_blank"
                  rel="noopener noreferrer"
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: "rgba(255, 97, 34, 0.55)",
                  }}
                  className="mt-2 p-3.5 rounded-2xl border flex items-center justify-between gap-3 hover:opacity-95 transition-all group"
                >
                  <div className="flex items-center gap-3 min-w-0">
                    <div
                      style={{
                        backgroundColor: "rgba(255, 97, 34, 0.14)",
                        borderColor: "rgba(255, 97, 34, 0.35)",
                      }}
                      className="w-10 h-10 rounded-xl border flex items-center justify-center shrink-0"
                    >
                      <BookOpen
                        className="w-5 h-5"
                        style={{ color: "#FF6122" }}
                      />
                    </div>
                    <div className="min-w-0">
                      <div className="flex items-center gap-1.5 flex-wrap">
                        <span
                          style={{
                            backgroundColor: "#FF6122",
                            color: "#ffffff",
                          }}
                          className="px-1.5 py-0.5 rounded text-[9px] font-extrabold uppercase tracking-wider"
                        >
                          {sourceBadgeLabel}
                        </span>
                      </div>
                      <div className="font-display font-extrabold text-xs sm:text-sm truncate mt-1">
                        {sourceCardTitle}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-[11px] truncate"
                      >
                        {sourceCardSubtitle}
                      </div>
                    </div>
                  </div>

                  <span
                    style={{
                      backgroundColor: "#FF6122",
                      color: "#ffffff",
                    }}
                    className="px-3 py-2 rounded-xl text-xs font-extrabold inline-flex items-center gap-1.5 shrink-0"
                  >
                    <span>{sourceCtaLabel}</span>
                    <ExternalLink className="w-3.5 h-3.5" />
                  </span>
                </a>
              )}
            </div>

            {/* Stats & Action Buttons */}
            <div className="space-y-4 pt-3 border-t" style={{ borderColor: tokens.border }}>
              <div className="flex flex-wrap items-center gap-5 text-xs font-bold">
                <span className="flex items-center gap-1.5">
                  <Eye
                    style={{ color: tokens.accent }}
                    className="w-4 h-4"
                  />
                  <span>
                    {Number(
                      series.total_views ?? series.views_count ?? 0
                    ).toLocaleString("id-ID")}{" "}
                    Views
                  </span>
                </span>
                <span className="flex items-center gap-1.5">
                  <Heart className="w-4 h-4 text-rose-500" />
                  <span>{likesCount.toLocaleString("id-ID")} Suka</span>
                </span>
                <span>{episodes.length} Episode</span>
              </div>

              <div className="flex flex-wrap items-center gap-2.5">
                {firstEpisode && (
                  <Link
                    href={`/series/${seriesSlug}/${firstEpisode.episode_number || firstEpisode.id}`}
                    className="pop-btn-primary px-5 py-2.5 text-xs inline-flex items-center gap-2"
                  >
                    <Play className="w-4 h-4 fill-current" />
                    <span>Mulai Baca Ep. 1</span>
                  </Link>
                )}

                <button
                  onClick={handleToggleLike}
                  style={{
                    backgroundColor: isLiked
                      ? "rgba(244,63,94,0.15)"
                      : tokens.surfaceAlt,
                    borderColor: isLiked ? "#f43f5e" : tokens.border,
                    color: isLiked ? "#f43f5e" : tokens.textPrimary,
                  }}
                  className="px-3.5 py-2.5 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer"
                >
                  <Heart
                    className={`w-4 h-4 ${isLiked ? "fill-current" : ""}`}
                  />
                  <span>{isLiked ? "Disukai" : "Suka"}</span>
                </button>

                <button
                  onClick={handleToggleBookmark}
                  style={{
                    backgroundColor: isBookmarked
                      ? tokens.accent
                      : tokens.surfaceAlt,
                    borderColor: isBookmarked ? tokens.accent : tokens.border,
                    color: isBookmarked ? "#fff" : tokens.textPrimary,
                  }}
                  className="px-3.5 py-2.5 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer"
                >
                  <Bookmark className="w-4 h-4" />
                  <span>{isBookmarked ? "Tersimpan" : "Bookmark"}</span>
                </button>

                <button
                  onClick={openCollectionPicker}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="px-3.5 py-2.5 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer"
                >
                  <FolderPlus className="w-4 h-4" />
                  <span>Koleksi</span>
                </button>

                <button
                  onClick={() => {
                    if (!user) {
                      toast.info("Silakan login untuk mengirim tip koin");
                      return;
                    }
                    setShowTipModal(true);
                  }}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="px-3.5 py-2.5 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 text-amber-400 cursor-pointer"
                >
                  <Coins className="w-4 h-4" />
                  <span>Kirim Tip</span>
                </button>

                <button
                  onClick={() => {
                    if (typeof navigator !== "undefined" && navigator.clipboard) {
                      navigator.clipboard.writeText(window.location.href);
                      toast.success("Tautan karya disalin ke clipboard!");
                    }
                  }}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="p-2.5 rounded-xl border cursor-pointer"
                  title="Bagikan"
                >
                  <Share2 className="w-4 h-4" />
                </button>

                <button
                  onClick={() => setShowReportModal(true)}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                    color: tokens.danger,
                  }}
                  className="p-2.5 rounded-xl border cursor-pointer"
                  title="Laporkan Karya"
                >
                  <Flag className="w-4 h-4" />
                </button>
              </div>
            </div>
          </div>
        </div>

        {/* ─── Episode List ─── */}
        <section className="pop-card p-5 sm:p-6 space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <h2 className="font-display text-lg font-extrabold">
              Daftar Episode ({episodes.length})
            </h2>
            <div
              className="inline-flex rounded-xl border p-1 gap-1"
              style={{ backgroundColor: tokens.surfaceAlt, borderColor: tokens.border }}
            >
              <button
                type="button"
                onClick={() => setEpisodeSectionTab("episodes")}
                className="px-3 py-1.5 rounded-lg text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer transition"
                style={{
                  backgroundColor:
                    episodeSectionTab === "episodes" ? tokens.accent : "transparent",
                  color:
                    episodeSectionTab === "episodes" ? "#fff" : tokens.textSecondary,
                }}
              >
                <BookOpen className="w-3.5 h-3.5" />
                <span>Episode</span>
              </button>
              <button
                type="button"
                onClick={() => setEpisodeSectionTab("masterlist")}
                className="px-3 py-1.5 rounded-lg text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer transition"
                style={{
                  backgroundColor:
                    episodeSectionTab === "masterlist" ? tokens.accent : "transparent",
                  color:
                    episodeSectionTab === "masterlist" ? "#fff" : tokens.textSecondary,
                }}
              >
                <Layers className="w-3.5 h-3.5" />
                <span>Masterlist &amp; Cast</span>
              </button>
            </div>
          </div>

          {episodeSectionTab === "masterlist" ? (
            <div className="space-y-6">
              {Array.isArray(masterlistData?.cast) && masterlistData.cast.length > 0 ? (
                <div className="space-y-2.5">
                  <h3 className="text-xs font-extrabold uppercase tracking-wider flex items-center gap-1.5 opacity-75">
                    <Users className="w-3.5 h-3.5" />
                    <span>Cast ({masterlistData.cast.length})</span>
                  </h3>
                  <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                    {masterlistData.cast.map((c: any) => (
                      <div
                        key={c.id}
                        className="rounded-xl border p-3 flex items-center gap-2.5"
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                      >
                        {c.avatar_path ? (
                          <img
                            src={resolveMediaUrl(c.avatar_path)}
                            alt={c.name}
                            onError={(e) => {
                              applyMediaFallbackOnError(e.currentTarget);
                            }}
                            className="w-10 h-10 rounded-full object-cover shrink-0 border"
                            style={{ borderColor: tokens.border }}
                          />
                        ) : (
                          <div className="w-10 h-10 rounded-full bg-indigo-500/20 text-indigo-300 flex items-center justify-center text-xs font-extrabold shrink-0">
                            {String(c.name || "?").slice(0, 2).toUpperCase()}
                          </div>
                        )}
                        <div className="min-w-0">
                          <div className="text-xs font-extrabold truncate">{c.name}</div>
                          {c.handle ? (
                            <div
                              className="text-[11px] truncate"
                              style={{ color: tokens.textSecondary }}
                            >
                              {c.handle.startsWith("@") ? c.handle : `@${c.handle}`}
                            </div>
                          ) : null}
                        </div>
                      </div>
                    ))}
                  </div>
                </div>
              ) : null}

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                {(Array.isArray(masterlistData?.parts) && masterlistData.parts.length > 0
                  ? masterlistData.parts
                  : episodes.map((ep: any, idx: number) => ({
                      episode_id: ep.id,
                      episode_number: ep.episode_number ?? idx + 1,
                      title: ep.title,
                      coin_price: Number(ep.coin_price ?? ep.price ?? 0),
                      slide_count: Number(ep.pages_count ?? 0),
                      teaser_image: "",
                      first_panel_uid: "",
                    }))
                ).map((part: any, idx: number) => {
                  const epTarget = `/series/${seriesSlug}/${part.episode_number ?? part.episode_id}${
                    part.first_panel_uid
                      ? `?panel=${encodeURIComponent(part.first_panel_uid)}`
                      : ""
                  }`;
                  const thumb = part.teaser_image ? resolveMediaUrl(part.teaser_image) : "";
                  return (
                    <Link
                      key={part.episode_id || idx}
                      href={epTarget}
                      className="rounded-xl border p-3 flex items-center gap-3 hover:opacity-90 transition"
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                    >
                      {thumb ? (
                        <img
                          src={thumb}
                          alt={part.title}
                          onError={(e) => {
                            applyMediaFallbackOnError(e.currentTarget);
                          }}
                          className="w-14 h-16 rounded-lg object-cover shrink-0 border"
                          style={{ borderColor: tokens.border }}
                        />
                      ) : (
                        <div className="w-14 h-16 rounded-lg bg-black/15 flex items-center justify-center text-xs font-extrabold shrink-0">
                          #{part.episode_number ?? idx + 1}
                        </div>
                      )}
                      <div className="min-w-0 flex-1 space-y-1">
                        <div className="text-[11px] font-bold uppercase tracking-wider opacity-70">
                          Part {part.episode_number ?? idx + 1} · {part.slide_count || 0} Slide
                        </div>
                        <div className="text-xs font-extrabold truncate">{part.title}</div>
                        <div
                          className="inline-flex items-center gap-1 text-[11px] font-bold"
                          style={{ color: tokens.accent }}
                        >
                          {Number(part.coin_price || 0) > 0 ? (
                            <>
                              {part.unlocked === true ? (
                                <Unlock className="w-3 h-3 shrink-0" />
                              ) : (
                                <Lock className="w-3 h-3 shrink-0" />
                              )}
                              <span>{part.coin_price} Koin</span>
                            </>
                          ) : (
                            <span>Gratis</span>
                          )}
                        </div>
                      </div>
                    </Link>
                  );
                })}
              </div>
            </div>
          ) : episodes.length === 0 ? (
            <div
              style={{ color: tokens.textSecondary }}
              className="py-8 text-center text-xs"
            >
              Belum ada episode yang dipublikasikan untuk karya ini.
            </div>
          ) : (
            <div className="divide-y" style={{ borderColor: tokens.border }}>
              {episodes.map((ep: any, idx: number) => {
                const epNum = ep.episode_number ?? idx + 1;
                const price = Number(ep.coin_price ?? ep.price ?? 0);
                const isLocked = Boolean(ep.is_locked) && price > 0;
                return (
                  <Link
                    key={ep.id}
                    href={`/series/${seriesSlug}/${ep.episode_number || ep.id}`}
                    className="py-3.5 px-2 flex items-center justify-between gap-4 hover:opacity-85 transition"
                  >
                    <div className="flex items-center gap-3.5 min-w-0">
                      <div
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          color: tokens.accent,
                        }}
                        className="w-10 h-10 rounded-xl flex items-center justify-center font-display font-extrabold text-xs shrink-0"
                      >
                        #{epNum}
                      </div>
                      <div className="min-w-0">
                        <div className="text-sm font-bold truncate">
                          {ep.title || `Episode ${epNum}`}
                        </div>
                        <div
                          style={{ color: tokens.textSecondary }}
                          className="text-[11px] flex items-center gap-3 mt-0.5"
                        >
                          <span>
                            {Number(ep.views_count ?? ep.total_views ?? 0)} views
                          </span>
                          {ep.created_at && (
                            <span>
                              {new Date(ep.created_at).toLocaleDateString(
                                "id-ID",
                                {
                                  day: "numeric",
                                  month: "short",
                                  year: "numeric",
                                }
                              )}
                            </span>
                          )}
                        </div>
                      </div>
                    </div>

                    <div className="shrink-0">
                      {price > 0 ? (
                        <span
                          className={`px-3 py-1 rounded-full text-xs font-extrabold inline-flex items-center gap-1 ${
                            isLocked
                              ? "bg-amber-500/20 text-amber-400"
                              : "bg-emerald-500/20 text-emerald-400"
                          }`}
                        >
                          {isLocked ? (
                            <>
                              <Lock className="w-3.5 h-3.5" />
                              <span>{price} Koin</span>
                            </>
                          ) : (
                            <>
                              <Unlock className="w-3.5 h-3.5" />
                              <span>Terbuka</span>
                            </>
                          )}
                        </span>
                      ) : (
                        <span
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            color: tokens.accent,
                          }}
                          className="px-3 py-1 rounded-full text-xs font-bold"
                        >
                          Gratis
                        </span>
                      )}
                    </div>
                  </Link>
                );
              })}
            </div>
          )}
        </section>

        {/* ─── Modal: Simpan ke Koleksi ─── */}
        {showCollectionModal && (
          <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
            <div className="pop-card w-full max-w-md p-6 space-y-4">
              <div className="flex items-center justify-between">
                <h3 className="font-display font-extrabold text-base">
                  Simpan ke Koleksi
                </h3>
                <button
                  onClick={() => setShowCollectionModal(false)}
                  className="p-1 cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="space-y-2 max-h-48 overflow-y-auto">
                {collections.map((c: any) => (
                  <button
                    key={c.id}
                    onClick={() => handleAddToCollection(c.id, c.name)}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="w-full p-3 rounded-xl border text-left text-xs font-bold flex items-center justify-between hover:opacity-85 cursor-pointer"
                  >
                    <span>{c.name}</span>
                    <span style={{ color: tokens.accent }}>+ Tambah</span>
                  </button>
                ))}
              </div>

              <div className="pt-2 border-t space-y-2" style={{ borderColor: tokens.border }}>
                <label className="block text-xs font-bold">
                  Atau Buat Koleksi Baru
                </label>
                <div className="flex gap-2">
                  <input
                    type="text"
                    placeholder="Nama koleksi baru..."
                    value={newCollectionName}
                    onChange={(e) => setNewCollectionName(e.target.value)}
                    className="pop-input flex-1 text-xs"
                  />
                  <button
                    onClick={handleCreateAndAddCollection}
                    className="pop-btn-primary px-4 py-2 text-xs cursor-pointer"
                  >
                    Buat
                  </button>
                </div>
              </div>
            </div>
          </div>
        )}

        {/* ─── Modal: Kirim Tip ke Author ─── */}
        {showTipModal && (
          <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
            <form
              onSubmit={handleSendTip}
              className="pop-card w-full max-w-md p-6 space-y-4"
            >
              <div className="flex items-center justify-between">
                <h3 className="font-display font-extrabold text-base flex items-center gap-2">
                  <Coins className="w-5 h-5 text-amber-400" />
                  <span>Dukung {authorName}</span>
                </h3>
                <button
                  type="button"
                  onClick={() => setShowTipModal(false)}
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
                className="px-3 py-2 rounded-xl border flex items-center justify-between text-xs"
              >
                <span style={{ color: tokens.textSecondary }}>Saldo Koinmu</span>
                <strong className="text-amber-400">
                  {Number(user?.coins ?? user?.coin_balance ?? 0).toLocaleString("id-ID")} Koin
                </strong>
              </div>

              <div className="grid grid-cols-4 gap-2">
                {[10, 25, 50, 100].map((amt) => (
                  <button
                    key={amt}
                    type="button"
                    onClick={() => setTipAmount(amt)}
                    style={{
                      backgroundColor:
                        tipAmount === amt ? tokens.accent : tokens.surfaceAlt,
                      color: tipAmount === amt ? "#fff" : tokens.textPrimary,
                      borderColor:
                        tipAmount === amt ? tokens.accent : tokens.border,
                    }}
                    className="py-2 rounded-xl border text-xs font-extrabold cursor-pointer"
                  >
                    {amt} Koin
                  </button>
                ))}
              </div>

              <div className="space-y-1">
                <label className="text-xs font-bold">Pesan Dukungan</label>
                <textarea
                  rows={3}
                  value={tipMessage}
                  onChange={(e) => setTipMessage(e.target.value)}
                  placeholder="Semangat terus lanjutin AU-nya kak!"
                  className="pop-input w-full text-xs"
                />
              </div>

              {Number(user?.coins ?? user?.coin_balance ?? 0) < tipAmount && (
                <div className="p-2.5 rounded-xl border border-rose-500/40 bg-rose-500/10 text-[11px] space-y-1">
                  <p className="font-bold text-rose-400">
                    Saldo koinmu kurang untuk mengirim {tipAmount} Koin.
                  </p>
                  <Link
                    href="/wallet"
                    className="inline-block font-extrabold underline text-amber-400"
                  >
                    Top-Up Koin Sekarang →
                  </Link>
                </div>
              )}

              <button
                type="submit"
                disabled={isSendingTip || Number(user?.coins ?? user?.coin_balance ?? 0) < tipAmount}
                className="pop-btn-primary w-full py-2.5 text-xs cursor-pointer disabled:opacity-50"
              >
                {isSendingTip
                  ? "Mengirim Tip..."
                  : `Kirim ${tipAmount} Koin Sekarang`}
              </button>
            </form>
          </div>
        )}

        {/* ─── Modal: Report Series ─── */}
        {showReportModal && (
          <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
            <form
              onSubmit={handleReportSubmit}
              className="pop-card w-full max-w-md p-6 space-y-4"
            >
              <div className="flex items-center justify-between">
                <h3 className="font-display font-extrabold text-base">
                  Laporkan Karya
                </h3>
                <button
                  type="button"
                  onClick={() => setShowReportModal(false)}
                  className="p-1 cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="space-y-1.5">
                <label className="text-xs font-bold">Alasan Laporan</label>
                <select
                  value={reportReason}
                  onChange={(e) => setReportReason(e.target.value)}
                  className="pop-input w-full text-xs"
                >
                  <option value="Konten tidak pantas / spam">
                    Konten tidak pantas / spam
                  </option>
                  <option value="Pelanggaran hak cipta / plagiarisme">
                    Pelanggaran hak cipta / plagiarisme
                  </option>
                  <option value="Ujaran kebencian / pelecehan">
                    Ujaran kebencian / pelecehan
                  </option>
                </select>
              </div>

              <div className="space-y-1.5">
                <label className="text-xs font-bold">Keterangan Tambahan</label>
                <textarea
                  rows={3}
                  value={reportDesc}
                  onChange={(e) => setReportDesc(e.target.value)}
                  placeholder="Jelaskan detail laporan..."
                  className="pop-input w-full text-xs"
                />
              </div>

              <button
                type="submit"
                disabled={isReporting}
                className="pop-btn-primary w-full py-2.5 text-xs cursor-pointer disabled:opacity-50"
              >
                {isReporting ? "Mengirim..." : "Kirim Laporan"}
              </button>
            </form>
          </div>
        )}
      </div>
    </AppShell>
  );
}

