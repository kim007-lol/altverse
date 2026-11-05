"use client";

import { useState } from "react";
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
} from "lucide-react";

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

  const debouncedTopupSearch = useDebouncedValue(topupSearch);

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
    onSuccess: (_, { approved }) => {
      toast.success(
        approved
          ? "Pembayaran QRIS disetujui dan otomatis diaktifkan ke akun user"
          : "Pesanan pembayaran QRIS ditolak"
      );
      qc.invalidateQueries({ queryKey: ["admin-topups"] });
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
                Cek foto bukti transfer yang diunggah user (R2) atau konfirmasi WA 085755334065, lalu klik Approve untuk mengaktifkan koin / Author Pro.
              </p>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <div className="relative w-56">
                <Search size={13} className="absolute left-2.5 top-1/2 -translate-y-1/2 text-muted-foreground" />
                <Input
                  placeholder="Order ID / nama / email..."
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
                        <td className="px-4 py-2.5 font-mono text-xs">{t.order_id}</td>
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
                            <span className="text-[11px] text-muted-foreground">Belum unggah / via WA</span>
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
                          {t.status === "pending" ? (
                            <div className="flex items-center gap-1.5">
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
                            </div>
                          ) : (
                            <span className="text-xs text-muted-foreground">
                              {t.paid_at ? `Paid ${new Date(t.paid_at).toLocaleDateString("id-ID")}` : "Selesai"}
                            </span>
                          )}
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
              Bukti Transfer QRIS — {previewProof?.order_id}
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

              {previewProof.proof_url && (
                <div className="rounded-xl border overflow-hidden bg-black/5 flex items-center justify-center max-h-[420px]">
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img
                    src={previewProof.proof_url}
                    alt={`Bukti TF ${previewProof.order_id}`}
                    className="max-h-[420px] w-auto object-contain"
                  />
                </div>
              )}

              <div className="flex items-center justify-between pt-1">
                {previewProof.proof_url && (
                  <a
                    href={previewProof.proof_url}
                    target="_blank"
                    rel="noreferrer"
                    className="inline-flex items-center gap-1 text-xs text-primary hover:underline"
                  >
                    <ExternalLink size={12} /> Buka ukuran penuh di tab baru
                  </a>
                )}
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
        onConfirm={() => {
          if (!confirmTopup) return;
          processTopupMut.mutate({ id: confirmTopup.item.id, approved: confirmTopup.approved });
        }}
      />
    </div>
  );
}
