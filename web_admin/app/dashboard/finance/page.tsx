"use client";

import { useEffect, useState } from "react";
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
import { apiErrorMessage } from "@/lib/utils";
import { useDebouncedValue } from "@/lib/use-debounced-value";
import {
  TrendingUp,
  TrendingDown,
  DollarSign,
  Users,
  QrCode,
  CheckCircle2,
  XCircle,
  Search,
  Image as ImageIcon,
  Sparkles,
  ExternalLink,
  Copy,
  Check,
  Info,
} from "lucide-react";

interface TopUpDetailResponse {
  order: TopUpRow & {
    transaction_id?: string | null;
    updated_at?: string;
  };
  has_proof: boolean;
  proof_api: string;
}

function AuthenticatedProofImage({
  topupId,
  fallbackUrl,
  alt,
}: {
  topupId: number;
  fallbackUrl?: string | null;
  alt: string;
}) {
  const identity = `${topupId}:${fallbackUrl ?? ""}`;
  const [loaded, setLoaded] = useState<{ identity: string; url: string } | null>(null);
  const [failedIdentity, setFailedIdentity] = useState<string | null>(null);

  useEffect(() => {
    let active = true;
    let objectUrl: string | null = null;

    api
      .get(`/admin/topups/${topupId}/proof`, { responseType: "blob" })
      .then((res) => {
        if (!active) return;
        objectUrl = URL.createObjectURL(res.data);
        setLoaded({ identity, url: objectUrl });
        setFailedIdentity(null);
      })
      .catch(() => {
        if (!active) return;
        const resolved = resolveProofUrl(fallbackUrl);
        if (resolved) {
          setLoaded({ identity, url: resolved });
          setFailedIdentity(null);
        } else {
          setFailedIdentity(identity);
        }
      });

    return () => {
      active = false;
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [topupId, fallbackUrl, identity]);

  const src = loaded?.identity === identity ? loaded.url : null;
  const failed = failedIdentity === identity;
  const [zoomed, setZoomed] = useState(false);

  if (failed) {
    return (
      <div className="p-6 text-center text-xs text-muted-foreground">
        Foto bukti transfer tidak tersedia atau gagal dimuat.
      </div>
    );
  }
  if (!src) {
    return <Skeleton className="h-64 w-full" />;
  }
  return (
    <div className="w-full flex flex-col items-center gap-2 p-2">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img
        src={src}
        alt={alt}
        onClick={() => setZoomed(true)}
        title="Klik untuk memperbesar bukti transfer"
        className="max-h-[420px] w-auto object-contain cursor-zoom-in rounded-lg transition hover:opacity-95"
        onError={() => setFailedIdentity(identity)}
      />
      <div className="flex items-center gap-3 text-[11px]">
        <button
          type="button"
          onClick={() => setZoomed(true)}
          className="text-primary hover:underline font-medium cursor-pointer"
        >
          Perbesar gambar
        </button>
        <a
          href={src}
          target="_blank"
          rel="noreferrer"
          className="inline-flex items-center gap-1 text-muted-foreground hover:text-foreground hover:underline"
        >
          <ExternalLink size={11} /> Buka di tab baru
        </a>
      </div>
      {zoomed && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label={alt}
          onClick={() => setZoomed(false)}
          className="fixed inset-0 z-[100] flex items-center justify-center bg-black/85 p-4 cursor-zoom-out"
        >
          <div
            className="relative max-h-[92vh] max-w-[92vw] flex flex-col items-center gap-2"
            onClick={(e) => e.stopPropagation()}
          >
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src={src}
              alt={alt}
              className="max-h-[85vh] max-w-[90vw] object-contain rounded-lg shadow-2xl bg-black/40"
            />
            <div className="flex items-center gap-3">
              <a
                href={src}
                target="_blank"
                rel="noreferrer"
                className="inline-flex items-center gap-1 rounded-md bg-white/15 px-3 py-1.5 text-xs font-medium text-white hover:bg-white/25"
              >
                <ExternalLink size={12} /> Buka tab baru
              </a>
              <button
                type="button"
                onClick={() => setZoomed(false)}
                className="rounded-md bg-white/15 px-3 py-1.5 text-xs font-medium text-white hover:bg-white/25 cursor-pointer"
              >
                Tutup
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

interface Overview {
  period: string;
  total_revenue: number;
  total_topups: number;
  total_withdrawn: number;
  pending_withdraw: number;
  net_retained: number;
  daily_revenue: { day: string; revenue: number; count: number }[];
}

interface AuthorRow {
  author_id: number;
  name: string;
  pen_name: string | null;
  avatar_url: string | null;
  author_tier: string;
  total_earned: number;
  total_idr: number;
  withdrawn_coins: number;
  withdrawn_idr: number;
  current_coins: number;
  current_idr: number;
}

interface SpenderRow {
  user_id: number;
  name: string;
  avatar_url: string | null;
  coins_spent: number;
  current_coins?: number;
}

interface TopUpRow {
  id: number;
  user_id: number;
  user_name: string;
  user_email: string;
  order_id: string;
  order_type?: "coin" | "author_pro";
  pro_days?: number;
  coins_requested: number;
  amount_idr: number;
  proof_url?: string | null;
  status: "pending" | "success" | "failed";
  paid_at: string | null;
  created_at: string;
}

interface PageMeta {
  total: number;
  page: number;
  per_page: number;
  last_page: number;
}

function resolveProofUrl(raw?: string | null): string | null {
  if (!raw) return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  if (/^https?:\/\//i.test(trimmed)) return trimmed;
  if (trimmed.startsWith("/")) {
    try {
      const base = api.defaults.baseURL || "";
      if (base) {
        return new URL(trimmed, base).toString();
      }
    } catch {
      return trimmed;
    }
  }
  return null;
}

function formatIDR(n: number) {
  return new Intl.NumberFormat("id-ID", {
    style: "currency",
    currency: "IDR",
    maximumFractionDigits: 0,
  }).format(n);
}

const PERIOD_LABELS: Record<string, string> = {
  "7d": "Last 7 days",
  "30d": "Last 30 days",
  "90d": "Last 90 days",
  all: "All time",
};

function KpiCard({
  label,
  value,
  icon: Icon,
  sub,
  positive,
}: {
  label: string;
  value: string;
  icon: React.ElementType;
  sub?: string;
  positive?: boolean;
}) {
  return (
    <Card>
      <CardHeader className="flex flex-row items-center justify-between pb-2">
        <CardTitle className="text-sm font-medium text-muted-foreground">{label}</CardTitle>
        <Icon size={16} className="text-muted-foreground" />
      </CardHeader>
      <CardContent>
        <p className={`text-xl font-bold ${positive === false ? "text-destructive" : ""}`}>{value}</p>
        {sub && <p className="text-xs text-muted-foreground mt-0.5">{sub}</p>}
      </CardContent>
    </Card>
  );
}

export default function FinancePage() {
  const qc = useQueryClient();
  const [period, setPeriod] = useState("30d");
  const [topupStatus, setTopupStatus] = useState("pending");
  const [topupSearch, setTopupSearch] = useState("");
  const [topupPage, setTopupPage] = useState(1);
  const [confirmTopup, setConfirmTopup] = useState<{ item: TopUpRow; approved: boolean } | null>(null);
  const [previewProof, setPreviewProof] = useState<TopUpRow | null>(null);
  const [detailTopupId, setDetailTopupId] = useState<number | null>(null);
  const [copiedOrderId, setCopiedOrderId] = useState<string | null>(null);

  const debouncedTopupSearch = useDebouncedValue(topupSearch);

  const detailQ = useQuery<TopUpDetailResponse>({
    queryKey: ["admin-topup-detail", detailTopupId],
    enabled: detailTopupId !== null,
    queryFn: async () => {
      const { data } = await api.get(`/admin/topups/${detailTopupId}`);
      return data.data;
    },
  });

  const overviewQ = useQuery<Overview>({
    queryKey: ["finance-overview", period],
    queryFn: async () => {
      const { data } = await api.get(`/admin/finance?period=${period}`);
      return data.data;
    },
  });

  const topupsQ = useQuery<{ data: TopUpRow[]; meta: PageMeta }>({
    queryKey: ["admin-topups", topupStatus, debouncedTopupSearch, topupPage],
    queryFn: async () => {
      const params = new URLSearchParams({
        page: String(topupPage),
        per_page: "15",
      });
      if (topupStatus !== "all") params.set("status", topupStatus);
      if (debouncedTopupSearch) params.set("search", debouncedTopupSearch);
      const { data } = await api.get(`/admin/topups?${params}`);
      return data;
    },
  });

  const processTopupMut = useMutation({
    mutationFn: ({ id, approved }: { id: number; approved: boolean }) =>
      api.post(`/admin/topups/${id}/process`, { approved }),
    onSuccess: async (_, { approved, id }) => {
      // Patch every cached filter immediately; an old pending row must not
      // offer a second approval while the background fetch is in flight.
      qc.setQueriesData<{ data: TopUpRow[]; meta: PageMeta }>({ queryKey: ["admin-topups"] }, (old) => old ? {
        ...old,
        data: old.data.map((row) => row.id === id ? { ...row, status: approved ? "success" as const : "failed" as const } : row),
      } : old);
      toast.success(
        approved
          ? "Pembayaran QRIS disetujui dan otomatis diaktifkan ke akun user"
          : "Pesanan pembayaran QRIS ditolak"
      );
      await qc.invalidateQueries({ queryKey: ["admin-topups"] });
      qc.invalidateQueries({ queryKey: ["admin-topup-detail"] });
      qc.invalidateQueries({ queryKey: ["finance-overview"] });
      qc.invalidateQueries({ queryKey: ["admin-overview"] });
      qc.invalidateQueries({ queryKey: ["admin-users"] });
      setConfirmTopup(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal memproses pesanan top-up"));
      setConfirmTopup(null);
    },
  });

  const earningsQ = useQuery<{ data: AuthorRow[] }>({
    queryKey: ["finance-authors", period],
    staleTime: 60_000,
    queryFn: async () => {
      const { data } = await api.get(`/admin/finance/author-earnings?per_page=10&period=${period}`);
      return data;
    },
  });

  const spendersQ = useQuery<{ data: SpenderRow[] }>({
    queryKey: ["finance-spenders"],
    staleTime: 60_000,
    queryFn: async () => {
      const { data } = await api.get("/admin/finance/top-spenders");
      return data.data;
    },
  });

  const ov = overviewQ.data;
  const maxRevenue = Math.max(...(ov?.daily_revenue?.map((d) => d.revenue) ?? [1]));
  const topups = topupsQ.data?.data ?? [];
  const topupMeta = topupsQ.data?.meta;

  const isProOrder = (t: TopUpRow) =>
    t.order_type === "author_pro" || t.order_id.startsWith("PRO-");

  const formatProDuration = (days: number) => {
    if (days >= 3650) return "LIFETIME (Selamanya)";
    if (days >= 365) return `${Math.round(days / 365)} Tahun (${days} hari)`;
    return `${days} Hari`;
  };

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <h1 className="text-2xl font-bold">Finance & QRIS Verification</h1>
        <Select
          value={period}
          onValueChange={(v) => {
            if (v) setPeriod(v);
          }}
        >
          <SelectTrigger className="w-36">
            <SelectValue />
          </SelectTrigger>
          <SelectContent>
            {Object.entries(PERIOD_LABELS).map(([value, label]) => (
              <SelectItem key={value} value={value}>
                {label}
              </SelectItem>
            ))}
          </SelectContent>
        </Select>
      </div>

      {/* KPIs */}
      {overviewQ.isLoading ? (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          {Array.from({ length: 4 }).map((_, i) => (
            <Skeleton key={i} className="h-24 rounded-xl" />
          ))}
        </div>
      ) : (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <KpiCard
            label="Total Revenue (Pemasukan)"
            value={formatIDR(ov?.total_revenue ?? 0)}
            icon={DollarSign}
            sub={`${ov?.total_topups ?? 0} transaksi QRIS disetujui`}
          />
          <KpiCard
            label="Total Withdrawn (Ditarik Author)"
            value={formatIDR(ov?.total_withdrawn ?? 0)}
            icon={TrendingDown}
            positive={false}
            sub="Total pencairan royalti & tip author"
          />
          <KpiCard
            label="Net Retained (Kas Bersih)"
            value={formatIDR(ov?.net_retained ?? 0)}
            icon={TrendingUp}
            sub="Revenue dikurangi penarikan author"
          />
          <KpiCard
            label="Pending Withdrawal"
            value={formatIDR(ov?.pending_withdraw ?? 0)}
            icon={DollarSign}
            sub="Menunggu transfer admin"
          />
        </div>
      )}

      {/* QRIS Coin Top-Up & Author Pro Orders Verification */}
      <Card>
        <CardHeader className="pb-3">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <CardTitle className="text-base flex items-center gap-2">
                <QrCode size={16} className="text-primary" />
                Antrean Verifikasi QRIS (Top-Up Koin & Author Pro)
              </CardTitle>
              <p className="text-xs text-muted-foreground mt-0.5">
                Cek foto bukti transfer yang diunggah user (R2), lalu klik Approve untuk mengaktifkan koin / Author Pro.
              </p>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <div className="relative w-56">
                <Search size={13} className="absolute left-2.5 top-1/2 -translate-y-1/2 text-muted-foreground" />
                <Input
                  placeholder="Nomor Pemesanan / nama / email..."
                  className="pl-8 h-8 text-xs"
                  value={topupSearch}
                  onChange={(e) => {
                    setTopupSearch(e.target.value);
                    setTopupPage(1);
                  }}
                />
              </div>
              <Select
                value={topupStatus}
                onValueChange={(v) => {
                  if (v) {
                    setTopupStatus(v);
                    setTopupPage(1);
                  }
                }}
              >
                <SelectTrigger className="w-36 h-8 text-xs">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="pending">Pending</SelectItem>
                  <SelectItem value="success">Approved (Success)</SelectItem>
                  <SelectItem value="failed">Rejected (Failed)</SelectItem>
                  <SelectItem value="all">All Status</SelectItem>
                </SelectContent>
              </Select>
            </div>
          </div>
        </CardHeader>
        <CardContent className="p-0">
          {topupsQ.isLoading ? (
            <div className="space-y-2 p-4">
              {Array.from({ length: 4 }).map((_, i) => (
                <Skeleton key={i} className="h-10 w-full" />
              ))}
            </div>
          ) : topups.length === 0 ? (
            <p className="p-6 text-center text-sm text-muted-foreground">
              Tidak ada pesanan QRIS untuk filter ini.
            </p>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-sm">
                <thead>
                  <tr className="border-b bg-muted/50 text-left text-xs text-muted-foreground">
                    <th className="px-4 py-2.5">Order ID</th>
                    <th className="px-4 py-2.5">User</th>
                    <th className="px-4 py-2.5">Item / Paket</th>
                    <th className="px-4 py-2.5">Nominal QRIS</th>
                    <th className="px-4 py-2.5">Bukti Transfer</th>
                    <th className="px-4 py-2.5">Status</th>
                    <th className="px-4 py-2.5">Waktu Order</th>
                    <th className="px-4 py-2.5">Actions</th>
                  </tr>
                </thead>
                <tbody>
                  {topups.map((t) => {
                    const pro = isProOrder(t);
                    const hasProof = !!t.proof_url && t.proof_url.trim().length > 0;
                    return (
                      <tr key={t.id} className="border-b last:border-0 hover:bg-muted/30">
                        <td className="px-4 py-2.5 font-mono text-xs">
                          <div className="flex items-center gap-1.5">
                            <span>{t.order_id}</span>
                            <button
                              type="button"
                              title="Salin Nomor Pemesanan"
                              onClick={() => {
                                navigator.clipboard.writeText(t.order_id);
                                setCopiedOrderId(t.order_id);
                                toast.success(`Nomor pemesanan ${t.order_id} disalin`);
                                setTimeout(() => setCopiedOrderId((prev) => (prev === t.order_id ? null : prev)), 2000);
                              }}
                              className="p-1 rounded hover:bg-muted text-muted-foreground hover:text-foreground cursor-pointer"
                            >
                              {copiedOrderId === t.order_id ? (
                                <Check size={12} className="text-emerald-600" />
                              ) : (
                                <Copy size={12} />
                              )}
                            </button>
                          </div>
                        </td>
                        <td className="px-4 py-2.5">
                          <p className="font-medium text-xs">{t.user_name || `User #${t.user_id}`}</p>
                          <p className="text-[11px] text-muted-foreground">{t.user_email}</p>
                        </td>
                        <td className="px-4 py-2.5">
                          {pro ? (
                            <Badge className="bg-amber-500/15 text-amber-600 border-amber-500/30 gap-1 text-xs">
                              <Sparkles size={11} />
                              Author Pro • {formatProDuration(t.pro_days || t.coins_requested)}
                            </Badge>
                          ) : (
                            <span className="font-mono font-semibold text-amber-600 text-xs">
                              +{t.coins_requested.toLocaleString()} Koin
                            </span>
                          )}
                        </td>
                        <td className="px-4 py-2.5 font-mono font-semibold">{formatIDR(t.amount_idr)}</td>
                        <td className="px-4 py-2.5">
                          {hasProof ? (
                            <Button
                              size="sm"
                              variant="outline"
                              className="h-7 px-2.5 gap-1.5 text-xs text-primary border-primary/30 hover:bg-primary/10"
                              onClick={() => setPreviewProof(t)}
                            >
                              <ImageIcon size={12} /> Lihat Foto TF
                            </Button>
                          ) : (
                            <span className="text-[11px] text-muted-foreground">Belum unggah bukti</span>
                          )}
                        </td>
                        <td className="px-4 py-2.5">
                          <Badge
                            variant={
                              t.status === "success"
                                ? "default"
                                : t.status === "pending"
                                ? "secondary"
                                : "destructive"
                            }
                            className="capitalize text-xs"
                          >
                            {t.status}
                          </Badge>
                        </td>
                        <td className="px-4 py-2.5 text-xs text-muted-foreground">
                          {new Date(t.created_at).toLocaleString("id-ID")}
                        </td>
                        <td className="px-4 py-2.5">
                          <div className="flex items-center gap-1.5">
                            <Button
                              size="sm"
                              variant="ghost"
                              className="h-7 px-2 gap-1 text-xs"
                              onClick={() => setDetailTopupId(t.id)}
                            >
                              <Info size={12} /> Detail
                            </Button>
                            {t.status === "pending" ? (
                              <>
                                <Button
                                  size="sm"
                                  className="h-7 px-2.5 gap-1 text-xs"
                                  disabled={processTopupMut.isPending}
                                  onClick={() => setConfirmTopup({ item: t, approved: true })}
                                >
                                  <CheckCircle2 size={12} /> Approve
                                </Button>
                                <Button
                                  size="sm"
                                  variant="outline"
                                  className="h-7 px-2.5 gap-1 text-xs text-destructive hover:bg-destructive/10 hover:text-destructive"
                                  disabled={processTopupMut.isPending}
                                  onClick={() => setConfirmTopup({ item: t, approved: false })}
                                >
                                  <XCircle size={12} /> Reject
                                </Button>
                              </>
                            ) : (
                              <span className="text-xs text-muted-foreground">
                                {t.paid_at ? `Paid ${new Date(t.paid_at).toLocaleDateString("id-ID")}` : "Selesai"}
                              </span>
                            )}
                          </div>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}

          {topupMeta && topupMeta.last_page > 1 && (
            <div className="flex items-center justify-between px-4 py-3 border-t text-xs">
              <span className="text-muted-foreground">
                Page {topupMeta.page} of {topupMeta.last_page} ({topupMeta.total} orders)
              </span>
              <div className="flex gap-2">
                <Button
                  size="sm"
                  variant="outline"
                  onClick={() => setTopupPage((p) => p - 1)}
                  disabled={topupPage === 1}
                >
                  Previous
                </Button>
                <Button
                  size="sm"
                  variant="outline"
                  onClick={() => setTopupPage((p) => p + 1)}
                  disabled={topupPage === topupMeta.last_page}
                >
                  Next
                </Button>
              </div>
            </div>
          )}
        </CardContent>
      </Card>

      {/* Revenue chart (bar) */}
      <Card>
        <CardHeader>
          <CardTitle className="text-base">Daily Revenue</CardTitle>
        </CardHeader>
        <CardContent>
          {ov?.daily_revenue?.length ? (
            <div className="flex items-end gap-1 h-32 overflow-x-auto">
              {ov.daily_revenue.map((d) => (
                <div
                  key={d.day}
                  className="flex flex-col items-center gap-1 min-w-[28px]"
                  title={`${d.day}: ${formatIDR(d.revenue)}`}
                >
                  <div
                    className="w-5 rounded-t bg-primary transition-all"
                    style={{ height: Math.max(4, (d.revenue / maxRevenue) * 96) }}
                  />
                  <span className="text-[9px] text-muted-foreground -rotate-45 origin-top-left">
                    {d.day.slice(5)}
                  </span>
                </div>
              ))}
            </div>
          ) : (
            <p className="text-sm text-muted-foreground">No revenue data for this period.</p>
          )}
        </CardContent>
      </Card>

      <div className="grid gap-4 lg:grid-cols-2">
        {/* Top author earners (with Withdrawn & Remaining Net Balance) */}
        <Card>
          <CardHeader>
            <CardTitle className="text-base">Top Author Earners & Saldo Tersisa</CardTitle>
            <p className="text-xs text-muted-foreground">
              {PERIOD_LABELS[period] ?? "Last 30 days"} · Pemasukan kotor vs yang sudah ditarik & sisa saldo aktif
            </p>
          </CardHeader>
          <CardContent className="space-y-3">
            {earningsQ.isLoading ? (
              Array.from({ length: 5 }).map((_, i) => <Skeleton key={i} className="h-12 w-full" />)
            ) : (earningsQ.data?.data ?? []).length === 0 ? (
              <p className="text-sm text-muted-foreground">Belum ada pendapatan author pada periode ini.</p>
            ) : (
              earningsQ.data?.data?.map((a, i) => (
                <div
                  key={a.author_id}
                  className="flex items-center justify-between rounded-lg border p-2.5 text-sm"
                >
                  <div className="flex items-center gap-2.5">
                    <span className="w-5 text-center text-muted-foreground font-mono text-xs">{i + 1}</span>
                    <div>
                      <div className="flex items-center gap-1.5">
                        <p className="font-medium">{a.pen_name ?? a.name}</p>
                        <Badge variant="outline" className="text-[10px] capitalize">
                          {a.author_tier}
                        </Badge>
                      </div>
                      <p className="text-[11px] text-muted-foreground mt-0.5">
                        Masuk: +{a.total_earned.toLocaleString()} koin ({formatIDR(a.total_idr)}) · Ditarik:{" "}
                        <span className="text-destructive font-medium">
                          -{(a.withdrawn_coins ?? 0).toLocaleString()} koin
                        </span>
                      </p>
                    </div>
                  </div>
                  <div className="text-right">
                    <p className="font-bold text-emerald-600">
                      Sisa: {(a.current_coins ?? 0).toLocaleString()} koin
                    </p>
                    <p className="text-xs text-muted-foreground">
                      {formatIDR(a.current_idr ?? 0)}
                    </p>
                  </div>
                </div>
              ))
            )}
          </CardContent>
        </Card>

        {/* Top spenders */}
        <Card>
          <CardHeader>
            <CardTitle className="text-base flex items-center gap-2">
              <Users size={15} /> Top Spenders (Pembaca)
            </CardTitle>
            <p className="text-xs text-muted-foreground">
              Total koin yang dibelanjakan pembaca (unlock episode & tip) beserta sisa koin di dompet
            </p>
          </CardHeader>
          <CardContent className="space-y-2.5">
            {spendersQ.isLoading ? (
              Array.from({ length: 5 }).map((_, i) => <Skeleton key={i} className="h-10 w-full" />)
            ) : (spendersQ.data?.data ?? []).length === 0 ? (
              <p className="text-sm text-muted-foreground">Belum ada transaksi pembelanjaan koin.</p>
            ) : (
              (spendersQ.data?.data ?? []).map((s: SpenderRow, i: number) => (
                <div
                  key={s.user_id}
                  className="flex items-center justify-between rounded-lg border p-2.5 text-sm"
                >
                  <div className="flex items-center gap-2">
                    <span className="w-5 text-center text-muted-foreground font-mono text-xs">{i + 1}</span>
                    <div>
                      <p className="font-medium">{s.name}</p>
                      {typeof s.current_coins === "number" && (
                        <p className="text-[11px] text-muted-foreground">
                          Sisa saldo: {s.current_coins.toLocaleString()} koin
                        </p>
                      )}
                    </div>
                  </div>
                  <div className="text-right">
                    <p className="font-bold text-amber-600">{s.coins_spent.toLocaleString()} coins spent</p>
                  </div>
                </div>
              ))
            )}
          </CardContent>
        </Card>
      </div>

      {/* Modal Preview Foto Bukti Transfer */}
      <Dialog open={!!previewProof} onOpenChange={(o) => !o && setPreviewProof(null)}>
        <DialogContent className="max-w-lg">
          <DialogHeader>
            <DialogTitle className="text-base">
              Bukti Transfer QRIS - {previewProof?.order_id}
            </DialogTitle>
          </DialogHeader>
          {previewProof && (
            <div className="space-y-3">
              <div className="rounded-lg border bg-muted/40 p-3 text-xs space-y-1">
                <div className="flex justify-between">
                  <span className="text-muted-foreground">User</span>
                  <span className="font-medium">
                    {previewProof.user_name} ({previewProof.user_email})
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Nominal</span>
                  <span className="font-mono font-bold">{formatIDR(previewProof.amount_idr)}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Item</span>
                  <span className="font-medium">
                    {isProOrder(previewProof)
                      ? `Author Pro (${formatProDuration(previewProof.pro_days || previewProof.coins_requested)})`
                      : `+${previewProof.coins_requested.toLocaleString()} Koin`}
                  </span>
                </div>
              </div>

              <div className="rounded-xl border overflow-hidden bg-black/5 flex items-center justify-center max-h-[420px]">
                <AuthenticatedProofImage
                  topupId={previewProof.id}
                  fallbackUrl={previewProof.proof_url}
                  alt={`Bukti TF ${previewProof.order_id}`}
                />
              </div>

              <div className="flex items-center justify-between pt-1">
                {(() => {
                  const imgUrl = resolveProofUrl(previewProof.proof_url);
                  if (!imgUrl) return <span />;
                  return (
                    <a
                      href={imgUrl}
                      target="_blank"
                      rel="noreferrer"
                      className="inline-flex items-center gap-1 text-xs text-primary hover:underline"
                    >
                      <ExternalLink size={12} /> Buka ukuran penuh di tab baru
                    </a>
                  );
                })()}
                {previewProof.status === "pending" && (
                  <div className="flex gap-2">
                    <Button
                      size="sm"
                      variant="outline"
                      className="text-destructive"
                      onClick={() => {
                        const item = previewProof;
                        setPreviewProof(null);
                        setConfirmTopup({ item, approved: false });
                      }}
                    >
                      Tolak
                    </Button>
                    <Button
                      size="sm"
                      onClick={() => {
                        const item = previewProof;
                        setPreviewProof(null);
                        setConfirmTopup({ item, approved: true });
                      }}
                    >
                      Setujui Sekarang
                    </Button>
                  </div>
                )}
              </div>
            </div>
          )}
          <DialogFooter>
            <Button variant="ghost" size="sm" onClick={() => setPreviewProof(null)}>
              Tutup
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={detailTopupId !== null} onOpenChange={(o) => !o && setDetailTopupId(null)}>
        <DialogContent className="max-w-lg max-h-[85vh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle className="text-base">Detail Pesanan #{detailTopupId}</DialogTitle>
          </DialogHeader>
          {detailQ.isLoading ? (
            <div className="space-y-2">
              <Skeleton className="h-24 w-full" />
              <Skeleton className="h-40 w-full" />
            </div>
          ) : detailQ.isError || !detailQ.data ? (
            <p className="text-sm text-destructive py-4">Gagal memuat detail pesanan.</p>
          ) : (
            <div className="space-y-3 text-xs">
              <div className="rounded-lg border bg-muted/40 p-3 space-y-1.5">
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Order ID</span>
                  <span className="font-mono font-semibold">{detailQ.data.order.order_id}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">User</span>
                  <span className="font-medium">
                    {detailQ.data.order.user_name} ({detailQ.data.order.user_email})
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Item</span>
                  <span className="font-medium">
                    {isProOrder(detailQ.data.order)
                      ? `Author Pro (${formatProDuration(
                          detailQ.data.order.pro_days || detailQ.data.order.coins_requested
                        )})`
                      : `+${detailQ.data.order.coins_requested.toLocaleString()} Koin`}
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Nominal</span>
                  <span className="font-mono font-bold">{formatIDR(detailQ.data.order.amount_idr)}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Status</span>
                  <span className="capitalize font-semibold">{detailQ.data.order.status}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Waktu Order</span>
                  <span>{new Date(detailQ.data.order.created_at).toLocaleString("id-ID")}</span>
                </div>
                {detailQ.data.order.paid_at && (
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">Diproses / Dibayar</span>
                    <span>{new Date(detailQ.data.order.paid_at).toLocaleString("id-ID")}</span>
                  </div>
                )}
              </div>

              {detailQ.data.has_proof ? (
                <div className="rounded-xl border overflow-hidden bg-black/5 flex items-center justify-center max-h-[360px]">
                  <AuthenticatedProofImage
                    topupId={detailQ.data.order.id}
                    fallbackUrl={detailQ.data.order.proof_url}
                    alt={`Bukti TF ${detailQ.data.order.order_id}`}
                  />
                </div>
              ) : (
                <p className="text-muted-foreground text-center py-3 border rounded-lg">
                  User belum mengunggah foto bukti transfer.
                </p>
              )}

              {detailQ.data.order.status === "pending" && (
                <div className="flex justify-end gap-2 pt-1">
                  <Button
                    size="sm"
                    variant="outline"
                    className="text-destructive"
                    onClick={() => {
                      const item = detailQ.data!.order;
                      setDetailTopupId(null);
                      setConfirmTopup({ item, approved: false });
                    }}
                  >
                    Tolak
                  </Button>
                  <Button
                    size="sm"
                    onClick={() => {
                      const item = detailQ.data!.order;
                      setDetailTopupId(null);
                      setConfirmTopup({ item, approved: true });
                    }}
                  >
                    Setujui Sekarang
                  </Button>
                </div>
              )}
            </div>
          )}
          <DialogFooter>
            <Button variant="ghost" size="sm" onClick={() => setDetailTopupId(null)}>
              Tutup
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <ConfirmDialog
        open={!!confirmTopup}
        onOpenChange={(o) => {
          if (!o && !processTopupMut.isPending) setConfirmTopup(null);
        }}
        title={confirmTopup?.approved ? "Setujui Pembayaran QRIS?" : "Tolak Pembayaran QRIS?"}
        description={
          confirmTopup?.approved
            ? isProOrder(confirmTopup.item)
              ? `Setujui pesanan Author Pro ${confirmTopup.item.order_id} milik ${confirmTopup.item.user_name} senilai ${formatIDR(
                  confirmTopup.item.amount_idr
                )}? Status Author Pro (${formatProDuration(
                  confirmTopup.item.pro_days || confirmTopup.item.coins_requested
                )}) akan otomatis aktif dan user menerima notifikasi.`
              : `Setujui pesanan ${confirmTopup.item.order_id} milik ${confirmTopup.item.user_name} senilai ${formatIDR(
                  confirmTopup.item.amount_idr
                )}? Saldo user akan bertambah +${confirmTopup.item.coins_requested.toLocaleString()} koin secara otomatis.`
            : `Tolak pesanan ${confirmTopup?.item.order_id} milik ${confirmTopup?.item.user_name}?`
        }
        confirmLabel={confirmTopup?.approved ? "Ya, Setujui & Aktifkan" : "Ya, Tolak Pesanan"}
        destructive={!confirmTopup?.approved}
        isPending={processTopupMut.isPending}
        requireCheckLabel={
          confirmTopup?.approved
            ? `Saya sudah memeriksa bukti transfer untuk ${confirmTopup.item.order_id} dan memastikan nominal ${formatIDR(
                confirmTopup.item.amount_idr
              )} telah masuk.`
            : undefined
        }
        onConfirm={() => {
          if (!confirmTopup) return;
          processTopupMut.mutate({ id: confirmTopup.item.id, approved: confirmTopup.approved });
        }}
      />
    </div>
  );
}
