"use client";

import React, { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import {
  ArrowLeft,
  Check,
  Copy,
  Plus,
  MessageSquare,
  Smartphone,
  Image as ImageIcon,
  Send,
  Trash2,
  Coins,
  FileJson,
  X,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { buildEpisodePromoCopy } from "@/lib/classic-export-helpers";
import {
  fetchClassicEpisodeBackup,
  triggerClassicBackupDownload,
} from "@/lib/classic-studio-api";
import {
  apiDelete,
  apiGet,
  apiPost,
  getCached,
} from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";
import { AuthorEpisodeEditor } from "@/components/shared/author-episode-editor";
import { externalReviewLabel } from "@/lib/external-link-reader";
import { useAuthStore } from "@/lib/auth-store";
import { AIStoryMemoryButton, AIStoryPartner } from "@/components/studio/ai/ai-story-partner";
import { useTranslation } from "@/lib/use-translation";

export default function AuthorEpisodeManagementPage() {
  const params = useParams();
  const router = useRouter();
  const seriesId = Number(params?.id);
  const tokens = useThemeStore((s) => s.tokens);
  const { user, isInitialized } = useAuthStore();
  const { locale, t } = useTranslation();
  const loadVersion = useRef(0);

  const formatReviewLabel = (value: unknown) =>
    locale === "id"
      ? externalReviewLabel(value)
      : value === "approved"
      ? "Approved"
      : value === "rejected"
      ? "Needs revision"
      : "Pending review";

  const extractEpisodes = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.episodes)) return d.episodes;
    if (Array.isArray(d.items)) return d.items;
    return [];
  };

  const cachedEps = user && isInitialized ? getCached(`author/series/${seriesId}/episodes`) : null;
  const [episodes, setEpisodes] = useState<any[]>(() =>
    extractEpisodes(cachedEps?.data)
  );
  const [series, setSeries] = useState<any>(null);
  const [isLoading, setIsLoading] = useState<boolean>(!cachedEps?.data);
  const [loadError, setLoadError] = useState("");

  // Create Episode Modal
  const [showCreateModal, setShowCreateModal] = useState(false);
  const [editingEpisode, setEditingEpisode] = useState<any>(null);
  const [copiedPromoEpId, setCopiedPromoEpId] = useState<number | null>(null);
  const [backingUpEpId, setBackingUpEpId] = useState<number | null>(null);
  const externalEntryConsumed = useRef(false);
  const hasSeriesFormat = Boolean(user && isInitialized) && (series?.au_type === "classic" || series?.au_type === "modern");
  const isModernSeries = series?.au_type === "modern";
  useEffect(() => {
    if (!isModernSeries || externalEntryConsumed.current) return;
    if (new URLSearchParams(window.location.search).get("newSource") !== "external") return;
    externalEntryConsumed.current = true;
    setEditingEpisode({ modern_source_type: "external_link" });
    setShowCreateModal(true);
    window.history.replaceState(null, "", window.location.pathname);
  }, [isModernSeries]);

  const loadData = async (force = false) => {
    if (!isInitialized || !user || !seriesId) return;
    const version = ++loadVersion.current;
    setLoadError("");
    if (force) setIsLoading(true);
    const [epRes, sRes] = await Promise.all([
      apiGet(`author/series/${seriesId}/episodes`, undefined, {
        forceRefresh: force,
      }),
      apiGet(`author/series/${seriesId}`, undefined, { forceRefresh: force }),
    ]);
    if (version !== loadVersion.current) return;
    if (epRes.success) {
      const list = extractEpisodes(epRes.data);
      setEpisodes(list);

    }
    if (sRes.success && sRes.data) {
      const loadedSeries = sRes.data.series ?? sRes.data;
      setSeries(loadedSeries);
      if (!["classic", "modern"].includes(loadedSeries.au_type)) setLoadError(t.authorEpisodes.formatUnreadableError);
    } else setLoadError(sRes.message || t.authorEpisodes.seriesLoadError);
    if (!epRes.success) setLoadError(epRes.message || t.authorEpisodes.episodesLoadError);
    setIsLoading(false);
  };

  useEffect(() => {
    setSeries(null);
    setEpisodes([]);
    setIsLoading(true);
    setLoadError("");
    if (!seriesId || !isInitialized || !user) return;
    void loadData(true);
    return () => { loadVersion.current++; };
  }, [seriesId, user?.id, isInitialized]);

  const handlePublishEpisode = async (epId: number) => {
    const res = await apiPost(`author/episodes/${epId}/publish`, {});
    if (res.success) {
      toast.success(t.authorEpisodes.episodePublishedToast);
      loadData(true);
    } else {
      toast.error(res.message || t.authorEpisodes.publishEpisodeFailedToast);
    }
  };

  const handleDeleteEpisode = async (epId: number, epTitle: string) => {
    if (!window.confirm(t.authorEpisodes.confirmDeleteEpisode(epTitle))) return;
    const res = await apiDelete(`author/episodes/${epId}`);
    if (res.success) {
      toast.success(t.authorEpisodes.episodeDeletedToast);
      setEpisodes((prev) => prev.filter((x) => x.id !== epId));
    } else {
      toast.error(res.message || t.authorEpisodes.deleteEpisodeFailedToast);
    }
  };

  const handleBackupClassicEpisode = async (epId: number) => {
    if (backingUpEpId !== null) return;
    setBackingUpEpId(epId);
    try {
      const res = await fetchClassicEpisodeBackup(epId);
      if (!res.success || !res.data?.backup) {
        toast.error(
          res.message ||
            (locale === "id"
              ? "Gagal mengunduh cadangan JSON episode."
              : "Failed to download episode JSON backup."),
        );
        return;
      }
      const filename = res.data.filename || `episode-${epId}.altverse.json`;
      triggerClassicBackupDownload(filename, res.data.backup);
      toast.success(
        locale === "id"
          ? `Cadangan diunduh: ${filename}`
          : `Backup downloaded: ${filename}`,
      );
    } finally {
      setBackingUpEpId(null);
    }
  };

  const handleCopyEpisodePromo = async (ep: any, epNum: number) => {
    const slugOrId = series?.slug || seriesId;
    const origin =
      typeof window !== "undefined" ? window.location.origin : "https://altverse.web.id";
    const url = `${origin}/series/${encodeURIComponent(String(slugOrId))}/${epNum}`;
    const promoText = buildEpisodePromoCopy({
      seriesTitle: series?.title || `Series #${seriesId}`,
      episodeNumber: epNum,
      episodeTitle: ep.title || `${t.common.episode} ${epNum}`,
      synopsis: ep.synopsis || ep.description || series?.synopsis || "",
      url,
      locale: locale === "en" ? "en" : "id",
    });
    try {
      if (navigator?.clipboard?.writeText) {
        await navigator.clipboard.writeText(promoText);
      } else {
        const ta = document.createElement("textarea");
        ta.value = promoText;
        ta.style.position = "fixed";
        ta.style.opacity = "0";
        document.body.appendChild(ta);
        ta.select();
        document.execCommand("copy");
        document.body.removeChild(ta);
      }
      setCopiedPromoEpId(Number(ep.id));
      toast.success(
        locale === "id"
          ? "Judul, sinopsis & tautan episode tersalin."
          : "Episode title, synopsis & link copied.",
      );
      window.setTimeout(() => {
        setCopiedPromoEpId((curr) => (curr === Number(ep.id) ? null : curr));
      }, 2000);
    } catch {
      toast.error(
        locale === "id"
          ? "Gagal menyalin ke clipboard."
          : "Failed to copy to clipboard.",
      );
    }
  };

  return (
    <AppShell>
      <div className="space-y-6">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div className="space-y-1">
            <button
              onClick={() => router.push("/author/series")}
              style={{ color: tokens.textSecondary }}
              className="inline-flex items-center gap-1.5 text-xs font-bold hover:underline cursor-pointer"
            >
              <ArrowLeft className="w-4 h-4" />
              <span>{t.authorEpisodes.backToSeriesList}</span>
            </button>
            <h1 className="font-display text-2xl font-extrabold">
              {t.authorEpisodes.episodeTitlePrefix} {series?.title || `${t.common.series} #${seriesId}`}
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {!hasSeriesFormat
                ? t.authorEpisodes.formatLoadingHint
                : isModernSeries
                ? t.authorEpisodes.modernSeriesHint
                : t.authorEpisodes.classicSeriesHint}
            </p>
          </div>

          <button
            onClick={() => { setEditingEpisode(null); setShowCreateModal(true); }}
            disabled={!hasSeriesFormat}
            className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
          >
            <Plus className="w-4 h-4" />
            <span>{t.authorEpisodes.addNewEpisodeBtn}</span>
          </button>
          <AIStoryMemoryButton seriesId={seriesId} />
        </div>

        {loadError && <div role="alert" className="pop-card space-y-3 p-4 text-sm">
          <p className="text-pretty">{loadError}</p>
          <button type="button" disabled={isLoading} className="pop-btn-outline min-h-10 px-3 py-2 text-xs" onClick={() => void loadData(true)}>{t.authorEpisodes.reloadSeriesBtn}</button>
        </div>}

        {/* Episodes List */}
        {isLoading ? (
          <div className="space-y-3">
            {Array.from({ length: 3 }).map((_, i) => (
              <div
                key={i}
                style={{ backgroundColor: tokens.surface }}
                className="h-24 rounded-2xl animate-pulse"
              />
            ))}
          </div>
        ) : episodes.length === 0 ? (
          <div className="pop-card p-10 text-center space-y-3">
            <div className="font-display font-bold text-sm">
              {t.authorEpisodes.emptyEpisodesTitle}
            </div>
            <button
              onClick={() => { setEditingEpisode(null); setShowCreateModal(true); }}
              className="pop-btn-primary px-5 py-2 text-xs cursor-pointer"
            >
              {t.authorEpisodes.createFirstEpisodeBtn}
            </button>
          </div>
        ) : (
          <div className="space-y-3">
            {episodes.map((ep: any, idx: number) => {
              const epNum = ep.episode_number ?? idx + 1;
              const status = String(ep.status || "draft").toLowerCase();
              const price = Number(ep.coin_price ?? ep.price ?? 0);

              return (
                <div
                  key={ep.id}
                  className="pop-card p-4 sm:p-5 flex flex-col lg:flex-row lg:items-center justify-between gap-4"
                >
                  <div className="space-y-1">
                    <div className="flex items-center gap-2 flex-wrap">
                      <span
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          color: tokens.accent,
                        }}
                        className="px-2.5 py-0.5 rounded-lg text-xs font-extrabold"
                      >
                        {t.common.episode} #{epNum}
                      </span>
                      <span
                        className={`px-2 py-0.5 rounded-md text-[10px] font-extrabold uppercase ${
                          status === "published"
                            ? "bg-emerald-500/20 text-emerald-400"
                            : "bg-amber-500/20 text-amber-400"
                        }`}
                      >
                        {status === "published" ? t.common.published : status === "draft" ? t.common.draft : status}
                      </span>
                      {price > 0 && (
                        <span className="px-2 py-0.5 rounded-md text-[10px] font-extrabold bg-amber-500/20 text-amber-400 inline-flex items-center gap-1">
                          <Coins className="w-3 h-3" />
                          <span>{price} {t.common.coins}</span>
                        </span>
                      )}
                    </div>
                    <h3 className="font-display font-extrabold text-base">
                      {ep.title || `${t.common.episode} ${epNum}`}
                    </h3>
                  </div>

                  {/* Direct Studio Launchers */}
                  <div className="flex flex-wrap items-center gap-2">
                    {!hasSeriesFormat ? (
                      <span className="px-3.5 py-2 rounded-xl border text-xs" style={{ borderColor: tokens.border, color: tokens.textSecondary }}>
                        {t.authorEpisodes.loadingFormatBadge}
                      </span>
                    ) : isModernSeries && ep.modern_source_type === "external_link" ? (
                      <button type="button" className="pop-btn-outline px-3 py-2 text-xs" onClick={() => { setEditingEpisode(ep); setShowCreateModal(true); }}>{t.authorEpisodes.editLinkPrefix}{formatReviewLabel(ep.external_review_status)}</button>
                    ) : isModernSeries ? (
                      <Link
                        href={`/author/episodes/${ep.id}/modern-studio?seriesId=${seriesId}`}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-3.5 py-2 rounded-lg border text-xs font-bold inline-flex items-center gap-1.5 hover:opacity-85"
                      >
                        <Smartphone
                          style={{ color: tokens.accent }}
                          className="w-3.5 h-3.5"
                        />
                        <span>{t.authorEpisodes.openModernStudioBtn}</span>
                      </Link>
                    ) : (
                      <Link
                        href={`/author/episodes/${ep.id}/classic-studio?seriesId=${seriesId}`}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-3.5 py-2 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 hover:opacity-85"
                      >
                        <MessageSquare
                          style={{ color: tokens.accent }}
                          className="w-3.5 h-3.5"
                        />
                        <span>{t.authorEpisodes.openClassicStudioBtn}</span>
                      </Link>
                    )}

                    {!isModernSeries && (
                      <Link
                        href={`/author/episodes/${ep.id}/pages?seriesId=${seriesId}`}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-3.5 py-2 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 hover:opacity-85"
                      >
                        <ImageIcon className="w-3.5 h-3.5 text-sky-400" />
                        <span>{t.authorEpisodes.pagesAndBgmBtn}</span>
                      </Link>
                    )}

                    {!isModernSeries && hasSeriesFormat && (
                      <button
                        type="button"
                        disabled={backingUpEpId === Number(ep.id)}
                        onClick={() => void handleBackupClassicEpisode(Number(ep.id))}
                        className="pop-btn-outline min-h-[44px] px-3 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
                      >
                        <FileJson className="w-3.5 h-3.5" style={{ color: tokens.accent }} />
                        <span>
                          {backingUpEpId === Number(ep.id)
                            ? locale === "id"
                              ? "Mengunduh..."
                              : "Downloading..."
                            : locale === "id"
                              ? "Cadangkan JSON"
                              : "Backup JSON"}
                        </span>
                      </button>
                    )}

                    <button type="button" className="pop-btn-outline px-3 py-2 text-xs" onClick={() => { setEditingEpisode(ep); setShowCreateModal(true); }}>{t.authorEpisodes.editEpisodeAndMusicBtn}</button>
                    <button
                      type="button"
                      onClick={() => void handleCopyEpisodePromo(ep, epNum)}
                      className={`pop-btn-outline min-h-[40px] px-3 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer ${
                        copiedPromoEpId === Number(ep.id)
                          ? "border-emerald-500/60 text-emerald-400"
                          : ""
                      }`}
                    >
                      {copiedPromoEpId === Number(ep.id) ? (
                        <>
                          <Check className="w-3.5 h-3.5" />
                          <span>{locale === "id" ? "Tersalin" : "Copied"}</span>
                        </>
                      ) : (
                        <>
                          <Copy className="w-3.5 h-3.5" />
                          <span>
                            {locale === "id"
                              ? "Salin Judul + Sinopsis + Tautan"
                              : "Copy Title + Synopsis + Link"}
                          </span>
                        </>
                      )}
                    </button>
                    {ep.modern_source_type === "external_link" && <AIStoryPartner episodeId={Number(ep.id)} seriesId={seriesId} mode="external" />}

                    {status !== "published" && (
                      <button
                        onClick={() => handlePublishEpisode(ep.id)}
                        disabled={ep.modern_source_type === "external_link" && ep.external_review_status !== "approved"}
                        className="pop-btn-primary px-3.5 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer"
                      >
                        <Send className="w-3.5 h-3.5" />
                        <span>{t.authorEpisodes.publishBtn}</span>
                      </button>
                    )}

                    <button
                      onClick={() =>
                        handleDeleteEpisode(ep.id, ep.title || `Ep ${epNum}`)
                      }
                      style={{ color: tokens.danger }}
                      className="p-2 rounded-xl hover:opacity-80 cursor-pointer"
                      aria-label={t.common.delete}
                    >
                      <Trash2 className="w-4 h-4" />
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        )}

        {showCreateModal && <AuthorEpisodeEditor
          key={editingEpisode?.id || "new"}
          seriesId={seriesId} auType={series?.au_type || "classic"}
          episode={editingEpisode} nextNumber={episodes.length + 1}
          onClose={() => setShowCreateModal(false)}
          onSaved={(saved, openStudio) => {
            setShowCreateModal(false);
            if (openStudio && saved?.id) router.push(`/author/episodes/${saved.id}/${isModernSeries ? "modern-studio" : "classic-studio"}?seriesId=${seriesId}`);
            else void loadData(true);
          }}
        />}
      </div>
    </AppShell>
  );
}

