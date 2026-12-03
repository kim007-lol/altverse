'use client';

import React, { Suspense, useEffect, useState } from 'react';
import { useParams, useRouter, useSearchParams } from 'next/navigation';
import {
  ArrowLeft,
  Upload,
  ArrowUp,
  ArrowDown,
  Trash2,
  Music,
  Send,
  Image as ImageIcon,
} from 'lucide-react';
import { toast } from 'sonner';
import { AppShell } from '@/components/layout/app-shell';
import {
  apiDelete,
  apiGet,
  apiPatch,
  apiPost,
  apiUploadMedia,
  invalidateApiCache,
  resolveMediaUrl,
} from '@/lib/api-client';
import { useThemeStore } from '@/lib/theme-store';
import { useLanguageStore } from '@/lib/language-store';
import { EpisodeMusicPanel } from '@/components/shared/episode-music-panel';
import { AIStoryPartner } from '@/components/studio/ai/ai-story-partner';

function AuthorPageEditorContent() {
  const params = useParams();
  const searchParams = useSearchParams();
  const router = useRouter();
  const episodeId = Number(params?.id);
  const seriesId = Number(searchParams.get('seriesId') || 0);
  const tokens = useThemeStore((s) => s.tokens);
  const locale = useLanguageStore((s) => s.locale);
  const tr = (enText: string, idText: string) => (locale === 'id' ? idText : enText);

  const [pages, setPages] = useState<any[]>([]);
  const [episode, setEpisode] = useState<any>(null);
  const [isClassicSeries, setIsClassicSeries] = useState(false);
  const [isFormatKnown, setIsFormatKnown] = useState(false);
  const [limits, setLimits] = useState<any>(null);
  const [isUploading, setIsUploading] = useState(false);

  const effectiveSeriesId = seriesId || Number(episode?.series_id || 0);

  const loadPages = async () => {
    const [epRes, limRes] = await Promise.all([
      apiGet(`author/episodes/${episodeId}`, undefined, { forceRefresh: true }),
      apiGet('author/uploads/limits'),
    ]);
    if (epRes.success && epRes.data) {
      const ep = epRes.data.episode ?? epRes.data;
      setEpisode(ep);

      const sId = seriesId || Number(ep.series_id || 0);
      if (sId > 0) {
        const sRes = await apiGet<any>(`author/series/${sId}`, undefined, {
          forceRefresh: true,
        });
        const sObj = sRes.data?.series ?? sRes.data;
        const format = String(sObj?.au_type || ep?.au_type || '').toLowerCase();
        const classic = format === 'classic';
        setIsClassicSeries(classic);
        setIsFormatKnown(format === 'classic' || format === 'modern');
        if (classic) {
          const pRes = await apiGet(`author/episodes/${episodeId}/pages`, undefined, {
            forceRefresh: true,
          });
          if (pRes.success) {
            const list = Array.isArray(pRes.data)
              ? pRes.data
              : Array.isArray(pRes.data?.data)
                ? pRes.data.data
                : Array.isArray(pRes.data?.pages)
                  ? pRes.data.pages
                  : [];
            setPages(list);
          }
        } else {
          setPages([]);
        }
      } else {
        setIsFormatKnown(false);
      }
    } else {
      setIsFormatKnown(false);
    }
    if (limRes.success && limRes.data) {
      setLimits(limRes.data);
    }
  };

  useEffect(() => {
    if (!episodeId) return;
    loadPages();
  }, [episodeId]);

  const handleUploadPages = async (files: FileList | null) => {
    if (!files || files.length === 0) return;
    setIsUploading(true);
    let successCount = 0;
    try {
      const fileList = Array.from(files);
      if (isClassicSeries) {
        const uploadedItems: Array<{
          r2_key: string;
          mime_type: string;
          width: number;
          height: number;
        }> = [];
        for (const file of fileList) {
          const upRes = await apiUploadMedia(file, 'page');
          const imagePath = upRes.data?.path;
          if (!upRes.success || !imagePath) {
            toast.error(upRes.message || tr(`Failed to upload file ${file.name}`, `Gagal mengunggah file ${file.name}`));
            continue;
          }
          const upData = upRes.data as unknown as Record<string, unknown>;
          uploadedItems.push({
            r2_key: imagePath,
            mime_type: upRes.data?.mime || file.type || 'image/webp',
            width: Number(upData?.width || 1080),
            height: Number(upData?.height || 1350),
          });
        }
        // Sinkronkan per batch 20 slide agar classic_panels & cnt_pages seragam 1:1.
        for (let i = 0; i < uploadedItems.length; i += 20) {
          const chunk = uploadedItems.slice(i, i + 20);
          const syncRes = await apiPost<{ panels: any[] }>(
            `author/episodes/${episodeId}/panels/upload-slides`,
            { items: chunk },
          );
          if (!syncRes.success) {
            toast.error(
              syncRes.message || tr('Failed to sync photos to Classic Studio', 'Gagal menyinkronkan foto ke Studio Classic'),
            );
            continue;
          }
          successCount += syncRes.data?.panels?.length || chunk.length;
        }
      } else {
        for (const file of fileList) {
          const upRes = await apiUploadMedia(file, 'page');
          const imagePath = upRes.data?.path;
          if (!upRes.success || !imagePath) {
            toast.error(upRes.message || tr(`Failed to upload file ${file.name}`, `Gagal mengunggah file ${file.name}`));
            continue;
          }

          // Kontrak backend: POST /author/episodes/:id/pages dengan { "image_path": "<path>" }
          const attachRes = await apiPost(
            `author/episodes/${episodeId}/pages`,
            {
              image_path: imagePath,
            },
          );

          if (!attachRes.success) {
            toast.error(
              attachRes.message || tr(`Failed to attach page ${file.name}`, `Gagal menempelkan halaman ${file.name}`),
            );
            continue;
          }

          successCount += 1;
        }
      }

      if (effectiveSeriesId > 0) {
        invalidateApiCache(`author/series/${effectiveSeriesId}/episodes`);
      }
      await loadPages();

      if (successCount > 0) {
        toast.success(
          isClassicSeries
            ? tr(
                `${successCount} photos synced to Classic Studio & Reader Carousel!`,
                `${successCount} foto disinkronkan ke Studio Classic & Carousel Pembaca!`,
              )
            : tr(
                `${successCount} visual pages added and saved!`,
                `${successCount} halaman visual berhasil ditambahkan dan terverifikasi tersimpan!`,
              ),
        );
      } else {
        toast.error(tr('Failed to add visual pages. Please try again.', 'Gagal menambahkan halaman visual. Silakan coba lagi.'));
      }
    } catch (err: any) {
      toast.error(err?.message || tr('An error occurred while processing pages', 'Terjadi kesalahan saat memproses halaman'));
    } finally {
      setIsUploading(false);
    }
  };

  const handleMovePage = async (idx: number, dir: -1 | 1) => {
    const targetIdx = idx + dir;
    if (targetIdx < 0 || targetIdx >= pages.length) return;
    const prev = pages;
    const next = [...pages];
    const [moved] = next.splice(idx, 1);
    next.splice(targetIdx, 0, moved);
    setPages(next);

    const payload = next
      .map((p, orderIdx) => ({ id: Number(p.id), order: orderIdx + 1 }))
      .filter((p) => Number.isFinite(p.id) && p.id > 0);
    if (payload.length === 0) return;

    const res = await apiPatch(`author/episodes/${episodeId}/reorder`, {
      pages: payload,
    });
    if (!res.success) {
      setPages(prev);
      toast.error(res.message || tr('Failed to update page order', 'Gagal memperbarui urutan halaman'));
    } else if (effectiveSeriesId > 0) {
      invalidateApiCache(`author/series/${effectiveSeriesId}/episodes`);
    }
  };

  const handleDeletePage = async (pageId: number) => {
    const res = await apiDelete(`author/pages/${pageId}`);
    if (res.success) {
      setPages((prev) =>
        prev
          .filter((p) => p.id !== pageId)
          .map((p, idx) => ({ ...p, page_number: idx + 1, order: idx + 1 }))
      );
      if (effectiveSeriesId > 0) {
        invalidateApiCache(`author/series/${effectiveSeriesId}/episodes`);
      }
      toast.success(tr('Page deleted', 'Halaman dihapus'));
    } else {
      toast.error(res.message || tr('Failed to delete page', 'Gagal menghapus halaman'));
    }
  };

  const handlePublish = async () => {
    const res = await apiPost(`author/episodes/${episodeId}/publish`, {});
    if (res.success) {
      if (effectiveSeriesId > 0) {
        invalidateApiCache(`author/series/${effectiveSeriesId}/episodes`);
      }
      toast.success(tr('Episode published successfully!', 'Episode berhasil dipublikasikan!'));
      if (effectiveSeriesId) router.push(`/author/series/${effectiveSeriesId}/episodes`);
    } else {
      toast.error(res.message);
    }
  };

  return (
    <AppShell>
      <div className="space-y-6">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div className="space-y-1">
            <button
              onClick={() =>
                seriesId
                  ? router.push(`/author/series/${seriesId}/episodes`)
                  : router.back()
              }
              style={{ color: tokens.textSecondary }}
              className="inline-flex items-center gap-1.5 text-xs font-bold hover:underline cursor-pointer"
            >
              <ArrowLeft className="w-4 h-4" />
              <span>{tr('Back to Episode List', 'Kembali ke Daftar Episode')}</span>
            </button>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <ImageIcon style={{ color: tokens.accent }} className="w-6 h-6" />
              <span>
                Visual Page & BGM Editor -{' '}
                {episode?.title || `Episode #${episodeId}`}
              </span>
            </h1>
            {limits && (
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                {tr('Page size limit: max', 'Batas ukuran halaman: maks')}{' '}
                {Math.round(
                  Number(limits.max_page_bytes ?? 8388608) / (1024 * 1024),
                )}{' '}
                {tr('MB per image', 'MB per gambar')}
              </p>
            )}
          </div>

          <div className="flex flex-wrap items-center gap-2">
            {isClassicSeries && (
              <button
                onClick={() =>
                  router.push(
                    `/author/episodes/${episodeId}/classic-studio${
                      effectiveSeriesId ? `?seriesId=${effectiveSeriesId}` : ''
                    }`,
                  )
                }
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-4 py-2.5 rounded-xl border text-xs font-bold cursor-pointer"
              >
                {tr('Open Classic Studio', 'Buka Studio Classic')}
              </button>
            )}
            <button
              onClick={handlePublish}
              className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
            >
              <Send className="w-4 h-4" />
              <span>{tr('Publish Episode', 'Terbitkan Episode')}</span>
            </button>
          </div>
        </div>

        {!isFormatKnown ? (
          <section className="pop-card p-5 text-sm" style={{ color: tokens.textSecondary }}>
            {tr('Verifying series format before opening the page editor...', 'Memastikan format seri sebelum membuka editor halaman...')}
          </section>
        ) : !isClassicSeries ? (
          <section className="pop-card p-5 space-y-2 text-sm">
            <h2 className="font-display font-extrabold">{tr('This series uses AU Modern', 'Karya ini memakai AU Modern')}</h2>
            <p style={{ color: tokens.textSecondary }}>
              {tr(
                'The visual page editor is for AU Classic series. Background music is also available in AU Modern Studio. For this series, open AU Modern Studio and add photos or media directly to your scenes.',
                'Editor halaman visual adalah alur AU Classic. Musik latar juga tersedia di Studio AU Modern. Untuk karya ini, gunakan Studio AU Modern dan tambahkan foto atau media langsung pada adegannya.',
              )}
            </p>
            <button
              onClick={() => router.push(`/author/episodes/${episodeId}/modern-studio${effectiveSeriesId ? `?seriesId=${effectiveSeriesId}` : ''}`)}
              className="pop-btn-primary px-4 py-2 text-xs"
            >
              {tr('Open AU Modern Studio', 'Buka Studio AU Modern')}
            </button>
          </section>
        ) : (
          <>
        <EpisodeMusicPanel episodeId={episodeId} />
        {isClassicSeries && <AIStoryPartner episodeId={episodeId} seriesId={effectiveSeriesId} mode="photo" disabled={isUploading} />}

        {/* Multi-Page Upload Dropzone */}
        <section className="pop-card p-6 text-center space-y-3 border-dashed border-2">
          <Upload
            style={{ color: tokens.accent }}
            className="w-8 h-8 mx-auto"
          />
          <div className="font-display font-extrabold text-sm">
            {tr('Upload Visual Pages / Episode Images', 'Unggah Halaman Visual / Gambar Episode')}
          </div>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            {tr(
              'You can select multiple images at once. The server automatically optimizes images for object storage.',
              'Kamu bisa memilih banyak gambar sekaligus. Server otomatis mengoptimasi gambar ke penyimpanan objek.',
            )}
          </p>
          <label className="pop-btn-primary px-6 py-2.5 text-xs inline-flex items-center gap-2 cursor-pointer">
            <Upload className="w-4 h-4" />
            <span>
              {isUploading ? tr('Uploading Pages...', 'Mengunggah Halaman...') : tr('Select Page Images', 'Pilih Gambar Halaman')}
            </span>
            <input
              type="file"
              accept="image/*"
              multiple
              className="hidden"
              onChange={(e) => handleUploadPages(e.target.files)}
            />
          </label>
        </section>

        {/* Pages Grid & Reorder */}
        <section className="space-y-3">
          <h2 className="font-display font-extrabold text-base">
            {tr(`Page Order (${pages.length})`, `Urutan Halaman (${pages.length})`)}
          </h2>

          {pages.length === 0 ? (
            <div className="pop-card p-8 text-center text-xs">
              {tr('No visual pages have been uploaded for this episode yet.', 'Belum ada halaman visual yang diunggah untuk episode ini.')}
            </div>
          ) : (
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4">
              {pages.map((p: any, idx: number) => {
                const imgUrl = resolveMediaUrl(
                  p.image_url || p.image_path || p.url || p.path,
                );
                return (
                  <div
                    key={p.id ?? idx}
                    className="pop-card overflow-hidden flex flex-col justify-between"
                  >
                    <div
                      style={{ backgroundColor: tokens.surfaceAlt }}
                      className="aspect-[3/4] w-full overflow-hidden relative"
                    >
                      {imgUrl && (
                        <img
                          src={imgUrl}
                          alt={tr(`Page ${idx + 1}`, `Hal ${idx + 1}`)}
                          className="w-full h-full object-cover"
                        />
                      )}
                      <span className="absolute top-2 left-2 px-2 py-0.5 rounded-md text-[10px] font-black bg-black/75 text-white">
                        {tr(`Page #${idx + 1}`, `Hal #${idx + 1}`)}
                      </span>
                    </div>

                    <div className="p-2.5 flex items-center justify-between">
                      <div className="flex items-center gap-1">
                        <button
                          onClick={() => handleMovePage(idx, -1)}
                          disabled={idx === 0}
                          style={{ backgroundColor: tokens.surfaceAlt }}
                          className="p-1.5 rounded-lg disabled:opacity-40 cursor-pointer"
                          title={tr('Move Up', 'Geser Naik')}
                        >
                          <ArrowUp className="w-3.5 h-3.5" />
                        </button>
                        <button
                          onClick={() => handleMovePage(idx, 1)}
                          disabled={idx === pages.length - 1}
                          style={{ backgroundColor: tokens.surfaceAlt }}
                          className="p-1.5 rounded-lg disabled:opacity-40 cursor-pointer"
                          title={tr('Move Down', 'Geser Turun')}
                        >
                          <ArrowDown className="w-3.5 h-3.5" />
                        </button>
                      </div>

                      <button
                        onClick={() => handleDeletePage(p.id)}
                        style={{ color: tokens.danger }}
                        className="p-1.5 rounded-lg cursor-pointer"
                        title={tr('Delete Page', 'Hapus Halaman')}
                      >
                        <Trash2 className="w-4 h-4" />
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </section>
          </>
        )}
      </div>
    </AppShell>
  );
}

export default function AuthorPageEditorScreen() {
  return (
    <Suspense fallback={null}>
      <AuthorPageEditorContent />
    </Suspense>
  );
}
