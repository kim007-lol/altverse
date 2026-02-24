"use client";

import { useState } from "react";
import { ExternalLinkReviewPanel } from "@/components/shared/external-link-review-panel";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { api } from "@/lib/api";
import { toast } from "sonner";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Skeleton } from "@/components/ui/skeleton";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from "@/components/ui/dialog";
import { ConfirmDialog } from "@/components/shared/confirm-dialog";
import { ConfirmDeleteDialog, type ConfirmDeletePayload } from "@/components/shared/confirm-delete-dialog";
import { apiErrorMessage, resolveAdminMediaUrl } from "@/lib/utils";
import { useDebouncedValue } from "@/lib/use-debounced-value";
import { Search, EyeOff, Eye, MessageSquare, BookOpen, Info, Trash2 } from "lucide-react";

function SeriesCoverThumb({ url, title, large = false }: { url: string | null; title: string; large?: boolean }) {
  const resolved = resolveAdminMediaUrl(url);
  const [failedUrl, setFailedUrl] = useState<string | null>(null);
  const failed = !resolved || failedUrl === resolved;
  const cls = large
    ? "h-24 w-16 rounded-md object-cover border shrink-0 bg-muted"
    : "h-9 w-7 rounded object-cover border shrink-0 bg-muted";
  if (failed) {
    return (
      <div className={`${cls} flex items-center justify-center text-[10px] font-medium text-muted-foreground`}>
        AU
      </div>
    );
  }
  return (
    // eslint-disable-next-line @next/next/no-img-element
    <img src={resolved} alt={title} className={cls} onError={() => setFailedUrl(resolved)} />
  );
}

interface SeriesDetailResponse {
  series: Series & {
    slug: string;
    synopsis: string | null;
    author_email: string;
    age_rating: string;
    updated_at: string;
  };
  episodes: {
    id: number;
    episode_number: number;
    title: string;
    status: string;
    coin_price: number;
    total_views: number;
    pages_count: number;
    published_at: string | null;
    deleted_at: string | null;
  }[];
}

interface Series {
  id: number;
  title: string;
  author_id: number;
  author_name: string;
  type: string;
  au_type: "classic" | "modern";
  cover_url: string | null;
  status: string;
  total_views: number;
  total_likes: number;
  ep_count: number;
  created_at: string;
  deleted_at: string | null;
}

export default function ContentPage() {
  const qc = useQueryClient();
  const [search, setSearch] = useState("");
  const [statusFilter, setStatusFilter] = useState("all");
  const [auTypeFilter, setAuTypeFilter] = useState("all");
  const [page, setPage] = useState(1);
  const [pendingId, setPendingId] = useState<number | null>(null);
  const [confirmTakedown, setConfirmTakedown] = useState<Series | null>(null);
  const [confirmRestore, setConfirmRestore] = useState<Series | null>(null);
  const [confirmDeleteSeries, setConfirmDeleteSeries] = useState<Series | null>(null);
  const [confirmDeleteEpisode, setConfirmDeleteEpisode] = useState<{
    id: number;
    title: string;
    episode_number: number;
  } | null>(null);
  const [detailSeriesId, setDetailSeriesId] = useState<number | null>(null);

  const debouncedSearch = useDebouncedValue(search);

  const detailQ = useQuery<SeriesDetailResponse>({
    queryKey: ["admin-series-detail", detailSeriesId],
    enabled: detailSeriesId !== null,
    queryFn: async () => {
      const { data } = await api.get(`/admin/content/series/${detailSeriesId}`);
      return data.data;
    },
  });

  const { data, isLoading } = useQuery<{
    data: Series[];
    meta: { total: number; last_page: number; page: number };
  }>({
    queryKey: ["admin-content", debouncedSearch, statusFilter, auTypeFilter, page],
    queryFn: async () => {
      const params = new URLSearchParams({ page: String(page), per_page: "20" });
      if (debouncedSearch) params.set("search", debouncedSearch);
      if (statusFilter !== "all") params.set("status", statusFilter);
      if (auTypeFilter !== "all") params.set("au_type", auTypeFilter);
      const { data } = await api.get(`/admin/content?${params}`);
      return data;
    },
  });

  const takedownMut = useMutation({
    mutationFn: (id: number) => {
      setPendingId(id);
      return api.post(`/admin/content/series/${id}/takedown`);
    },
    onSuccess: () => {
      toast.success("Series taken down");
      qc.invalidateQueries({ queryKey: ["admin-content"] });
      qc.invalidateQueries({ queryKey: ["admin-overview"] });
      qc.invalidateQueries({ queryKey: ["admin-series-detail"] });
      setPendingId(null);
      setConfirmTakedown(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Failed to take down series"));
      setPendingId(null);
      setConfirmTakedown(null);
    },
  });

  const restoreMut = useMutation({
    mutationFn: (id: number) => {
      setPendingId(id);
      return api.post(`/admin/content/series/${id}/restore`);
    },
    onSuccess: () => {
      toast.success("Series restored");
      qc.invalidateQueries({ queryKey: ["admin-content"] });
      qc.invalidateQueries({ queryKey: ["admin-overview"] });
      qc.invalidateQueries({ queryKey: ["admin-series-detail"] });
      setPendingId(null);
      setConfirmRestore(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Failed to restore series"));
      setPendingId(null);
      setConfirmRestore(null);
    },
  });

  const deleteSeriesMut = useMutation({
    mutationFn: ({ id, confirmation, reason }: { id: number } & ConfirmDeletePayload) => {
      setPendingId(id);
      return api.delete(`/admin/content/series/${id}`, {
        data: { confirmation, reason },
      });
    },
    onSuccess: (_, { id }) => {
      toast.success("Series dan seluruh episode/media terkait berhasil dihapus permanen");
      qc.setQueriesData<{ data: Series[] }>({ queryKey: ["admin-content"] }, (old) =>
        old ? { ...old, data: old.data.filter((item) => item.id !== id) } : old
      );
      qc.invalidateQueries({ queryKey: ["admin-content"] });
      qc.invalidateQueries({ queryKey: ["admin-overview"] });
      qc.invalidateQueries({ queryKey: ["admin-reports"] });
      qc.invalidateQueries({ queryKey: ["admin-audit"] });
      if (detailSeriesId === id) setDetailSeriesId(null);
      setPendingId(null);
      setConfirmDeleteSeries(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal menghapus series permanen"));
      setPendingId(null);
    },
  });

  const deleteEpisodeMut = useMutation({
    mutationFn: ({ id, confirmation, reason }: { id: number } & ConfirmDeletePayload) =>
      api.delete(`/admin/content/episodes/${id}`, {
        data: { confirmation, reason },
      }),
    onSuccess: () => {
      toast.success("Episode berhasil dihapus permanen");
      qc.invalidateQueries({ queryKey: ["admin-series-detail", detailSeriesId] });
      qc.invalidateQueries({ queryKey: ["admin-content"] });
      qc.invalidateQueries({ queryKey: ["admin-overview"] });
      qc.invalidateQueries({ queryKey: ["admin-reports"] });
      qc.invalidateQueries({ queryKey: ["admin-audit"] });
      setConfirmDeleteEpisode(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal menghapus episode permanen"));
    },
  });

  const series = data?.data ?? [];

  return (
    <div className="space-y-4">
      <h1 className="text-2xl font-bold">Content Moderation</h1>
      <ExternalLinkReviewPanel />

      <div className="flex flex-wrap gap-3">
        <div className="relative flex-1 min-w-48">
          <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground" />
          <Input
            placeholder="Search title or author..."
            className="pl-8"
            value={search}
            onChange={(e) => {
              setSearch(e.target.value);
              setPage(1);
            }}
          />
        </div>
        <Select
          value={auTypeFilter}
          onValueChange={(v) => {
            if (v) {
              setAuTypeFilter(v);
              setPage(1);
            }
          }}
        >
          <SelectTrigger className="w-40">
            <SelectValue placeholder="AU Format" />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="all">All Formats</SelectItem>
            <SelectItem value="modern">AU Modern (Chat)</SelectItem>
            <SelectItem value="classic">AU Classic (Panel)</SelectItem>
          </SelectContent>
        </Select>
        <Select
          value={statusFilter}
          onValueChange={(v) => {
            if (v) {
              setStatusFilter(v);
              setPage(1);
            }
          }}
        >
          <SelectTrigger className="w-48">
            <SelectValue />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="all">All Status</SelectItem>
            <SelectItem value="published">Published (Ongoing/Completed)</SelectItem>
            <SelectItem value="ongoing">Ongoing</SelectItem>
            <SelectItem value="completed">Completed</SelectItem>
            <SelectItem value="hiatus">Hiatus</SelectItem>
            <SelectItem value="draft">Draft</SelectItem>
            <SelectItem value="taken_down">Taken Down</SelectItem>
          </SelectContent>
        </Select>
      </div>

      <Card>
        <CardHeader className="pb-2">
          <CardTitle className="text-sm text-muted-foreground">
            {data?.meta ? `${data.meta.total} series total` : "Loading..."}
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          {isLoading ? (
            <div className="space-y-2 p-4">
              {Array.from({ length: 8 }).map((_, i) => (
                <Skeleton key={i} className="h-10 w-full" />
              ))}
            </div>
          ) : series.length === 0 ? (
            <p className="p-6 text-center text-sm text-muted-foreground">No series found.</p>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-sm">
                <thead>
                  <tr className="border-b bg-muted/50 text-left text-xs text-muted-foreground">
                    <th className="px-4 py-2.5">Series</th>
                    <th className="px-4 py-2.5">Format</th>
                    <th className="px-4 py-2.5">Author</th>
                    <th className="px-4 py-2.5">Episodes</th>
                    <th className="px-4 py-2.5">Views</th>
                    <th className="px-4 py-2.5">Status</th>
                    <th className="px-4 py-2.5">Actions</th>
                  </tr>
                </thead>
                <tbody>
                  {series.map((s) => {
                    const takenDown = s.deleted_at != null;
                    const isModern = s.au_type === "modern";
                    return (
                      <tr key={s.id} className="border-b last:border-0 hover:bg-muted/30">
                        <td className="px-4 py-3 font-medium max-w-xs">
                          <div className="flex items-center gap-2.5">
                            <SeriesCoverThumb url={s.cover_url} title={s.title} />
                            <div className="min-w-0">
                              <p className="truncate">{s.title}</p>
                              <p className="text-[11px] text-muted-foreground capitalize">{s.type || "webtoon"}</p>
                            </div>
                          </div>
                        </td>
                        <td className="px-4 py-3">
                          {isModern ? (
                            <Badge className="bg-indigo-500/15 text-indigo-600 border-indigo-500/30 gap-1">
                              <MessageSquare size={11} /> AU Modern
                            </Badge>
                          ) : (
                            <Badge variant="outline" className="gap-1">
                              <BookOpen size={11} /> AU Classic
                            </Badge>
                          )}
                        </td>
                        <td className="px-4 py-3 text-muted-foreground">{s.author_name}</td>
                        <td className="px-4 py-3">{s.ep_count}</td>
                        <td className="px-4 py-3 font-mono">{s.total_views.toLocaleString()}</td>
                        <td className="px-4 py-3">
                          {takenDown ? (
                            <Badge variant="destructive">Taken Down</Badge>
                          ) : (
                            <Badge
                              variant={
                                s.status === "ongoing" || s.status === "completed" ? "default" : "outline"
                              }
                              className="capitalize"
                            >
                              {s.status}
                            </Badge>
                          )}
                        </td>
                        <td className="px-4 py-3">
                          <div className="flex items-center gap-1.5">
                            <Button
                              size="sm"
                              variant="ghost"
                              className="gap-1 px-2"
                              onClick={() => setDetailSeriesId(s.id)}
                            >
                              <Info size={13} /> Detail
                            </Button>
                            {takenDown ? (
                              <Button
                                size="sm"
                                variant="outline"
                                className="gap-1.5"
                                onClick={() => setConfirmRestore(s)}
                                disabled={pendingId === s.id}
                              >
                                <Eye size={13} /> Restore
                              </Button>
                            ) : (
                              <Button
                                size="sm"
                                variant="outline"
                                className="gap-1.5 text-destructive hover:bg-destructive/10 hover:text-destructive"
                                onClick={() => setConfirmTakedown(s)}
                                disabled={pendingId === s.id}
                              >
                                <EyeOff size={13} /> Takedown
                              </Button>
                            )}
                            <Button
                              size="sm"
                              variant="ghost"
                              className="gap-1 px-2 text-destructive hover:bg-destructive/10 hover:text-destructive"
                              onClick={() => setConfirmDeleteSeries(s)}
                              disabled={pendingId === s.id}
                              title="Delete series and all episodes permanently"
                            >
                              <Trash2 size={13} /> Delete
                            </Button>
                          </div>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
        </CardContent>
      </Card>

      {data?.meta && data.meta.last_page > 1 && (
        <div className="flex items-center justify-between text-sm">
          <span className="text-muted-foreground">
            Page {data.meta.page} of {data.meta.last_page}
          </span>
          <div className="flex gap-2">
            <Button size="sm" variant="outline" onClick={() => setPage((p) => p - 1)} disabled={page === 1}>
              Previous
            </Button>
            <Button
              size="sm"
              variant="outline"
              onClick={() => setPage((p) => p + 1)}
              disabled={page === data.meta.last_page}
            >
              Next
            </Button>
          </div>
        </div>
      )}

      <ConfirmDialog
        open={!!confirmTakedown}
        onOpenChange={(o) => {
          if (!o && !takedownMut.isPending) setConfirmTakedown(null);
        }}
        title="Take down this series?"
        description={`"${confirmTakedown?.title}" by ${confirmTakedown?.author_name} will be hidden from readers. You can restore it later from this page.`}
        confirmLabel="Yes, take down"
        destructive
        isPending={takedownMut.isPending}
        onConfirm={() => {
          if (confirmTakedown) takedownMut.mutate(confirmTakedown.id);
        }}
      />

      <ConfirmDialog
        open={!!confirmRestore}
        onOpenChange={(o) => {
          if (!o && !restoreMut.isPending) setConfirmRestore(null);
        }}
        title="Restore this series?"
        description={`"${confirmRestore?.title}" by ${confirmRestore?.author_name} will become visible to readers again according to its publication status.`}
        confirmLabel="Yes, restore"
        isPending={restoreMut.isPending}
        onConfirm={() => {
          if (confirmRestore) restoreMut.mutate(confirmRestore.id);
        }}
      />

      <Dialog open={detailSeriesId !== null} onOpenChange={(o) => !o && setDetailSeriesId(null)}>
        <DialogContent className="max-w-2xl max-h-[85vh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle className="text-base">Detail Series #{detailSeriesId}</DialogTitle>
          </DialogHeader>
          {detailQ.isLoading ? (
            <div className="space-y-3">
              <Skeleton className="h-24 w-full" />
              <Skeleton className="h-32 w-full" />
            </div>
          ) : detailQ.isError || !detailQ.data ? (
            <p className="text-sm text-destructive py-4">Gagal memuat detail series.</p>
          ) : (
            <div className="space-y-4">
              <div className="flex gap-4">
                <SeriesCoverThumb url={detailQ.data.series.cover_url} title={detailQ.data.series.title} large />
                <div className="space-y-1 text-xs flex-1 min-w-0">
                  <p className="text-base font-semibold">{detailQ.data.series.title}</p>
                  <p className="text-muted-foreground font-mono">slug: {detailQ.data.series.slug}</p>
                  <p>
                    Author: <strong>{detailQ.data.series.author_name}</strong> ({detailQ.data.series.author_email || `#${detailQ.data.series.author_id}`})
                  </p>
                  <div className="flex flex-wrap gap-1.5 pt-1">
                    <Badge variant="outline" className="uppercase text-[10px]">
                      {detailQ.data.series.au_type}
                    </Badge>
                    <Badge variant="secondary" className="capitalize text-[10px]">
                      {detailQ.data.series.status}
                    </Badge>
                    <Badge variant="outline" className="uppercase text-[10px]">
                      Rating: {detailQ.data.series.age_rating || "all"}
                    </Badge>
                    {detailQ.data.series.deleted_at && (
                      <Badge variant="destructive" className="text-[10px]">Taken Down</Badge>
                    )}
                  </div>
                </div>
              </div>
              {detailQ.data.series.synopsis && (
                <div className="rounded-lg border bg-muted/40 p-3 text-xs">
                  <p className="font-semibold mb-1">Sinopsis</p>
                  <p className="text-muted-foreground whitespace-pre-wrap">{detailQ.data.series.synopsis}</p>
                </div>
              )}
              <div>
                <p className="text-xs font-semibold mb-2">
                  Daftar Episode ({detailQ.data.episodes.length})
                </p>
                {detailQ.data.episodes.length === 0 ? (
                  <p className="text-xs text-muted-foreground">Belum ada episode.</p>
                ) : (
                  <div className="rounded-lg border overflow-hidden">
                    <table className="w-full text-xs">
                      <thead>
                        <tr className="border-b bg-muted/50 text-left text-muted-foreground">
                          <th className="px-3 py-2">#</th>
                          <th className="px-3 py-2">Judul</th>
                          <th className="px-3 py-2">Status</th>
                          <th className="px-3 py-2">Harga</th>
                          <th className="px-3 py-2">Halaman</th>
                          <th className="px-3 py-2">Views</th>
                          <th className="px-3 py-2 text-right">Aksi</th>
                        </tr>
                      </thead>
                      <tbody>
                        {detailQ.data.episodes.map((ep) => (
                          <tr key={ep.id} className="border-b last:border-0">
                            <td className="px-3 py-2 font-mono">{ep.episode_number}</td>
                            <td className="px-3 py-2 font-medium">{ep.title}</td>
                            <td className="px-3 py-2 capitalize">
                              {ep.deleted_at ? (
                                <Badge variant="destructive" className="text-[10px]">Deleted</Badge>
                              ) : (
                                ep.status
                              )}
                            </td>
                            <td className="px-3 py-2 font-mono">
                              {ep.coin_price > 0 ? `${ep.coin_price} koin` : "Gratis"}
                            </td>
                            <td className="px-3 py-2 font-mono">{ep.pages_count}</td>
                            <td className="px-3 py-2 font-mono">{ep.total_views.toLocaleString()}</td>
                            <td className="px-3 py-2 text-right">
                              <Button
                                size="sm"
                                variant="ghost"
                                className="h-7 px-2 text-destructive hover:bg-destructive/10 hover:text-destructive"
                                onClick={() =>
                                  setConfirmDeleteEpisode({
                                    id: ep.id,
                                    title: ep.title,
                                    episode_number: ep.episode_number,
                                  })
                                }
                                title={`Hapus Episode #${ep.episode_number}`}
                              >
                                <Trash2 size={12} />
                              </Button>
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}
              </div>
            </div>
          )}
          <DialogFooter className="flex items-center justify-between sm:justify-between">
            {detailQ.data?.series ? (
              <Button
                variant="destructive"
                size="sm"
                className="gap-1.5"
                onClick={() => setConfirmDeleteSeries(detailQ.data.series)}
              >
                <Trash2 size={13} /> Hapus Series Permanen
              </Button>
            ) : (
              <span />
            )}
            <Button variant="ghost" size="sm" onClick={() => setDetailSeriesId(null)}>
              Tutup
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {confirmDeleteSeries && (
        <ConfirmDeleteDialog
          key={`delete-series-${confirmDeleteSeries.id}`}
          title="Hapus Series Permanen?"
          targetLabel={`"${confirmDeleteSeries.title}" oleh ${confirmDeleteSeries.author_name}`}
          consequences={[
            "Data series beserta seluruh episode, halaman, panel AU Classic, dan script AU Modern.",
            "Aset media terkait di Cloudflare R2 (cover, banner, halaman, audio, render) yang tidak dipakai karya lain.",
            "Bookmark, like, komentar, riwayat baca, unlock episode, dan laporan terkait series ini.",
          ]}
          confirmLabel="Ya, Hapus Permanen"
          isPending={deleteSeriesMut.isPending}
          onClose={() => {
            if (!deleteSeriesMut.isPending) setConfirmDeleteSeries(null);
          }}
          onConfirm={(payload) => deleteSeriesMut.mutateAsync({ id: confirmDeleteSeries.id, ...payload })}
        />
      )}

      {confirmDeleteEpisode && (
        <ConfirmDeleteDialog
          key={`delete-ep-${confirmDeleteEpisode.id}`}
          title="Hapus Episode Permanen?"
          targetLabel={`Episode ${confirmDeleteEpisode.episode_number}: "${confirmDeleteEpisode.title}"`}
          consequences={[
            "Data episode beserta halaman/panel, komentar, like, riwayat baca, dan unlock episode ini.",
            "File media/dokumen AU khusus episode ini di R2.",
          ]}
          confirmLabel="Ya, Hapus Episode"
          isPending={deleteEpisodeMut.isPending}
          onClose={() => {
            if (!deleteEpisodeMut.isPending) setConfirmDeleteEpisode(null);
          }}
          onConfirm={(payload) => deleteEpisodeMut.mutateAsync({ id: confirmDeleteEpisode.id, ...payload })}
        />
      )}
    </div>
  );
}
