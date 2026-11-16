"use client";

import { useState } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { api } from "@/lib/api";
import { toast } from "sonner";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogFooter,
} from "@/components/ui/dialog";
import { Skeleton } from "@/components/ui/skeleton";
import { ConfirmDialog } from "@/components/shared/confirm-dialog";
import { apiErrorMessage } from "@/lib/utils";
import {
  Award,
  Calendar,
  Clock,
  Coins,
  Crown,
  Eye,
  Gem,
  Plus,
  ShieldAlert,
  Sparkles,
  StopCircle,
  Trophy,
  Users,
} from "lucide-react";

interface Season {
  id: number;
  name: string;
  start_date: string;
  end_date: string;
  is_active: boolean;
  created_at: string;
}

interface LeaderRow {
  user_id: number;
  name: string;
  avatar_url: string | null;
  xp: number;
  rank: number;
}

interface ReaderSummary {
  user_id: number;
  name: string;
  username?: string | null;
  avatar_url?: string | null;
  xp: number;
  rank: number;
  prize: string;
  coin_prize: number;
}

interface AuthorSummary {
  author_id: number;
  name: string;
  pen_name?: string | null;
  avatar_url?: string | null;
  coins_earned: number;
  rank: number;
  prize: string;
  pro_days: number;
}

interface SupporterSummary {
  user_id: number;
  name: string;
  username?: string | null;
  avatar_url?: string | null;
  coins_spent: number;
  rank: number;
  prize: string;
}

interface RewardCatalogItem {
  category: string;
  rank: string;
  prize: string;
  coin_reward: number;
  pro_days: number;
  badge_slug: string;
  badge_name: string;
  nameplate_id: string;
  icon: string;
}

interface SeasonSummaryData {
  season: Season;
  days_remaining: number;
  top_readers: ReaderSummary[];
  top_authors: AuthorSummary[];
  top_supporters: SupporterSummary[];
  rewards: RewardCatalogItem[];
}

export default function SeasonsPage() {
  const qc = useQueryClient();
  const [creating, setCreating] = useState(false);
  const [viewSeason, setViewSeason] = useState<Season | null>(null);
  const [form, setForm] = useState({ name: "", start_date: "", end_date: "" });
  const [pendingEndId, setPendingEndId] = useState<number | null>(null);
  const [confirmEnd, setConfirmEnd] = useState<Season | null>(null);
  const [confirmFinalize, setConfirmFinalize] = useState<Season | null>(null);
  const [showSummaryModal, setShowSummaryModal] = useState(false);

  // 1. Fetch seasons list
  const seasonsQ = useQuery<{ data: Season[] }>({
    queryKey: ["admin-seasons"],
    queryFn: async () => {
      const { data } = await api.get("/admin/seasons?per_page=20");
      return data;
    },
  });

  // 2. Fetch active season summary & candidates
  const summaryQ = useQuery<{ data: SeasonSummaryData }>({
    queryKey: ["admin-active-season-summary"],
    queryFn: async () => {
      const { data } = await api.get("/admin/seasons/active/summary");
      return data;
    },
    retry: 1,
  });

  // 3. Leaderboard query for specific season
  const leaderQ = useQuery<{ data: LeaderRow[] }>({
    queryKey: ["season-leaderboard", viewSeason?.id],
    queryFn: async () => {
      const { data } = await api.get(`/admin/seasons/${viewSeason!.id}/leaderboard`);
      return data.data;
    },
    enabled: !!viewSeason,
  });

  // Mutations
  const createMut = useMutation({
    mutationFn: () => api.post("/admin/seasons", form),
    onSuccess: () => {
      toast.success("Musim baru berhasil dibuat");
      qc.invalidateQueries({ queryKey: ["admin-seasons"] });
      qc.invalidateQueries({ queryKey: ["admin-active-season-summary"] });
      setCreating(false);
      setForm({ name: "", start_date: "", end_date: "" });
    },
    onError: (err) => toast.error(apiErrorMessage(err, "Gagal membuat musim baru")),
  });

  const endMut = useMutation({
    mutationFn: (id: number) => {
      setPendingEndId(id);
      return api.post(`/admin/seasons/${id}/end`);
    },
    onSuccess: () => {
      toast.success("Musim ditandai selesai");
      qc.invalidateQueries({ queryKey: ["admin-seasons"] });
      qc.invalidateQueries({ queryKey: ["admin-active-season-summary"] });
      setPendingEndId(null);
      setConfirmEnd(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal mengakhiri musim"));
      setPendingEndId(null);
      setConfirmEnd(null);
    },
  });

  const finalizeMut = useMutation({
    mutationFn: (id: number) => api.post(`/admin/seasons/${id}/finalize`),
    onSuccess: () => {
      toast.success("Musim berhasil ditutup! Hadiah koin, Author Pro, badge, dan nameplate otomatis dibagikan ke para juara.");
      qc.invalidateQueries({ queryKey: ["admin-seasons"] });
      qc.invalidateQueries({ queryKey: ["admin-active-season-summary"] });
      setConfirmFinalize(null);
      setShowSummaryModal(false);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal menutup musim dan membagikan hadiah"));
      setConfirmFinalize(null);
    },
  });

  const seasons = seasonsQ.data?.data ?? [];
  const activeSeasonSummary = summaryQ.data?.data;
  const activeSeason = seasons.find((s) => s.is_active) ?? activeSeasonSummary?.season;

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold flex items-center gap-2">
            <Trophy className="w-6 h-6 text-amber-500" />
            <span>Manajemen Musim & Turnamen Leaderboard</span>
          </h1>
          <p className="text-xs text-muted-foreground mt-0.5">
            Kelola rotasi musim 90 hari, pantau klasemen calon juara, dan distribusikan hadiah turnamen resmi.
          </p>
        </div>
        <Button onClick={() => setCreating(true)} className="gap-2">
          <Plus size={15} /> Buat Musim Baru
        </Button>
      </div>

      {/* Active Season Banner / Card */}
      {activeSeasonSummary && (
        <Card className="border-amber-500/40 bg-gradient-to-br from-amber-500/5 via-background to-background">
          <CardHeader className="pb-3">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-2">
                <Crown className="w-5 h-5 text-amber-500" />
                <CardTitle className="text-lg font-bold">
                  {activeSeasonSummary.season.name}
                </CardTitle>
                <Badge className="bg-amber-500 hover:bg-amber-600 text-black font-bold text-xs">
                  Musim Berjalan
                </Badge>
              </div>
              <div className="flex items-center gap-2 text-xs font-semibold px-3 py-1.5 rounded-lg border bg-background/80">
                <Clock className="w-4 h-4 text-amber-500" />
                <span>
                  Sisa Durasi:{" "}
                  <strong className="text-foreground">
                    {activeSeasonSummary.days_remaining} Hari
                  </strong>
                </span>
              </div>
            </div>
          </CardHeader>
          <CardContent className="space-y-4">
            <div className="flex items-center gap-4 text-xs text-muted-foreground">
              <span className="flex items-center gap-1.5">
                <Calendar className="w-3.5 h-3.5" />
                Mulai:{" "}
                <strong className="text-foreground font-medium">
                  {new Date(activeSeasonSummary.season.start_date).toLocaleDateString("id-ID", {
                    day: "numeric",
                    month: "long",
                    year: "numeric",
                  })}
                </strong>
              </span>
              <span>-</span>
              <span className="flex items-center gap-1.5">
                <Calendar className="w-3.5 h-3.5" />
                Selesai:{" "}
                <strong className="text-foreground font-medium">
                  {new Date(activeSeasonSummary.season.end_date).toLocaleDateString("id-ID", {
                    day: "numeric",
                    month: "long",
                    year: "numeric",
                  })}
                </strong>
              </span>
            </div>

            {/* Quick Reward Matrix Teaser */}
            <div className="grid grid-cols-1 md:grid-cols-3 gap-3 pt-2">
              <div className="p-3 rounded-xl border bg-background/60 space-y-1.5">
                <div className="flex items-center gap-1.5 text-xs font-bold text-amber-500">
                  <Coins className="w-4 h-4" />
                  <span>Grand Prize Top Reader XP</span>
                </div>
                <p className="text-xs text-muted-foreground">
                  #1: 100 Koin | #2: 60 Koin | #3: 40 Koin | #4-#10: 20 Koin (Turnamen 90 hari).
                </p>
              </div>

              <div className="p-3 rounded-xl border bg-background/60 space-y-1.5">
                <div className="flex items-center gap-1.5 text-xs font-bold text-rose-500">
                  <Sparkles className="w-4 h-4" />
                  <span>Apresiasi Top Author</span>
                </div>
                <p className="text-xs text-muted-foreground">
                  #1: 60 Hari Pro + Banner Beranda | #2-#3: 30 Hari Pro | #4-#10: 14 Hari Pro.
                </p>
              </div>

              <div className="p-3 rounded-xl border bg-background/60 space-y-1.5">
                <div className="flex items-center gap-1.5 text-xs font-bold text-emerald-500">
                  <Gem className="w-4 h-4" />
                  <span>Penghargaan Top Supporter</span>
                </div>
                <p className="text-xs text-muted-foreground">
                  Gelar Emperor Supporter, Royal Supporter, Spotlight AU, & Background ID Ungu.
                </p>
              </div>
            </div>

            {/* Action Bar */}
            <div className="flex flex-wrap items-center justify-end gap-2 pt-2 border-t">
              <Button
                variant="outline"
                size="sm"
                className="gap-1.5"
                onClick={() => setShowSummaryModal(true)}
              >
                <Eye className="w-4 h-4" />
                <span>Lihat Simulasi Calon Juara ({activeSeasonSummary.top_readers.length} Kandidat)</span>
              </Button>
              <Button
                variant="destructive"
                size="sm"
                className="gap-1.5 font-bold"
                onClick={() => setConfirmFinalize(activeSeasonSummary.season)}
                disabled={finalizeMut.isPending}
              >
                <ShieldAlert className="w-4 h-4" />
                <span>Tutup Musim & Bagikan Hadiah Sekarang</span>
              </Button>
            </div>
          </CardContent>
        </Card>
      )}

      {/* Season History List */}
      <div className="space-y-3">
        <h2 className="text-sm font-bold uppercase tracking-wider text-muted-foreground">
          Daftar Seluruh Musim
        </h2>

        {seasonsQ.isLoading ? (
          Array.from({ length: 3 }).map((_, i) => (
            <Skeleton key={i} className="h-20 rounded-xl" />
          ))
        ) : seasons.length === 0 ? (
          <p className="text-sm text-muted-foreground">Belum ada musim yang terdaftar.</p>
        ) : (
          seasons.map((s) => (
            <Card key={s.id} className={s.is_active ? "border-amber-500/50 shadow-sm" : ""}>
              <CardContent className="flex items-center justify-between py-4">
                <div>
                  <div className="flex items-center gap-2">
                    <Trophy
                      size={15}
                      className={s.is_active ? "text-amber-500" : "text-muted-foreground"}
                    />
                    <p className="font-semibold">{s.name}</p>
                    {s.is_active && (
                      <Badge className="bg-amber-500 text-black text-xs">Aktif</Badge>
                    )}
                  </div>
                  <p className="text-xs text-muted-foreground mt-0.5">
                    {new Date(s.start_date).toLocaleDateString("id-ID")} -{" "}
                    {new Date(s.end_date).toLocaleDateString("id-ID")}
                  </p>
                </div>
                <div className="flex gap-2">
                  <Button
                    size="sm"
                    variant="outline"
                    onClick={() => setViewSeason(s)}
                  >
                    Klasemen
                  </Button>
                  {s.is_active && (
                    <>
                      <Button
                        size="sm"
                        variant="default"
                        className="bg-amber-500 hover:bg-amber-600 text-black font-semibold text-xs gap-1"
                        onClick={() => setConfirmFinalize(s)}
                      >
                        <Award size={13} /> Finalize
                      </Button>
                      <Button
                        size="sm"
                        variant="outline"
                        className="gap-1 text-destructive hover:bg-destructive/10 hover:text-destructive text-xs"
                        onClick={() => setConfirmEnd(s)}
                        disabled={pendingEndId === s.id}
                      >
                        <StopCircle size={13} /> Tutup Manual
                      </Button>
                    </>
                  )}
                </div>
              </CardContent>
            </Card>
          ))
        )}
      </div>

      {/* Create Season Dialog */}
      <Dialog open={creating} onOpenChange={setCreating}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Buat Musim Baru</DialogTitle>
          </DialogHeader>
          <div className="space-y-3 py-2">
            <div className="space-y-1">
              <Label>Nama Musim</Label>
              <Input
                placeholder="Contoh: Season 2: Era Baru 2026"
                value={form.name}
                onChange={(e) => setForm((f) => ({ ...f, name: e.target.value }))}
              />
            </div>
            <div className="grid grid-cols-2 gap-3">
              <div className="space-y-1">
                <Label>Tanggal Mulai</Label>
                <Input
                  type="date"
                  value={form.start_date}
                  onChange={(e) => setForm((f) => ({ ...f, start_date: e.target.value }))}
                />
              </div>
              <div className="space-y-1">
                <Label>Tanggal Selesai</Label>
                <Input
                  type="date"
                  value={form.end_date}
                  onChange={(e) => setForm((f) => ({ ...f, end_date: e.target.value }))}
                />
              </div>
            </div>
            <p className="text-xs text-muted-foreground">
              Membuat musim baru otomatis menonaktifkan musim yang sedang aktif dan memulai hitungan mundur baru.
            </p>
          </div>
          <DialogFooter>
            <Button variant="ghost" onClick={() => setCreating(false)}>
              Batal
            </Button>
            <Button
              onClick={() => createMut.mutate()}
              disabled={
                createMut.isPending ||
                !form.name ||
                !form.start_date ||
                !form.end_date ||
                form.end_date < form.start_date
              }
            >
              {createMut.isPending ? "Memproses…" : "Simpan Musim"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {/* Season Leaderboard Dialog */}
      <Dialog open={!!viewSeason} onOpenChange={(o) => !o && setViewSeason(null)}>
        <DialogContent className="max-w-md">
          <DialogHeader>
            <DialogTitle>Klasemen XP: {viewSeason?.name}</DialogTitle>
          </DialogHeader>
          <div className="max-h-80 overflow-y-auto space-y-2">
            {leaderQ.isLoading ? (
              Array.from({ length: 5 }).map((_, i) => (
                <Skeleton key={i} className="h-8 w-full" />
              ))
            ) : (leaderQ.data?.data ?? []).length === 0 ? (
              <p className="text-sm text-muted-foreground text-center py-4">
                Belum ada data aktivitas pembaca pada musim ini.
              </p>
            ) : (
              (leaderQ.data?.data ?? []).map((row) => (
                <div key={row.user_id} className="flex items-center justify-between text-sm py-1 border-b">
                  <div className="flex items-center gap-2">
                    <span
                      className={`w-6 text-center font-bold text-xs ${
                        row.rank <= 3 ? "text-amber-500 font-extrabold" : "text-muted-foreground"
                      }`}
                    >
                      #{row.rank}
                    </span>
                    <p className="font-medium">{row.name}</p>
                  </div>
                  <p className="font-mono font-bold">{row.xp.toLocaleString("id-ID")} XP</p>
                </div>
              ))
            )}
          </div>
        </DialogContent>
      </Dialog>

      {/* Candidate Simulation Modal */}
      <Dialog open={showSummaryModal} onOpenChange={setShowSummaryModal}>
        <DialogContent className="max-w-2xl max-h-[85vh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle className="flex items-center gap-2 text-base">
              <Trophy className="w-5 h-5 text-amber-500" />
              <span>Simulasi Calon Juara: {activeSeasonSummary?.season.name}</span>
            </DialogTitle>
          </DialogHeader>

          <div className="space-y-5 text-xs">
            {/* Top Readers */}
            <div className="space-y-2">
              <div className="flex items-center gap-1.5 font-bold text-amber-500 text-sm">
                <Coins className="w-4 h-4" />
                <span>Top 10 Reader XP (Penerima Hadiah Koin & Nameplate)</span>
              </div>
              <div className="border rounded-xl divide-y">
                {(activeSeasonSummary?.top_readers ?? []).length === 0 ? (
                  <p className="p-3 text-muted-foreground text-center">Belum ada peserta XP.</p>
                ) : (
                  (activeSeasonSummary?.top_readers ?? []).map((r) => (
                    <div key={r.user_id} className="p-2.5 flex items-center justify-between">
                      <div className="flex items-center gap-2">
                        <span className="font-bold w-6 text-center">#{r.rank}</span>
                        <div>
                          <p className="font-bold text-foreground">{r.name}</p>
                          <p className="text-[10px] text-muted-foreground font-mono">{r.xp.toLocaleString("id-ID")} XP</p>
                        </div>
                      </div>
                      <Badge variant="outline" className="text-amber-500 border-amber-500/30">
                        {r.prize}
                      </Badge>
                    </div>
                  ))
                )}
              </div>
            </div>

            {/* Top Authors */}
            <div className="space-y-2">
              <div className="flex items-center gap-1.5 font-bold text-rose-500 text-sm">
                <Sparkles className="w-4 h-4" />
                <span>Top Authors (Penerima Durasi Author Pro & Spotlight)</span>
              </div>
              <div className="border rounded-xl divide-y">
                {(activeSeasonSummary?.top_authors ?? []).length === 0 ? (
                  <p className="p-3 text-muted-foreground text-center">Belum ada transaksi pendapatan author.</p>
                ) : (
                  (activeSeasonSummary?.top_authors ?? []).map((a) => (
                    <div key={a.author_id} className="p-2.5 flex items-center justify-between">
                      <div className="flex items-center gap-2">
                        <span className="font-bold w-6 text-center">#{a.rank}</span>
                        <div>
                          <p className="font-bold text-foreground">{a.pen_name || a.name}</p>
                          <p className="text-[10px] text-muted-foreground font-mono">{a.coins_earned} Koin Pendapatan</p>
                        </div>
                      </div>
                      <Badge variant="outline" className="text-rose-500 border-rose-500/30">
                        {a.prize}
                      </Badge>
                    </div>
                  ))
                )}
              </div>
            </div>

            {/* Top Supporters */}
            <div className="space-y-2">
              <div className="flex items-center gap-1.5 font-bold text-emerald-500 text-sm">
                <Gem className="w-4 h-4" />
                <span>Top Supporters (Penerima Gelar Sultan & Nameplate Ungu)</span>
              </div>
              <div className="border rounded-xl divide-y">
                {(activeSeasonSummary?.top_supporters ?? []).length === 0 ? (
                  <p className="p-3 text-muted-foreground text-center">Belum ada donasi supporter.</p>
                ) : (
                  (activeSeasonSummary?.top_supporters ?? []).map((s) => (
                    <div key={s.user_id} className="p-2.5 flex items-center justify-between">
                      <div className="flex items-center gap-2">
                        <span className="font-bold w-6 text-center">#{s.rank}</span>
                        <div>
                          <p className="font-bold text-foreground">{s.name}</p>
                          <p className="text-[10px] text-muted-foreground font-mono">{s.coins_spent} Koin Terpakai</p>
                        </div>
                      </div>
                      <Badge variant="outline" className="text-emerald-500 border-emerald-500/30">
                        {s.prize}
                      </Badge>
                    </div>
                  ))
                )}
              </div>
            </div>
          </div>

          <DialogFooter className="pt-3 border-t">
            <Button variant="outline" onClick={() => setShowSummaryModal(false)}>
              Tutup
            </Button>
            {activeSeasonSummary?.season && (
              <Button
                variant="default"
                className="bg-amber-500 hover:bg-amber-600 text-black font-bold gap-1.5"
                onClick={() => {
                  setShowSummaryModal(false);
                  setConfirmFinalize(activeSeasonSummary.season);
                }}
              >
                <Award className="w-4 h-4" />
                <span>Finalize & Bagikan Hadiah</span>
              </Button>
            )}
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {/* Finalize Season Confirm Dialog */}
      <ConfirmDialog
        open={!!confirmFinalize}
        onOpenChange={(o) => {
          if (!o && !finalizeMut.isPending) setConfirmFinalize(null);
        }}
        title="Tutup Musim & Bagikan Hadiah Turnamen?"
        description={`Tindakan ini akan mengunci peringkat ${confirmFinalize?.name}, mendistribusikan koin turnamen resmi (100/60/40/20 koin), durasi Author Pro (60/30/14 hari), Rare Badge eksklusif, dan Nameplate kepada para pemenang, serta secara otomatis memulai rotasi musim baru (90 hari). Tindakan ini tidak dapat dibatalkan.`}
        confirmLabel={finalizeMut.isPending ? "Membagikan Hadiah…" : "Ya, Finalize & Bagikan Hadiah"}
        isPending={finalizeMut.isPending}
        onConfirm={() => {
          if (confirmFinalize) finalizeMut.mutate(confirmFinalize.id);
        }}
      />

      {/* Manual End Dialog */}
      <ConfirmDialog
        open={!!confirmEnd}
        onOpenChange={(o) => {
          if (!o && !endMut.isPending) setConfirmEnd(null);
        }}
        title="Akhiri musim ini tanpa distribusi hadiah?"
        description={`“${confirmEnd?.name}” akan ditandai nonaktif tanpa membagikan koin turnamen otomatis. Gunakan fitur Finalize jika ingin mendistribusikan hadiah turnamen resmi.`}
        confirmLabel="Ya, akhiri manual"
        destructive
        isPending={endMut.isPending}
        onConfirm={() => {
          if (confirmEnd) endMut.mutate(confirmEnd.id);
        }}
      />
    </div>
  );
}
