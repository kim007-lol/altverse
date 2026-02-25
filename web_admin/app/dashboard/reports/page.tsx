"use client";

import { useState } from "react";
import Link from "next/link";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { api } from "@/lib/api";
import { toast } from "sonner";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Skeleton } from "@/components/ui/skeleton";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from "@/components/ui/dialog";
import { ConfirmDialog } from "@/components/shared/confirm-dialog";
import { apiErrorMessage } from "@/lib/utils";
import { safeReviewUrl } from "@/lib/external-link-policy";
import { Check, X, Trash2, ShieldOff, AlertTriangle, Info } from "lucide-react";

interface ReportDetail extends Report {
  reporter_email?: string;
  target_user_email?: string;
  updated_at?: string;
  modern_source_type?: string;
  external_url?: string;
  external_domain?: string;
  external_review_status?: string;
  external_revision?: number;
}

interface Report {
  id: number;
  reporter_id: number;
  reporter_name: string;
  target_type: string;
  target_id: number;
  target_preview?: string;
  target_user_id?: number;
  target_user_name?: string;
  reason: string;
  status: string;
  created_at: string;
}

interface PageMeta {
  total: number;
  page: number;
  per_page: number;
  last_page: number;
}

type ModerationAction = {
  report: Report;
  status: "resolved" | "dismissed";
  action: "none" | "delete_target" | "ban_user";
};

export default function ReportsPage() {
  const qc = useQueryClient();
  const [status, setStatus] = useState("pending");
  const [page, setPage] = useState(1);
  const [confirmAction, setConfirmAction] = useState<ModerationAction | null>(null);
  const [detailReportId, setDetailReportId] = useState<number | null>(null);

  const detailQ = useQuery<ReportDetail>({
    queryKey: ["admin-report-detail", detailReportId],
    enabled: detailReportId !== null,
    queryFn: async () => {
      const { data } = await api.get(`/admin/reports/${detailReportId}`);
      return data.data.report;
    },
  });

  const { data, isLoading } = useQuery<{ data: Report[]; meta: PageMeta }>({
    queryKey: ["admin-reports", status, page],
    queryFn: async () => {
      const params = new URLSearchParams({ page: String(page), per_page: "20" });
      if (status !== "all") params.set("status", status);
      const { data } = await api.get(`/admin/reports?${params}`);
      return data;
    },
  });

  const resolveMut = useMutation({
    mutationFn: ({ id, status, action }: { id: number; status: string; action: string }) =>
      api.post(`/admin/reports/${id}/resolve`, { status, action }),
    onSuccess: (_, { id, status: s, action }) => {
      if (action === "ban_user") {
        toast.success("Pelaku telah di-ban, konten dihapus/takedown, dan laporan diselesaikan!");
      } else if (action === "delete_target") {
        toast.success("Konten yang dilaporkan berhasil dihapus/takedown dan laporan diselesaikan!");
      } else {
        toast.success(`Laporan ditandai sebagai ${s}`);
      }
      qc.setQueriesData<{ data: Report[]; meta: PageMeta }>({ queryKey: ["admin-reports"] }, (old) => old ? {
        ...old, data: old.data.map((report) => report.id === id ? { ...report, status: s } : report),
      } : old);
      qc.setQueryData<ReportDetail>(["admin-report-detail", id], (old) => old ? { ...old, status: s } : old);
      qc.invalidateQueries({ queryKey: ["admin-reports"] });
      qc.invalidateQueries({ queryKey: ["admin-report-detail", id] });
      qc.invalidateQueries({ queryKey: ["admin-overview"] });
      qc.invalidateQueries({ queryKey: ["admin-content"] });
      qc.invalidateQueries({ queryKey: ["admin-users"] });
      setConfirmAction(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal menindaklanjuti laporan"));
      setConfirmAction(null);
    },
  });

  const reports = data?.data ?? [];
  const meta = data?.meta;

  const targetActionLabel = (type: string) => {
    switch (type) {
      case "comment":
      case "panel_comment":
        return "Hapus Komentar";
      case "series":
        return "Takedown Series";
      case "episode":
        return "Takedown Episode";
      case "user":
        return "Ban User";
      default:
        return "Hapus Konten";
    }
  };

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold">Reports & Content Moderation</h1>
          <p className="text-xs text-muted-foreground mt-0.5">
            Tinjau isi konten yang dilaporkan pengguna, lalu hapus konten, ban pelaku, atau selesaikan laporan secara langsung.
          </p>
        </div>
        <Select
          value={status}
          onValueChange={(v) => {
            if (v) {
              setStatus(v);
              setPage(1);
            }
          }}
        >
          <SelectTrigger className="w-40">
            <SelectValue />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="pending">Pending</SelectItem>
            <SelectItem value="resolved">Resolved</SelectItem>
            <SelectItem value="dismissed">Dismissed</SelectItem>
            <SelectItem value="all">All</SelectItem>
          </SelectContent>
        </Select>
      </div>

      <Card>
        <CardHeader className="pb-2">
          <CardTitle className="text-sm text-muted-foreground">
            {meta ? `${meta.total} reports` : "Loading..."}
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          {isLoading ? (
            <div className="space-y-2 p-4">
              {Array.from({ length: 6 }).map((_, i) => (
                <Skeleton key={i} className="h-12 w-full" />
              ))}
            </div>
          ) : reports.length === 0 ? (
            <p className="text-center text-muted-foreground py-8 text-sm">
              Tidak ada laporan untuk filter ini.
            </p>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-sm">
                <thead>
                  <tr className="border-b bg-muted/50 text-left text-xs text-muted-foreground">
                    <th className="px-4 py-2.5">Pelapor</th>
                    <th className="px-4 py-2.5">Target & Isi yang Dilaporkan</th>
                    <th className="px-4 py-2.5">Pelaku / Pemilik</th>
                    <th className="px-4 py-2.5">Alasan Laporan</th>
                    <th className="px-4 py-2.5">Status</th>
                    <th className="px-4 py-2.5">Waktu</th>
                    <th className="px-4 py-2.5">Tindakan Moderasi</th>
                  </tr>
                </thead>
                <tbody>
                  {reports.map((r) => (
                    <tr key={r.id} className="border-b last:border-0 hover:bg-muted/30 align-top">
                      <td className="px-4 py-3 font-medium text-xs">
                        {r.reporter_name || `User #${r.reporter_id}`}
                      </td>
                      <td className="px-4 py-3 max-w-sm">
                        <div className="flex items-center gap-1.5 mb-1">
                          <Badge variant="outline" className="capitalize text-[10px]">
                            {r.target_type}
                          </Badge>
                          <span className="text-xs font-mono text-muted-foreground">#{r.target_id}</span>
                        </div>
                        <p className="text-xs font-medium bg-muted/50 rounded px-2 py-1.5 break-words border">
                          {r.target_preview || `${r.target_type} #${r.target_id}`}
                        </p>
                      </td>
                      <td className="px-4 py-3 text-xs">
                        {r.target_user_name ? (
                          <div>
                            <p className="font-medium">{r.target_user_name}</p>
                            <p className="text-[11px] text-muted-foreground font-mono">
                              User #{r.target_user_id}
                            </p>
                          </div>
                        ) : (
                          <span className="text-muted-foreground">-</span>
                        )}
                      </td>
                      <td className="px-4 py-3 max-w-xs">
                        <div className="flex items-start gap-1.5 text-xs">
                          <AlertTriangle size={13} className="text-amber-500 shrink-0 mt-0.5" />
                          <span className="break-words">{r.reason}</span>
                        </div>
                      </td>
                      <td className="px-4 py-3">
                        <Badge
                          variant={
                            r.status === "resolved"
                              ? "default"
                              : r.status === "dismissed"
                              ? "secondary"
                              : "outline"
                          }
                          className="capitalize text-xs"
                        >
                          {r.status}
                        </Badge>
                      </td>
                      <td className="px-4 py-3 text-muted-foreground text-xs whitespace-nowrap">
                        {new Date(r.created_at).toLocaleDateString("id-ID")}
                      </td>
                      <td className="px-4 py-3">
                        <div className="flex flex-wrap gap-1.5">
                          <Button
                            size="sm"
                            variant="ghost"
                            className="h-7 px-2 gap-1 text-xs"
                            onClick={() => setDetailReportId(r.id)}
                          >
                            <Info size={12} /> Detail
                          </Button>
                          {r.status === "pending" && (
                            <>
                              <Button
                                size="sm"
                                variant="destructive"
                                className="h-7 px-2.5 gap-1 text-xs"
                                disabled={resolveMut.isPending}
                                onClick={() =>
                                  setConfirmAction({
                                    report: r,
                                    status: "resolved",
                                    action: "delete_target",
                                  })
                                }
                              >
                                <Trash2 size={12} /> {targetActionLabel(r.target_type)}
                              </Button>
                              {(r.target_user_id ?? 0) > 0 && r.target_type !== "user" && (
                                <Button
                                  size="sm"
                                  variant="outline"
                                  className="h-7 px-2.5 gap-1 text-xs text-destructive border-destructive/40 hover:bg-destructive/10"
                                  disabled={resolveMut.isPending}
                                  onClick={() =>
                                    setConfirmAction({
                                      report: r,
                                      status: "resolved",
                                      action: "ban_user",
                                    })
                                  }
                                >
                                  <ShieldOff size={12} /> Ban Pelaku & Hapus
                                </Button>
                              )}
                              <Button
                                size="sm"
                                variant="outline"
                                className="h-7 px-2.5 gap-1 text-xs"
                                disabled={resolveMut.isPending}
                                onClick={() =>
                                  setConfirmAction({
                                    report: r,
                                    status: "resolved",
                                    action: "none",
                                  })
                                }
                              >
                                <Check size={12} /> Resolve Saja
                              </Button>
                              <Button
                                size="sm"
                                variant="ghost"
                                className="h-7 px-2 gap-1 text-xs text-muted-foreground"
                                disabled={resolveMut.isPending}
                                onClick={() =>
                                  setConfirmAction({
                                    report: r,
                                    status: "dismissed",
                                    action: "none",
                                  })
                                }
                              >
                                <X size={12} /> Dismiss
                              </Button>
                            </>
                          )}
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </CardContent>
      </Card>

      {meta && meta.last_page > 1 && (
        <div className="flex items-center justify-between text-sm">
          <span className="text-muted-foreground">
            Page {meta.page} of {meta.last_page}
          </span>
          <div className="flex gap-2">
            <Button size="sm" variant="outline" onClick={() => setPage((p) => p - 1)} disabled={page === 1}>
              Previous
            </Button>
            <Button
              size="sm"
              variant="outline"
              onClick={() => setPage((p) => p + 1)}
              disabled={page === meta.last_page}
            >
              Next
            </Button>
          </div>
        </div>
      )}

      <Dialog open={detailReportId !== null} onOpenChange={(o) => !o && setDetailReportId(null)}>
        <DialogContent className="max-w-lg max-h-[85vh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle className="text-base">Detail Laporan #{detailReportId}</DialogTitle>
          </DialogHeader>
          {detailQ.isLoading ? (
            <div className="space-y-2">
              <Skeleton className="h-20 w-full" />
              <Skeleton className="h-28 w-full" />
            </div>
          ) : detailQ.isError || !detailQ.data ? (
            <p className="text-sm text-destructive py-4">Gagal memuat detail laporan.</p>
          ) : (
            <div className="space-y-3 text-xs">
              <div className="rounded-lg border bg-muted/40 p-3 space-y-1.5">
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Pelapor</span>
                  <span className="font-medium">
                    {detailQ.data.reporter_name}
                    {detailQ.data.reporter_email ? ` (${detailQ.data.reporter_email})` : ""}
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Target</span>
                  <span className="font-mono">
                    {detailQ.data.target_type} #{detailQ.data.target_id}
                  </span>
                </div>
                {(detailQ.data.target_user_name || (detailQ.data.target_user_id ?? 0) > 0) && (
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">Pemilik / Pelaku</span>
                    <span className="font-medium">
                      {detailQ.data.target_user_name || `User #${detailQ.data.target_user_id}`}
                      {detailQ.data.target_user_email ? ` (${detailQ.data.target_user_email})` : ""}
                    </span>
                  </div>
                )}
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Status</span>
                  <span className="capitalize font-semibold">{detailQ.data.status}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Dibuat</span>
                  <span>{new Date(detailQ.data.created_at).toLocaleString("id-ID")}</span>
                </div>
              </div>
              <div className="rounded-lg border p-3 space-y-1">
                <p className="font-semibold">Isi Konten yang Dilaporkan</p>
                <p className="text-muted-foreground whitespace-pre-wrap break-words">
                  {detailQ.data.target_preview || "-"}
                </p>
              </div>
              <div className="rounded-lg border p-3 space-y-1">
                <p className="font-semibold">Alasan Pelapor</p>
                <p className="text-muted-foreground whitespace-pre-wrap break-words">{detailQ.data.reason}</p>
              </div>
              {detailQ.data.modern_source_type === "external_link" && <div className="space-y-2 rounded-lg border p-3">
                <p className="font-semibold">Sumber AU Modern eksternal</p>
                <p className="break-all font-mono">{detailQ.data.external_url || "Tautan tidak tersedia"}</p>
                <p className="text-muted-foreground">Status: {detailQ.data.external_review_status} | Revisi {detailQ.data.external_revision}</p>
                <div className="flex flex-wrap gap-3">
                  {detailQ.data.external_url && safeReviewUrl(detailQ.data.external_url) && <a className="underline" href={safeReviewUrl(detailQ.data.external_url)!} target="_blank" rel="noopener noreferrer">Periksa sumber di tab terpisah</a>}
                  <Link className="underline" href="/dashboard/content#external-links">Tinjau / hentikan sumber</Link>
                  <Link className="underline" href="/dashboard/settings">Kelola blokir domain</Link>
                </div>
                <p className="text-muted-foreground">Periksa sumber dan hak penayangan sebelum mengambil tindakan. Laporan tidak otomatis memblokir penulis.</p>
              </div>}
            </div>
          )}
          <DialogFooter>
            <Button variant="ghost" size="sm" onClick={() => setDetailReportId(null)}>
              Tutup
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <ConfirmDialog
        open={!!confirmAction}
        onOpenChange={(o) => {
          if (!o && !resolveMut.isPending) setConfirmAction(null);
        }}
        title={
          confirmAction?.action === "ban_user"
            ? "Ban Pelaku & Hapus Konten?"
            : confirmAction?.action === "delete_target"
            ? `${targetActionLabel(confirmAction.report.target_type)} & Selesaikan Laporan?`
            : confirmAction?.status === "resolved"
            ? "Tandai Laporan Selesai (Resolve)?"
            : "Tolak Laporan (Dismiss)?"
        }
        description={
          confirmAction
            ? confirmAction.action === "ban_user"
              ? `Akun ${confirmAction.report.target_user_name || `#${confirmAction.report.target_user_id}`} diblokir permanen dan sesinya dicabut. Seluruh karyanya disembunyikan dari pembaca; konten yang dilaporkan juga diturunkan. Laporan ditutup sebagai Resolved. Untuk ban sementara, gunakan Manajemen Pengguna.`
              : confirmAction.action === "delete_target"
              ? confirmAction.report.target_type === "user"
                ? `Akun ini diblokir permanen, sesinya dicabut, dan seluruh karyanya disembunyikan dari pembaca. Untuk ban sementara, gunakan Manajemen Pengguna. Laporan ditutup sebagai Resolved.`
                : `Konten ${confirmAction.report.target_type} #${confirmAction.report.target_id} (${confirmAction.report.target_preview}) akan dihapus/takedown dari platform dan laporan ditutup sebagai Resolved.`
              : `Laporan #${confirmAction.report.id} ditandai sebagai ${confirmAction.status}. Aksi ini tidak menghapus konten atau memblokir akun. Pilih tindakan hapus atau ban bila pelanggaran memerlukan pembatasan akses.`
            : ""
        }
        confirmLabel={
          confirmAction?.action === "ban_user"
            ? "Ya, Ban Pelaku & Hapus Konten"
            : confirmAction?.action === "delete_target"
            ? `Ya, ${targetActionLabel(confirmAction.report.target_type)}`
            : confirmAction?.status === "resolved"
            ? "Ya, Resolve"
            : "Ya, Dismiss"
        }
        destructive={confirmAction?.action === "ban_user" || confirmAction?.action === "delete_target"}
        isPending={resolveMut.isPending}
        onConfirm={() => {
          if (!confirmAction) return;
          resolveMut.mutate({
            id: confirmAction.report.id,
            status: confirmAction.status,
            action: confirmAction.action,
          });
        }}
      />
    </div>
  );
}
