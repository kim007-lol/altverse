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
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Skeleton } from "@/components/ui/skeleton";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from "@/components/ui/dialog";
import { ConfirmDialog } from "@/components/shared/confirm-dialog";
import { ConfirmDeleteDialog, type ConfirmDeletePayload } from "@/components/shared/confirm-delete-dialog";
import { UserBanDialog } from "@/components/shared/user-ban-dialog";
import { restrictionLabel, type UserRestriction } from "@/lib/user-restriction";
import { apiErrorMessage } from "@/lib/utils";
import { useDebouncedValue } from "@/lib/use-debounced-value";
import {
  Search,
  ShieldOff,
  ShieldCheck,
  Coins,
  Sparkles,
  Users,
  Check,
  PlusCircle,
  Calendar,
  Zap,
  ArrowRight,
  UserCheck,
  Trash2,
} from "lucide-react";

interface User {
  id: number;
  name: string;
  username?: string | null;
  email: string;
  role: string;
  avatar_url: string | null;
  coins: number;
  level: number;
  author_pro_until: string | null;
  is_author_pro: boolean;
  status: "active" | "banned" | "suspended";
  banned_until?: string | null;
  account_erased_at?: string | null;
  created_at: string;
}

interface CoinTx {
  id: number;
  type: string;
  coins: number;
  notes: string;
  created_at: string;
}

interface PageMeta {
  total: number;
  page: number;
  per_page: number;
  last_page: number;
}

function formatProRemaining(untilIso: string | null): string {
  if (!untilIso) return "Tidak aktif";
  const until = new Date(untilIso);
  const diffMs = until.getTime() - Date.now();
  if (diffMs <= 0) return `Berakhir ${until.toLocaleDateString("id-ID")}`;
  const days = Math.ceil(diffMs / (1000 * 60 * 60 * 24));
  if (days >= 3650) return "LIFETIME (Aktif Selamanya)";
  return `${days} hari tersisa (s/d ${until.toLocaleDateString("id-ID")})`;
}

// Komponen Search User Selector saat modal dibuka tanpa memilih baris tertentu
function UserSearchSelector({ onSelect }: { onSelect: (user: User) => void }) {
  const [query, setQuery] = useState("");
  const debouncedQuery = useDebouncedValue(query);

  const { data, isLoading } = useQuery<{ data: User[] }>({
    queryKey: ["admin-search-users-modal", debouncedQuery],
    queryFn: async () => {
      const { data } = await api.get(`/admin/users?search=${encodeURIComponent(debouncedQuery)}&per_page=8`);
      return data;
    },
    enabled: debouncedQuery.trim().length > 0,
  });

  const results = data?.data ?? [];

  return (
    <div className="space-y-3">
      <Label className="text-xs font-semibold">Cari Pengguna Sasaran:</Label>
      <div className="relative">
        <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground" />
        <Input
          placeholder="Ketik nama, email, atau @username..."
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          className="pl-8 text-xs h-9"
          autoFocus
        />
      </div>

      {isLoading ? (
        <div className="space-y-1.5 py-1">
          <Skeleton className="h-9 w-full" />
          <Skeleton className="h-9 w-full" />
        </div>
      ) : results.length > 0 ? (
        <div className="max-h-48 overflow-y-auto space-y-1 rounded-md border p-1 bg-background">
          {results.map((u) => (
            <button
              key={u.id}
              type="button"
              onClick={() => onSelect(u)}
              className="w-full text-left p-2 rounded hover:bg-muted/60 transition flex items-center justify-between gap-2 text-xs"
            >
              <div className="min-w-0">
                <p className="font-bold truncate">{u.name}</p>
                <p className="text-[11px] text-muted-foreground truncate">
                  {u.username ? `@${u.username} • ` : ""}
                  {u.email}
                </p>
              </div>
              <div className="flex items-center gap-2 shrink-0">
                <Badge variant="outline" className="text-[10px] capitalize">
                  {u.role}
                </Badge>
                <span className="font-mono font-semibold text-amber-600">
                  {u.coins.toLocaleString()} Koin
                </span>
              </div>
            </button>
          ))}
        </div>
      ) : debouncedQuery.trim().length > 0 ? (
        <p className="text-xs text-muted-foreground text-center py-2">
          Tidak ada pengguna yang cocok dengan &quot;{debouncedQuery}&quot;.
        </p>
      ) : (
        <p className="text-[11px] text-muted-foreground italic">
          Ketik minimal 1 karakter untuk mencari user yang ingin disuntik koin / status pro.
        </p>
      )}
    </div>
  );
}

// Modal Suntik Author Pro Kustom (Tanpa Invoice)
function AuthorProDialog({
  initialUser,
  onClose,
}: {
  initialUser?: User | null;
  onClose: () => void;
}) {
  const qc = useQueryClient();
  const [selectedUser, setSelectedUser] = useState<User | null>(initialUser ?? null);
  const [daysInput, setDaysInput] = useState("30");
  const [dateInput, setDateInput] = useState("");
  const [inputMode, setInputMode] = useState<"days" | "date">("days");

  const proMut = useMutation({
    mutationFn: (payload: { days?: number; until_date?: string }) =>
      api.post(`/admin/users/${selectedUser!.id}/author-pro`, payload),
    onSuccess: (_, vars) => {
      const days = vars.days ?? 0;
      toast.success(
        days > 0 || vars.until_date
          ? `Author Pro berhasil diaktifkan untuk ${selectedUser!.name}`
          : `Status Author Pro ${selectedUser!.name} dinonaktifkan`
      );
      qc.invalidateQueries({ queryKey: ["admin-users"] });
      onClose();
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal memperbarui Author Pro"));
    },
  });

  const parsedDays = parseInt(daysInput, 10);
  const isValidDays = !isNaN(parsedDays) && parsedDays > 0;
  const isValidDate = dateInput.trim().length > 0;

  const handleSubmit = () => {
    if (!selectedUser) return;
    if (inputMode === "days") {
      if (isValidDays) proMut.mutate({ days: parsedDays });
    } else {
      if (isValidDate) proMut.mutate({ until_date: dateInput });
    }
  };

  const PRO_PRESET_CHIPS = [
    { label: "+7 Hari (Trial)", days: 7 },
    { label: "+30 Hari (1 Bulan)", days: 30 },
    { label: "+90 Hari (3 Bulan / Season)", days: 90 },
    { label: "+180 Hari (6 Bulan)", days: 180 },
    { label: "+365 Hari (1 Tahun)", days: 365 },
    { label: "LIFETIME (Selamanya)", days: 36500 },
  ];

  return (
    <Dialog open onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Sparkles size={18} className="text-amber-500" />
            <span>Beri Akses Author Pro Kustom</span>
          </DialogTitle>
        </DialogHeader>

        {!selectedUser ? (
          <UserSearchSelector onSelect={(u) => setSelectedUser(u)} />
        ) : (
          <div className="space-y-4">
            {/* User Target Card */}
            <div className="rounded-lg border bg-muted/40 p-3 text-xs space-y-1.5">
              <div className="flex items-center justify-between">
                <div>
                  <span className="font-extrabold text-sm block">{selectedUser.name}</span>
                  <span className="text-muted-foreground text-[11px]">
                    {selectedUser.username ? `@${selectedUser.username} • ` : ""}
                    {selectedUser.email}
                  </span>
                </div>
                {!initialUser && (
                  <Button
                    size="sm"
                    variant="ghost"
                    className="h-7 text-xs text-muted-foreground hover:text-foreground"
                    onClick={() => setSelectedUser(null)}
                  >
                    Ganti User
                  </Button>
                )}
              </div>

              <div className="flex items-center justify-between pt-1 border-t">
                <span className="text-muted-foreground">Status Saat Ini:</span>
                {selectedUser.is_author_pro ? (
                  <Badge className="bg-amber-500/15 text-amber-600 border-amber-500/30">
                    Author Pro Aktif
                  </Badge>
                ) : (
                  <Badge variant="outline">Free Tier</Badge>
                )}
              </div>

              <div className="flex items-center justify-between">
                <span className="text-muted-foreground">Masa Berlaku:</span>
                <span className="font-medium text-amber-600">
                  {formatProRemaining(selectedUser.author_pro_until)}
                </span>
              </div>

              {selectedUser.role === "reader" && (
                <div className="p-2 rounded bg-amber-500/10 border border-amber-500/20 text-[11px] text-amber-800 dark:text-amber-300 flex items-center gap-1.5">
                  <UserCheck size={14} className="shrink-0" />
                  <span>
                    User ini masih Reader. Mengaktifkan Pro akan otomatis menaikkan role menjadi <strong>Author</strong>.
                  </span>
                </div>
              )}
            </div>

            {/* Durasi Cepat (One-Click Injection) */}
            <div className="space-y-2">
              <Label className="text-xs font-semibold text-muted-foreground uppercase tracking-wider">
                Pilih Durasi Cepat (Instan):
              </Label>
              <div className="grid grid-cols-2 gap-2">
                {PRO_PRESET_CHIPS.map((chip) => (
                  <Button
                    key={chip.days}
                    type="button"
                    variant={inputMode === "days" && daysInput === String(chip.days) ? "default" : "outline"}
                    className="h-auto py-2 px-2.5 text-xs justify-start"
                    disabled={proMut.isPending}
                    onClick={() => {
                      setInputMode("days");
                      setDaysInput(String(chip.days));
                    }}
                  >
                    <Zap size={12} className="mr-1.5 text-amber-500 shrink-0" />
                    <span className="truncate">{chip.label}</span>
                  </Button>
                ))}
              </div>
            </div>

            {/* Input Kustom Bebas (Hari atau Tanggal Kalender) */}
            <div className="space-y-2 border-t pt-3">
              <div className="flex items-center justify-between">
                <Label className="text-xs font-semibold">Atur Durasi Kustom:</Label>
                <div className="flex gap-1">
                  <Button
                    size="sm"
                    variant={inputMode === "days" ? "secondary" : "ghost"}
                    className="h-6 px-2 text-[10px]"
                    onClick={() => setInputMode("days")}
                  >
                    Jumlah Hari
                  </Button>
                  <Button
                    size="sm"
                    variant={inputMode === "date" ? "secondary" : "ghost"}
                    className="h-6 px-2 text-[10px]"
                    onClick={() => setInputMode("date")}
                  >
                    Tanggal Berakhir
                  </Button>
                </div>
              </div>

              {inputMode === "days" ? (
                <div className="flex items-center gap-2">
                  <Input
                    type="number"
                    min={1}
                    max={36500}
                    value={daysInput}
                    onChange={(e) => setDaysInput(e.target.value)}
                    placeholder="Contoh: 30, 90, atau 36500"
                    className="text-xs h-9"
                  />
                  <span className="text-xs text-muted-foreground shrink-0 font-medium">Hari</span>
                </div>
              ) : (
                <div className="flex items-center gap-2">
                  <Input
                    type="date"
                    value={dateInput}
                    onChange={(e) => setDateInput(e.target.value)}
                    className="text-xs h-9"
                  />
                  <Calendar size={16} className="text-muted-foreground shrink-0" />
                </div>
              )}
            </div>

            {/* Notice Bebas Invoice */}
            <div className="p-2.5 rounded-lg bg-emerald-500/10 border border-emerald-500/20 text-[11px] text-emerald-800 dark:text-emerald-300">
              ⚡ <strong>Tanpa Invoice & Tanpa Alur Checkout.</strong> Fitur Author Pro akan langsung aktif seketika di akun user, membuka kuota tanpa batas untuk seluruh Studio AU Modern & Classic.
            </div>

            <DialogFooter className="flex items-center justify-between sm:justify-between border-t pt-3">
              {selectedUser.is_author_pro ? (
                <Button
                  variant="destructive"
                  size="sm"
                  disabled={proMut.isPending}
                  onClick={() => proMut.mutate({ days: 0 })}
                >
                  Cabut Status Pro
                </Button>
              ) : (
                <span />
              )}
              <div className="flex gap-2">
                <Button variant="ghost" size="sm" onClick={onClose}>
                  Batal
                </Button>
                <Button
                  size="sm"
                  className="bg-amber-500 hover:bg-amber-600 text-white font-bold"
                  disabled={proMut.isPending || (inputMode === "days" ? !isValidDays : !isValidDate)}
                  onClick={handleSubmit}
                >
                  {proMut.isPending ? "Mengaktifkan..." : "Aktifkan Author Pro Sekarang"}
                </Button>
              </div>
            </DialogFooter>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}

// Modal Suntik Koin Kustom (Tanpa Invoice)
function CoinDialog({
  initialUser,
  onClose,
}: {
  initialUser?: User | null;
  onClose: () => void;
}) {
  const qc = useQueryClient();
  const [selectedUser, setSelectedUser] = useState<User | null>(initialUser ?? null);
  const [amount, setAmount] = useState("");
  const [reason, setReason] = useState("");
  const [confirming, setConfirming] = useState(false);

  const historyQ = useQuery<{ data: CoinTx[] }>({
    queryKey: ["user-coins-history", selectedUser?.id],
    queryFn: async () => {
      const { data } = await api.get(`/admin/users/${selectedUser!.id}/coins/history`);
      return data.data;
    },
    enabled: !!selectedUser?.id,
  });

  const adjustMut = useMutation({
    mutationFn: () =>
      api.post(`/admin/users/${selectedUser!.id}/coins`, {
        amount: parseInt(amount, 10),
        reason: reason.trim() || "Suntik Koin Manual Admin",
      }),
    onSuccess: () => {
      toast.success(`Koin berhasil disuntikkan ke ${selectedUser!.name}`);
      qc.invalidateQueries({ queryKey: ["admin-users"] });
      qc.invalidateQueries({ queryKey: ["user-coins-history", selectedUser!.id] });
      setAmount("");
      setReason("");
      setConfirming(false);
      onClose();
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal menambahkan koin"));
      setConfirming(false);
    },
  });

  const parsed = parseInt(amount, 10);
  const isValid = !isNaN(parsed) && parsed !== 0;

  const currentCoins = selectedUser?.coins ?? 0;
  const newCoinsEst = isValid ? currentCoins + parsed : currentCoins;

  const COIN_CHIPS = [
    { label: "+100", val: 100 },
    { label: "+250", val: 250 },
    { label: "+500", val: 500 },
    { label: "+1.000", val: 1000 },
    { label: "+2.500", val: 2500 },
    { label: "+5.000", val: 5000 },
    { label: "+10.000", val: 10000 },
    { label: "-100", val: -100 },
  ];

  const REASON_SUGGESTIONS = [
    "Bonus Event Altverse",
    "Hadiah Juara Kontes AU",
    "Kompensasi Kendala Sistem",
    "Apresiasi Kreator Terpilih",
    "Manual Injection Admin",
  ];

  return (
    <Dialog open onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Coins size={18} className="text-amber-500" />
            <span>Suntik Koin Kustom (Bebas Invoice)</span>
          </DialogTitle>
        </DialogHeader>

        {!selectedUser ? (
          <UserSearchSelector onSelect={(u) => setSelectedUser(u)} />
        ) : (
          <div className="space-y-4">
            {/* User Info & Balance Banner */}
            <div className="rounded-lg border bg-muted/40 p-3 space-y-2">
              <div className="flex items-center justify-between">
                <div>
                  <span className="font-bold text-sm block">{selectedUser.name}</span>
                  <span className="text-muted-foreground text-[11px]">
                    {selectedUser.username ? `@${selectedUser.username} • ` : ""}
                    {selectedUser.email}
                  </span>
                </div>
                {!initialUser && (
                  <Button
                    size="sm"
                    variant="ghost"
                    className="h-7 text-xs text-muted-foreground hover:text-foreground"
                    onClick={() => setSelectedUser(null)}
                  >
                    Ganti User
                  </Button>
                )}
              </div>

              {/* Balance Calculator */}
              <div className="grid grid-cols-3 gap-2 text-center pt-2 border-t">
                <div className="p-2 rounded bg-background border">
                  <span className="text-[10px] text-muted-foreground uppercase block font-semibold">
                    Saldo Awal
                  </span>
                  <span className="font-mono font-extrabold text-sm">
                    {currentCoins.toLocaleString()}
                  </span>
                </div>
                <div className="p-2 rounded bg-background border">
                  <span className="text-[10px] text-muted-foreground uppercase block font-semibold">
                    Perubahan
                  </span>
                  <span
                    className={`font-mono font-extrabold text-sm ${
                      parsed > 0 ? "text-emerald-600" : parsed < 0 ? "text-destructive" : ""
                    }`}
                  >
                    {isValid ? (parsed > 0 ? `+${parsed.toLocaleString()}` : parsed.toLocaleString()) : "0"}
                  </span>
                </div>
                <div className="p-2 rounded bg-background border border-amber-500/30 bg-amber-500/5">
                  <span className="text-[10px] text-amber-600 uppercase block font-semibold">
                    Estimasi Akhir
                  </span>
                  <span className="font-mono font-black text-sm text-amber-600">
                    {newCoinsEst.toLocaleString()}
                  </span>
                </div>
              </div>
            </div>

            {/* Amount Input & Quick Chips */}
            <div className="space-y-2">
              <Label className="text-xs font-semibold">Jumlah Koin yang Disuntikkan:</Label>
              <Input
                type="number"
                placeholder="Contoh: 500 (positif = tambah, negatif = potong)"
                value={amount}
                onChange={(e) => setAmount(e.target.value)}
                className="font-mono text-sm h-10"
                autoFocus
              />
              <div className="flex flex-wrap gap-1.5 pt-1">
                {COIN_CHIPS.map((chip) => (
                  <Button
                    key={chip.val}
                    type="button"
                    variant="outline"
                    size="sm"
                    className="h-6 px-2 text-[11px] font-mono"
                    onClick={() => setAmount(String(chip.val))}
                  >
                    {chip.label}
                  </Button>
                ))}
              </div>
            </div>

            {/* Reason Input & Suggested Chips */}
            <div className="space-y-2">
              <Label className="text-xs font-semibold">Alasan / Catatan Penyesuaian:</Label>
              <Input
                placeholder="Contoh: Hadiah Event, Apresiasi Kreator..."
                value={reason}
                onChange={(e) => setReason(e.target.value)}
                className="text-xs h-9"
              />
              <div className="flex flex-wrap gap-1">
                {REASON_SUGGESTIONS.map((sug) => (
                  <button
                    key={sug}
                    type="button"
                    onClick={() => setReason(sug)}
                    className="text-[10px] rounded px-2 py-0.5 bg-muted hover:bg-muted/80 text-muted-foreground hover:text-foreground transition border"
                  >
                    {sug}
                  </button>
                ))}
              </div>
            </div>

            {/* Free Invoice Alert */}
            <div className="p-2.5 rounded-lg bg-emerald-500/10 border border-emerald-500/20 text-[11px] text-emerald-800 dark:text-emerald-300">
              ⚡ <strong>Tanpa Invoice & Tanpa Alur Checkout.</strong> Saldo koin akan langsung masuk ke akun user secara realtime dan tercatat di riwayat mutasi dompet.
            </div>

            {/* Riwayat Mutasi User Terpilih */}
            <div className="space-y-1.5 pt-1">
              <p className="text-[11px] font-semibold text-muted-foreground uppercase tracking-wider">
                Mutasi Terakhir Akun Ini:
              </p>
              <div className="max-h-36 overflow-y-auto space-y-1">
                {historyQ.isLoading ? (
                  Array.from({ length: 3 }).map((_, i) => <Skeleton key={i} className="h-7 w-full" />)
                ) : (historyQ.data?.data ?? []).length === 0 ? (
                  <p className="text-xs text-muted-foreground text-center py-2">Belum ada riwayat transaksi.</p>
                ) : (
                  (historyQ.data?.data ?? []).map((tx) => (
                    <div
                      key={tx.id}
                      className="flex items-center justify-between text-xs rounded bg-muted/40 px-2 py-1"
                    >
                      <div className="min-w-0 pr-2">
                        <p className="font-medium text-[11px] truncate">{tx.notes || tx.type}</p>
                        <p className="text-[10px] text-muted-foreground">
                          {new Date(tx.created_at).toLocaleDateString("id-ID")}
                        </p>
                      </div>
                      <span
                        className={`font-mono font-bold text-xs shrink-0 ${
                          tx.coins >= 0 ? "text-emerald-600" : "text-destructive"
                        }`}
                      >
                        {tx.coins >= 0 ? "+" : ""}
                        {tx.coins} Koin
                      </span>
                    </div>
                  ))
                )}
              </div>
            </div>

            <DialogFooter className="flex items-center justify-end gap-2 border-t pt-3">
              <Button variant="ghost" size="sm" onClick={onClose}>
                Batal
              </Button>
              <Button
                size="sm"
                className="bg-amber-500 hover:bg-amber-600 text-white font-bold"
                onClick={() => setConfirming(true)}
                disabled={adjustMut.isPending || !isValid}
              >
                <Coins size={14} className="mr-1.5" />
                {adjustMut.isPending
                  ? "Menyuntikkan..."
                  : parsed > 0
                  ? `Suntikkan +${parsed.toLocaleString()} Koin`
                  : parsed < 0
                  ? `Potong ${Math.abs(parsed).toLocaleString()} Koin`
                  : "Suntikkan Koin"}
              </Button>
            </DialogFooter>
          </div>
        )}
      </DialogContent>

      <ConfirmDialog
        open={confirming}
        onOpenChange={(o) => {
          if (!o && !adjustMut.isPending) setConfirming(false);
        }}
        title={parsed >= 0 ? "Suntikkan Koin Sekarang?" : "Potong Koin Pengguna?"}
        description={
          parsed >= 0
            ? `Tambahkan +${parsed.toLocaleString()} koin secara manual ke ${selectedUser?.name} (Saldo saat ini: ${currentCoins.toLocaleString()} Koin). Catatan: "${reason || "Suntik Koin Manual Admin"}". Tidak memerlukan invoice.`
            : `Potong ${Math.abs(parsed).toLocaleString()} koin dari akun ${selectedUser?.name}. Catatan: "${reason || "Pengurangan Koin Manual Admin"}".`
        }
        confirmLabel={parsed >= 0 ? "Ya, Suntikkan Koin" : "Ya, Potong Koin"}
        destructive={parsed < 0}
        isPending={adjustMut.isPending}
        onConfirm={() => adjustMut.mutate()}
      />
    </Dialog>
  );
}

export default function UsersPage() {
  const qc = useQueryClient();
  const [search, setSearch] = useState("");
  const [role, setRole] = useState("all");
  const [proFilter, setProFilter] = useState("all");
  const [page, setPage] = useState(1);

  // Modal states
  const [coinUser, setCoinUser] = useState<User | null>(null);
  const [proUser, setProUser] = useState<User | null>(null);
  const [showGlobalCoinModal, setShowGlobalCoinModal] = useState(false);
  const [showGlobalProModal, setShowGlobalProModal] = useState(false);

  const [pendingStatusId, setPendingStatusId] = useState<number | null>(null);
  const [confirmStatus, setConfirmStatus] = useState<{ user: User; status: "banned" | "active" } | null>(null);
  const [pendingDeleteId, setPendingDeleteId] = useState<number | null>(null);
  const [confirmDeleteUser, setConfirmDeleteUser] = useState<User | null>(null);

  const debouncedSearch = useDebouncedValue(search);

  const { data, isLoading } = useQuery<{ data: User[]; meta: PageMeta }>({
    queryKey: ["admin-users", debouncedSearch, role, proFilter, page],
    queryFn: async () => {
      const params = new URLSearchParams({ page: String(page), per_page: "20" });
      if (debouncedSearch) params.set("search", debouncedSearch);
      if (role !== "all") params.set("role", role);
      if (proFilter !== "all") params.set("pro", proFilter);
      const { data } = await api.get(`/admin/users?${params}`);
      return data;
    },
  });

  const statusMut = useMutation({
    mutationFn: ({ id, ...restriction }: { id: number } & UserRestriction) => {
      setPendingStatusId(id);
      return api.post(`/admin/users/${id}/status`, restriction);
    },
    onSuccess: (_, { id, ...restriction }) => {
      toast.success("Status pengguna diperbarui");
      for (const key of ["admin-users", "admin-search-users-modal"]) {
        qc.setQueriesData<{ data: User[] }>({ queryKey: [key] }, (old) => old ? {
          ...old, data: old.data.map((user) => user.id === id ? { ...user, ...restriction, banned_until: restriction.banned_until ?? null } : user),
        } : old);
      }
      qc.invalidateQueries({ queryKey: ["admin-users"] });
      qc.invalidateQueries({ queryKey: ["admin-overview"] });
      qc.invalidateQueries({ queryKey: ["admin-content"] });
      setPendingStatusId(null);
      setConfirmStatus(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal memperbarui status"));
      setPendingStatusId(null);
    },
  });

  const deleteMut = useMutation({
    mutationFn: ({ id, confirmation, reason }: { id: number } & ConfirmDeletePayload) => {
      setPendingDeleteId(id);
      return api.delete(`/admin/users/${id}`, {
        data: { confirmation, reason },
      });
    },
    onSuccess: (_, { id }) => {
      toast.success("Pengguna dan seluruh datanya berhasil dihapus permanen");
      for (const key of ["admin-users", "admin-search-users-modal"]) {
        qc.setQueriesData<{ data: User[] }>({ queryKey: [key] }, (old) =>
          old ? { ...old, data: old.data.filter((user) => user.id !== id) } : old
        );
      }
      qc.invalidateQueries({ queryKey: ["admin-users"] });
      qc.invalidateQueries({ queryKey: ["admin-overview"] });
      qc.invalidateQueries({ queryKey: ["admin-content"] });
      qc.invalidateQueries({ queryKey: ["admin-reports"] });
      qc.invalidateQueries({ queryKey: ["admin-finance"] });
      qc.invalidateQueries({ queryKey: ["admin-audit"] });
      setPendingDeleteId(null);
      setConfirmDeleteUser(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal menghapus pengguna"));
      setPendingDeleteId(null);
    },
  });

  const users = data?.data ?? [];
  const meta = data?.meta;

  return (
    <div className="space-y-5">
      {/* Page Header with Direct Action Buttons */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4 pb-2 border-b">
        <div>
          <h1 className="text-2xl font-bold tracking-tight flex items-center gap-2">
            <Users className="w-6 h-6 text-primary" />
            <span>Manajemen Pengguna & Injeksi Akun</span>
          </h1>
          <p className="text-xs text-muted-foreground mt-1">
            Kelola data pembaca & author, suntik koin kustom, dan atur durasi Author Pro bebas tanpa invoice.
          </p>
        </div>

        <div className="flex items-center gap-2.5 flex-wrap">
          <Button
            onClick={() => setShowGlobalCoinModal(true)}
            className="gap-2 bg-amber-500 hover:bg-amber-600 text-white font-bold text-xs h-9 shadow-sm"
          >
            <Coins size={15} />
            <span>+ Suntik Koin Kustom</span>
          </Button>

          <Button
            onClick={() => setShowGlobalProModal(true)}
            className="gap-2 bg-primary hover:bg-primary/90 text-primary-foreground font-bold text-xs h-9 shadow-sm"
          >
            <Sparkles size={15} />
            <span>+ Beri Author Pro Kustom</span>
          </Button>
        </div>
      </div>

      {/* Filters */}
      <div className="flex flex-wrap gap-3">
        <div className="relative flex-1 min-w-48">
          <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground" />
          <Input
            placeholder="Cari nama, email, atau @username..."
            className="pl-8 text-xs"
            value={search}
            onChange={(e) => {
              setSearch(e.target.value);
              setPage(1);
            }}
          />
        </div>
        <Select
          value={role}
          onValueChange={(v) => {
            if (v) {
              setRole(v);
              setPage(1);
            }
          }}
        >
          <SelectTrigger className="w-36 text-xs">
            <SelectValue placeholder="Role" />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="all">Semua Role</SelectItem>
            <SelectItem value="reader">Reader</SelectItem>
            <SelectItem value="author">Author</SelectItem>
            <SelectItem value="admin">Admin</SelectItem>
          </SelectContent>
        </Select>
        <Select
          value={proFilter}
          onValueChange={(v) => {
            if (v) {
              setProFilter(v);
              setPage(1);
            }
          }}
        >
          <SelectTrigger className="w-44 text-xs">
            <SelectValue placeholder="Author Pro" />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="all">Semua Status Pro</SelectItem>
            <SelectItem value="active">Author Pro Aktif</SelectItem>
            <SelectItem value="free">Free Tier</SelectItem>
          </SelectContent>
        </Select>
      </div>

      <Card>
        <CardHeader className="pb-2">
          <CardTitle className="text-sm text-muted-foreground">
            {meta ? `${meta.total} pengguna terdaftar` : "Memuat data..."}
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          {isLoading ? (
            <div className="space-y-2 p-4">
              {Array.from({ length: 8 }).map((_, i) => (
                <Skeleton key={i} className="h-10 w-full" />
              ))}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-sm">
                <thead>
                  <tr className="border-b bg-muted/50 text-left text-xs text-muted-foreground">
                    <th className="px-4 py-2.5">Pengguna</th>
                    <th className="px-4 py-2.5">Role</th>
                    <th className="px-4 py-2.5">Author Pro</th>
                    <th className="px-4 py-2.5">Saldo Koin</th>
                    <th className="px-4 py-2.5">Level</th>
                    <th className="px-4 py-2.5">Status</th>
                    <th className="px-4 py-2.5">Terdaftar</th>
                    <th className="px-4 py-2.5 text-right">Aksi Cepat</th>
                  </tr>
                </thead>
                <tbody>
                  {users.map((u) => (
                    <tr key={u.id} className="border-b last:border-0 hover:bg-muted/30 transition">
                      <td className="px-4 py-3">
                        <p className="font-bold">{u.name}</p>
                        <p className="text-xs text-muted-foreground">
                          {u.username ? (
                            <span className="text-primary font-medium mr-1.5">@{u.username}</span>
                          ) : null}
                          {u.email}
                        </p>
                      </td>
                      <td className="px-4 py-3">
                        <Badge variant="outline" className="capitalize text-xs">
                          {u.role}
                        </Badge>
                      </td>
                      <td className="px-4 py-3">
                        {u.is_author_pro ? (
                          <div>
                            <Badge className="bg-amber-500/15 text-amber-600 border-amber-500/30 gap-1 text-xs">
                              <Sparkles size={11} /> Author Pro
                            </Badge>
                            {u.author_pro_until && (
                              <p className="text-[11px] text-muted-foreground mt-0.5">
                                s/d {new Date(u.author_pro_until).toLocaleDateString("id-ID")}
                              </p>
                            )}
                          </div>
                        ) : (
                          <span className="text-xs text-muted-foreground">Free Tier</span>
                        )}
                      </td>
                      <td className="px-4 py-3 font-mono font-bold text-amber-600">
                        {u.coins.toLocaleString()}
                      </td>
                      <td className="px-4 py-3 font-semibold">Lv. {u.level}</td>
                      <td className="px-4 py-3">
                        <Badge variant={u.status === "active" ? "default" : "destructive"} className="text-xs">
                          {u.account_erased_at ? "Akun dihapus" : restrictionLabel(u)}
                        </Badge>
                        {u.status === "suspended" && u.banned_until && (
                          <p className="mt-1 text-[11px] text-muted-foreground">Hingga {new Date(u.banned_until).toLocaleString("id-ID")}</p>
                        )}
                      </td>
                      <td className="px-4 py-3 text-muted-foreground text-xs">
                        {new Date(u.created_at).toLocaleDateString("id-ID")}
                      </td>
                      <td className="px-4 py-3 text-right">
                        <div className="flex items-center justify-end gap-1.5">
                          <Button
                            size="sm"
                            variant="outline"
                            className="gap-1 text-xs h-8 border-amber-500/30 text-amber-600 hover:bg-amber-500/10"
                            onClick={() => setCoinUser(u)}
                            title="Suntik Koin Kustom"
                          >
                            <Coins size={12} />
                            <span>Koin</span>
                          </Button>

                          <Button
                            size="sm"
                            variant="outline"
                            className="gap-1 text-xs h-8 text-primary border-primary/30 hover:bg-primary/10"
                            onClick={() => setProUser(u)}
                            title="Beri Akses Author Pro"
                          >
                            <Sparkles size={12} />
                            <span>Pro</span>
                          </Button>

                          {u.account_erased_at ? null : u.status === "active" ? (
                            <Button
                              size="sm"
                              variant="outline"
                              className="gap-1 text-xs h-8 text-destructive hover:bg-destructive/10 hover:text-destructive"
                              onClick={() => setConfirmStatus({ user: u, status: "banned" })}
                              disabled={pendingStatusId === u.id}
                            >
                              <ShieldOff size={12} />
                              <span>Ban</span>
                            </Button>
                          ) : (
                            <Button
                              size="sm"
                              variant="outline"
                              className="gap-1 text-xs h-8"
                              onClick={() => setConfirmStatus({ user: u, status: "active" })}
                              disabled={pendingStatusId === u.id}
                            >
                              <ShieldCheck size={12} />
                              <span>Pulihkan</span>
                            </Button>
                          )}

                          {u.role !== "admin" && (
                            <Button
                              size="sm"
                              variant="ghost"
                              className="gap-1 text-xs h-8 px-2 text-destructive hover:bg-destructive/10 hover:text-destructive"
                              onClick={() => setConfirmDeleteUser(u)}
                              disabled={pendingStatusId === u.id || pendingDeleteId === u.id}
                              title="Hapus permanen akun dan seluruh karyanya"
                            >
                              <Trash2 size={12} />
                              <span>Hapus</span>
                            </Button>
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

      {/* Pagination */}
      {meta && meta.last_page > 1 && (
        <div className="flex items-center justify-between text-sm pt-2">
          <span className="text-xs text-muted-foreground">
            Halaman {meta.page} dari {meta.last_page} ({meta.total} total)
          </span>
          <div className="flex gap-2">
            <Button
              size="sm"
              variant="outline"
              onClick={() => setPage((p) => p - 1)}
              disabled={page === 1}
              className="text-xs"
            >
              Sebelumnya
            </Button>
            <Button
              size="sm"
              variant="outline"
              onClick={() => setPage((p) => p + 1)}
              disabled={page === meta.last_page}
              className="text-xs"
            >
              Selanjutnya
            </Button>
          </div>
        </div>
      )}

      {/* Row-Specific Modals */}
      {coinUser && <CoinDialog initialUser={coinUser} onClose={() => setCoinUser(null)} />}
      {proUser && <AuthorProDialog initialUser={proUser} onClose={() => setProUser(null)} />}

      {/* Global Modals (From Header Buttons) */}
      {showGlobalCoinModal && (
        <CoinDialog onClose={() => setShowGlobalCoinModal(false)} />
      )}
      {showGlobalProModal && (
        <AuthorProDialog onClose={() => setShowGlobalProModal(false)} />
      )}

      {confirmStatus?.status === "banned" && <UserBanDialog
        key={confirmStatus.user.id}
        user={confirmStatus.user}
        isPending={statusMut.isPending}
        onClose={() => setConfirmStatus(null)}
        onConfirm={(restriction) => statusMut.mutateAsync({ id: confirmStatus.user.id, ...restriction })}
      />}
      <ConfirmDialog
        open={confirmStatus?.status === "active"}
        onOpenChange={(o) => {
          if (!o && !statusMut.isPending) setConfirmStatus(null);
        }}
        title="Pulihkan Akses Pengguna?"
        description={
          `${confirmStatus?.user.name} (${confirmStatus?.user.email}) dapat masuk kembali dan karya yang memenuhi syarat publik dapat dibaca lagi. Konten yang diturunkan melalui moderasi tidak otomatis diterbitkan ulang.`
        }
        confirmLabel="Ya, Pulihkan"
        isPending={statusMut.isPending}
        onConfirm={() => {
          if (!confirmStatus) return;
          statusMut.mutate({ id: confirmStatus.user.id, status: confirmStatus.status });
        }}
      />
      {confirmDeleteUser && (
        <ConfirmDeleteDialog
          key={`delete-user-${confirmDeleteUser.id}`}
          title="Hapus Pengguna Permanen?"
          targetLabel={`${confirmDeleteUser.name} (${confirmDeleteUser.email})`}
          consequences={[
            "Akun login, sesi refresh token, profil reader/author, serta statistik XP & badge.",
            "Seluruh karya yang dibuat (series, episode, halaman, panel/script AU) beserta media R2.",
            "Riwayat transaksi koin, top-up, penarikan, unlock episode, komentar, like, dan bookmark.",
          ]}
          confirmLabel="Ya, Hapus Permanen"
          isPending={deleteMut.isPending}
          onClose={() => {
            if (!deleteMut.isPending) setConfirmDeleteUser(null);
          }}
          onConfirm={(payload) => deleteMut.mutateAsync({ id: confirmDeleteUser.id, ...payload })}
        />
      )}
    </div>
  );
}
