"use client";

import { useRef, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { api } from "@/lib/api";
import { apiErrorMessage } from "@/lib/utils";
import { safeReviewUrl } from "@/lib/external-link-policy";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { toast } from "sonner";
import { Copy, ExternalLink, RefreshCw } from "lucide-react";

interface ExternalEpisode {
  id: number;
  series_id: number;
  title: string;
  series_title: string;
  author_id: number;
  author_name: string;
  external_url: string;
  external_revision: number;
  external_embeddable: boolean;
  external_review_status: string;
  external_review_reason?: string;
  duplicate_count: number;
}

export function ExternalLinkReviewPanel() {
  const qc = useQueryClient();
  const [status, setStatus] = useState("pending_review");
  const [page, setPage] = useState(1);
  const [decision, setDecision] = useState<{ episode: ExternalEpisode; approved: boolean } | null>(null);
  const [reason, setReason] = useState("");
  const [duplicateAcknowledged, setDuplicateAcknowledged] = useState(false);
  const [error, setError] = useState("");
  const busy = useRef(false);
  const query = useQuery<{ data: ExternalEpisode[]; meta?: { total: number; last_page: number } }>({
    queryKey: ["admin-external-links", status, page],
    queryFn: async () => (await api.get(`/admin/episodes/external-links?status=${encodeURIComponent(status)}&page=${page}&per_page=10`)).data,
  });
  const review = useMutation({
    mutationFn: async () => {
      if (!decision || busy.current) return;
      busy.current = true;
      try {
        await api.post(`/admin/episodes/${decision.episode.id}/external-link/review`, {
          approved: decision.approved,
          reason: reason.trim(),
          expected_external_revision: decision.episode.external_revision,
          duplicate_acknowledged: duplicateAcknowledged,
        });
      } finally { busy.current = false; }
    },
    onSuccess: () => {
      setDecision(null);
      toast.success("Keputusan sumber tersimpan.");
      qc.invalidateQueries({ queryKey: ["admin-external-links"] });
      qc.invalidateQueries({ queryKey: ["admin-content"] });
      qc.invalidateQueries({ queryKey: ["admin-reports"] });
    },
    onError: (failure) => setError(apiErrorMessage(failure, "Keputusan belum tersimpan. Muat ulang sumber lalu coba lagi.")),
  });
  const openDecision = (episode: ExternalEpisode, approved: boolean) => {
    setReason(""); setError(""); setDuplicateAcknowledged(false); setDecision({ episode, approved });
  };
  const rows = Array.isArray(query.data?.data) ? query.data.data : [];
  return <Card id="external-links">
    <CardHeader>
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <CardTitle className="text-base">Sumber AU Modern eksternal</CardTitle>
          <CardDescription>Tinjau isi dan hak penayangan sebelum menyetujui. Domain hosting populer tetap dapat memuat konten berbahaya. Laporan tidak memicu ban otomatis.</CardDescription>
        </div>
        <div className="flex items-center gap-2">
          <select aria-label="Status peninjauan sumber" className="rounded-md border bg-background p-2 text-sm" value={status} onChange={(event) => { setStatus(event.target.value); setPage(1); }}>
            <option value="pending_review">Menunggu peninjauan</option>
            <option value="approved">Disetujui</option>
            <option value="rejected">Ditolak</option>
            <option value="all">Semua status</option>
          </select>
          <Button variant="outline" size="icon" aria-label="Muat ulang sumber" onClick={() => query.refetch()}><RefreshCw size={16} /></Button>
        </div>
      </div>
    </CardHeader>
    <CardContent className="space-y-3">
      {query.isLoading ? <p className="text-sm text-muted-foreground">Memuat sumber...</p> : query.isError ? <p role="alert" className="text-sm text-destructive">Daftar sumber belum dapat dimuat. Coba muat ulang.</p> : !rows.length ? <p className="text-sm text-muted-foreground">Tidak ada sumber pada status ini.</p> : rows.map((episode) => {
        const url = safeReviewUrl(episode.external_url);
        return <article key={episode.id} className="space-y-3 rounded-lg border p-3">
          <div className="flex flex-wrap items-start justify-between gap-2">
            <div className="min-w-0">
              <h3 className="font-semibold break-words">{episode.title}</h3>
              <p className="text-xs text-muted-foreground">{episode.series_title} | {episode.author_name || `Author #${episode.author_id}`} | Episode #{episode.id}</p>
            </div>
            <Badge variant="outline">{episode.external_review_status}</Badge>
          </div>
          <p className="break-all font-mono text-xs">{episode.external_url}</p>
          <p className="text-xs text-muted-foreground">{episode.external_embeddable ? "Tampilan iframe dapat dicoba" : "Situs dapat menolak iframe; reader Web memakai kartu sumber"}. Persetujuan sumber tidak otomatis menerbitkan draf.</p>
          {episode.duplicate_count > 0 && <p role="status" className="text-sm text-amber-700 dark:text-amber-400">Tautan juga dipakai oleh {episode.duplicate_count} episode penulis lain. Periksa kepemilikan sebelum mengambil keputusan.</p>}
          {episode.external_review_reason && <p className="text-sm">Catatan: {episode.external_review_reason}</p>}
          <div className="flex flex-wrap gap-2">
            <Button size="sm" variant="outline" onClick={async () => { try { await navigator.clipboard.writeText(episode.external_url); toast.success("Tautan disalin."); } catch { toast.error("Tautan belum dapat disalin."); } }}><Copy size={14} /> Salin sumber</Button>
            {url && <a href={url} target="_blank" rel="noopener noreferrer" className="inline-flex items-center gap-2 rounded-md border px-3 py-2 text-sm"><ExternalLink size={14} /> Periksa di tab terpisah</a>}
            <Button size="sm" onClick={() => openDecision(episode, true)}>Setujui sumber</Button>
            <Button size="sm" variant="destructive" onClick={() => openDecision(episode, false)}>Tolak / hentikan sumber</Button>
          </div>
        </article>;
      })}
      <div className="flex items-center justify-between gap-3 text-sm">
        <span>{query.data?.meta?.total ?? rows.length} sumber</span>
        <div className="flex items-center gap-2"><Button size="sm" variant="outline" disabled={page <= 1} onClick={() => setPage((value) => value - 1)}>Sebelumnya</Button><span>{page}</span><Button size="sm" variant="outline" disabled={page >= (query.data?.meta?.last_page ?? 1)} onClick={() => setPage((value) => value + 1)}>Berikutnya</Button></div>
      </div>
    </CardContent>
    <Dialog open={decision !== null} onOpenChange={(open) => { if (!open && !review.isPending) setDecision(null); }}>
      <DialogContent className="max-w-lg">
        <DialogHeader><DialogTitle>{decision?.approved ? "Setujui sumber ini?" : "Tolak sumber ini?"}</DialogTitle></DialogHeader>
        <p className="break-all text-xs text-muted-foreground">{decision?.episode.external_url}</p>
        <p className="text-sm">Keputusan berlaku untuk revisi sumber yang ditampilkan. Tindakan ini tidak memblokir akun penulis.</p>
        <label className="space-y-2 text-sm">Catatan {decision?.approved ? "(opsional)" : "(wajib)"}<textarea className="min-h-24 w-full rounded-md border bg-background p-2" maxLength={1000} disabled={review.isPending} value={reason} onChange={(event) => setReason(event.target.value)} /></label>
        {decision?.approved && decision.episode.duplicate_count > 0 && <label className="flex items-start gap-2 text-sm"><input type="checkbox" checked={duplicateAcknowledged} onChange={(event) => setDuplicateAcknowledged(event.target.checked)} />Saya sudah meninjau duplikat dan hak penayangan sumber ini.</label>}
        {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
        <DialogFooter><Button variant="outline" disabled={review.isPending} onClick={() => setDecision(null)}>Batal</Button><Button disabled={review.isPending || (!decision?.approved && !reason.trim()) || Boolean(decision?.approved && decision.episode.duplicate_count > 0 && !duplicateAcknowledged)} onClick={() => review.mutate()}>{review.isPending ? "Menyimpan..." : "Simpan keputusan"}</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  </Card>;
}
