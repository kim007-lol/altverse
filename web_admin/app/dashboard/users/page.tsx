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
import { apiErrorMessage } from "@/lib/utils";
import { useDebouncedValue } from "@/lib/use-debounced-value";
import { Search, ShieldOff, ShieldCheck, Coins, Sparkles } from "lucide-react";

interface User {
  id: number;
  name: string;
  email: string;
  role: string;
  avatar_url: string | null;
  coins: number;
  level: number;
  author_pro_until: string | null;
  is_author_pro: boolean;
  status: "active" | "banned";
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

const AUTHOR_PRO_PRESETS = [
  { days: 30, label: "30 Hari (Paket Bulanan)", priceLabel: "Rp 29.000" },
  { days: 90, label: "90 Hari (Paket Musiman)", priceLabel: "Rp 75.000" },
  { days: 365, label: "365 Hari (Paket Tahunan)", priceLabel: "Rp 249.000" },
  { days: 36500, label: "LIFETIME • Sekali Bayar Selamanya", priceLabel: "Rp 499.000" },
];

function formatProRemaining(untilIso: string | null): string {
  if (!untilIso) return "Tidak aktif";
  const until = new Date(untilIso);
  const diffMs = until.getTime() - Date.now();
  if (diffMs <= 0) return `Berakhir ${until.toLocaleDateString("id-ID")}`;
  const days = Math.ceil(diffMs / (1000 * 60 * 60 * 24));
  if (days >= 3650) return "LIFETIME (Aktif Selamanya)";
  return `${days} hari tersisa (s/d ${until.toLocaleDateString("id-ID")})`;
}

function AuthorProDialog({ user, onClose }: { user: User; onClose: () => void }) {
  const qc = useQueryClient();
  const [daysInput, setDaysInput] = useState("30");

  const proMut = useMutation({
    mutationFn: (days: number) =>
      api.post(`/admin/users/${user.id}/author-pro`, { days }),
    onSuccess: (_, days) => {
      toast.success(
        days > 0
          ? `Author Pro diaktifkan ${days} hari untuk ${user.name}`
          : `Status Author Pro ${user.name} dinonaktifkan`
      );
      qc.invalidateQueries({ queryKey: ["admin-users"] });
      onClose();
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Gagal memperbarui Author Pro"));
    },
  });

  const parsedDays = parseInt(daysInput, 10);
  const isValidCustom = !isNaN(parsedDays) && parsedDays > 0 && parsedDays <= 36500;

  return (
    <Dialog open onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Sparkles size={16} className="text-amber-500" />
            Author Pro - {user.name}
          </DialogTitle>
        </DialogHeader>

        <div className="rounded-lg border bg-muted/40 p-3 text-xs space-y-1">
          <div className="flex items-center justify-between">
            <span className="text-muted-foreground">Status Saat Ini</span>
            {user.is_author_pro ? (
              <Badge className="bg-amber-500/15 text-amber-600 border-amber-500/30">
                Author Pro Aktif
              </Badge>
            ) : (
              <Badge variant="outline">Free Tier</Badge>
            )}
          </div>
          <div className="flex items-center justify-between">
            <span className="text-muted-foreground">Masa Berlaku</span>
            <span className="font-medium">{formatProRemaining(user.author_pro_until)}</span>
          </div>
        </div>

        <div className="space-y-2">
          <p className="text-xs font-semibold text-muted-foreground uppercase tracking-wide">
            Paket QRIS (Konfirmasi WA 085755334065)
          </p>
          <div className="grid gap-2">
            {AUTHOR_PRO_PRESETS.map((preset) => (
              <Button
                key={preset.days}
                variant="outline"
                className="justify-between h-auto py-2.5 px-3"
                disabled={proMut.isPending}
                onClick={() => proMut.mutate(preset.days)}
              >
                <span className="font-medium text-xs">{preset.label}</span>
                <Badge variant="secondary" className="font-mono text-xs">
                  {preset.priceLabel}
                </Badge>
              </Button>
            ))}
          </div>
        </div>

        <div className="space-y-2 border-t pt-3">
          <Label className="text-xs">Durasi Kustom (Hari)</Label>
          <div className="flex gap-2">
            <Input
              type="number"
              min={1}
              max={36500}
              value={daysInput}
              onChange={(e) => setDaysInput(e.target.value)}
              placeholder="Contoh: 30 atau 36500 (Lifetime)"
            />
            <Button
              disabled={proMut.isPending || !isValidCustom}
              onClick={() => proMut.mutate(parsedDays)}
            >
              Aktifkan {isValidCustom ? `${parsedDays}h` : ""}
            </Button>
          </div>
        </div>

        <DialogFooter className="flex items-center justify-between sm:justify-between border-t pt-3">
          {user.is_author_pro ? (
            <Button
              variant="destructive"
              size="sm"
              disabled={proMut.isPending}
              onClick={() => proMut.mutate(0)}
            >
              Cabut Status Pro
            </Button>
          ) : (
            <span />
          )}
          <Button variant="ghost" size="sm" onClick={onClose}>
            Tutup
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function CoinDialog({ user, onClose }: { user: User; onClose: () => void }) {
  const qc = useQueryClient();
  const [amount, setAmount] = useState("");
  const [reason, setReason] = useState("");
  const [confirming, setConfirming] = useState(false);

  const historyQ = useQuery<{ data: CoinTx[] }>({
    queryKey: ["user-coins-history", user.id],
    queryFn: async () => {
      const { data } = await api.get(`/admin/users/${user.id}/coins/history`);
      return data.data;
    },
  });

  const adjustMut = useMutation({
    mutationFn: () =>
      api.post(`/admin/users/${user.id}/coins`, {
        amount: parseInt(amount, 10),
        reason,
      }),
    onSuccess: () => {
      toast.success(`Coins adjusted for ${user.name}`);
      qc.invalidateQueries({ queryKey: ["admin-users"] });
      qc.invalidateQueries({ queryKey: ["user-coins-history", user.id] });
      setAmount("");
      setReason("");
      setConfirming(false);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Failed to adjust coins"));
      setConfirming(false);
    },
  });

  const parsed = parseInt(amount, 10);
  const isValid = !isNaN(parsed) && parsed !== 0 && reason.trim().length > 0;

  return (
    <Dialog open onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle>Coin Management - {user.name}</DialogTitle>
        </DialogHeader>

        <div className="text-center py-2">
          <p className="text-3xl font-bold font-mono">{user.coins.toLocaleString()}</p>
          <p className="text-xs text-muted-foreground mt-0.5">current balance</p>
        </div>

        {/* Adjust form */}
        <div className="space-y-3 border rounded-lg p-3">
          <p className="text-xs font-semibold text-muted-foreground uppercase tracking-wide">Adjust Coins</p>
          <div className="space-y-1">
            <Label className="text-xs">Amount (positive = add, negative = deduct)</Label>
            <Input
              type="number"
              placeholder="e.g. 100 or -50"
              value={amount}
              onChange={(e) => setAmount(e.target.value)}
            />
          </div>
          <div className="space-y-1">
            <Label className="text-xs">Reason</Label>
            <Input
              placeholder="Reason for adjustment..."
              value={reason}
              onChange={(e) => setReason(e.target.value)}
            />
          </div>
          <Button
            className="w-full gap-2"
            onClick={() => setConfirming(true)}
            disabled={adjustMut.isPending || !isValid}
          >
            <Coins size={14} />
            {adjustMut.isPending
              ? "Adjusting..."
              : parsed > 0
              ? `Add ${parsed} coins`
              : parsed < 0
              ? `Deduct ${Math.abs(parsed)} coins`
              : "Adjust"}
          </Button>
        </div>

        {/* History */}
        <div className="space-y-2">
          <p className="text-xs font-semibold text-muted-foreground uppercase tracking-wide">Recent Transactions</p>
          <div className="max-h-52 overflow-y-auto space-y-1">
            {historyQ.isLoading ? (
              Array.from({ length: 5 }).map((_, i) => <Skeleton key={i} className="h-8 w-full" />)
            ) : (historyQ.data?.data ?? []).length === 0 ? (
              <p className="text-sm text-muted-foreground text-center py-2">No transactions yet.</p>
            ) : (
              (historyQ.data?.data ?? []).map((tx) => (
                <div key={tx.id} className="flex items-center justify-between text-xs rounded bg-muted/40 px-2.5 py-1.5">
                  <div>
                    <p className="font-medium text-sm">{tx.notes || tx.type}</p>
                    <p className="text-muted-foreground">{new Date(tx.created_at).toLocaleString()}</p>
                  </div>
                  <span className={`font-mono font-bold ${tx.coins >= 0 ? "text-green-600" : "text-destructive"}`}>
                    {tx.coins >= 0 ? "+" : ""}
                    {tx.coins}
                  </span>
                </div>
              ))
            )}
          </div>
        </div>

        <DialogFooter>
          <Button variant="ghost" onClick={onClose}>Close</Button>
        </DialogFooter>
      </DialogContent>

      <ConfirmDialog
        open={confirming}
        onOpenChange={(o) => {
          if (!o && !adjustMut.isPending) setConfirming(false);
        }}
        title={parsed >= 0 ? "Add coins?" : "Deduct coins?"}
        description={
          parsed >= 0
            ? `Add ${parsed.toLocaleString()} coins to ${user.name} (current balance ${user.coins.toLocaleString()}). Reason: "${reason}".`
            : `Deduct ${Math.abs(parsed).toLocaleString()} coins from ${user.name} (current balance ${user.coins.toLocaleString()}). Reason: "${reason}".`
        }
        confirmLabel={parsed >= 0 ? "Yes, add coins" : "Yes, deduct coins"}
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
  const [coinUser, setCoinUser] = useState<User | null>(null);
  const [proUser, setProUser] = useState<User | null>(null);
  const [pendingStatusId, setPendingStatusId] = useState<number | null>(null);
  const [confirmStatus, setConfirmStatus] = useState<{ user: User; status: "banned" | "active" } | null>(null);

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
    mutationFn: ({ id, status }: { id: number; status: string }) => {
      setPendingStatusId(id);
      return api.post(`/admin/users/${id}/status`, { status });
    },
    onSuccess: () => {
      toast.success("User status updated");
      qc.invalidateQueries({ queryKey: ["admin-users"] });
      setPendingStatusId(null);
      setConfirmStatus(null);
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Failed to update status"));
      setPendingStatusId(null);
      setConfirmStatus(null);
    },
  });

  const users = data?.data ?? [];
  const meta = data?.meta;

  return (
    <div className="space-y-4">
      <h1 className="text-2xl font-bold">User Management</h1>

      {/* Filters */}
      <div className="flex flex-wrap gap-3">
        <div className="relative flex-1 min-w-48">
          <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground" />
          <Input
            placeholder="Search name or email..."
            className="pl-8"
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
          <SelectTrigger className="w-36">
            <SelectValue placeholder="Role" />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="all">All Roles</SelectItem>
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
          <SelectTrigger className="w-44">
            <SelectValue placeholder="Author Pro" />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="all">All Subscriptions</SelectItem>
            <SelectItem value="active">Author Pro Active</SelectItem>
            <SelectItem value="free">Free Tier</SelectItem>
          </SelectContent>
        </Select>
      </div>

      <Card>
        <CardHeader className="pb-2">
          <CardTitle className="text-sm text-muted-foreground">
            {meta ? `${meta.total} users total` : "Loading..."}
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
                    <th className="px-4 py-2.5">User</th>
                    <th className="px-4 py-2.5">Role</th>
                    <th className="px-4 py-2.5">Author Pro</th>
                    <th className="px-4 py-2.5">Coins</th>
                    <th className="px-4 py-2.5">Level</th>
                    <th className="px-4 py-2.5">Status</th>
                    <th className="px-4 py-2.5">Joined</th>
                    <th className="px-4 py-2.5">Actions</th>
                  </tr>
                </thead>
                <tbody>
                  {users.map((u) => (
                    <tr key={u.id} className="border-b last:border-0 hover:bg-muted/30">
                      <td className="px-4 py-3">
                        <p className="font-medium">{u.name}</p>
                        <p className="text-xs text-muted-foreground">{u.email}</p>
                      </td>
                      <td className="px-4 py-3">
                        <Badge variant="outline" className="capitalize">
                          {u.role}
                        </Badge>
                      </td>
                      <td className="px-4 py-3">
                        {u.is_author_pro ? (
                          <div>
                            <Badge className="bg-amber-500/15 text-amber-600 border-amber-500/30 gap-1">
                              <Sparkles size={11} /> Author Pro
                            </Badge>
                            {u.author_pro_until && (
                              <p className="text-[11px] text-muted-foreground mt-0.5">
                                s/d {new Date(u.author_pro_until).toLocaleDateString("id-ID")}
                              </p>
                            )}
                          </div>
                        ) : (
                          <span className="text-xs text-muted-foreground">Free</span>
                        )}
                      </td>
                      <td className="px-4 py-3 font-mono">{u.coins.toLocaleString()}</td>
                      <td className="px-4 py-3">{u.level}</td>
                      <td className="px-4 py-3">
                        <Badge variant={u.status === "active" ? "default" : "destructive"}>
                          {u.status}
                        </Badge>
                      </td>
                      <td className="px-4 py-3 text-muted-foreground">
                        {new Date(u.created_at).toLocaleDateString()}
                      </td>
                      <td className="px-4 py-3">
                        <div className="flex items-center gap-1.5">
                          <Button
                            size="sm"
                            variant="outline"
                            className="gap-1 text-xs"
                            onClick={() => setCoinUser(u)}
                          >
                            <Coins size={12} /> Coins
                          </Button>
                          <Button
                            size="sm"
                            variant="outline"
                            className="gap-1 text-xs text-amber-600 hover:bg-amber-500/10"
                            onClick={() => setProUser(u)}
                          >
                            <Sparkles size={12} /> Pro
                          </Button>
                          {u.status === "active" ? (
                            <Button
                              size="sm"
                              variant="outline"
                              className="gap-1 text-xs text-destructive hover:bg-destructive/10 hover:text-destructive"
                              onClick={() => setConfirmStatus({ user: u, status: "banned" })}
                              disabled={pendingStatusId === u.id}
                            >
                              <ShieldOff size={12} /> Ban
                            </Button>
                          ) : (
                            <Button
                              size="sm"
                              variant="outline"
                              className="gap-1 text-xs"
                              onClick={() => setConfirmStatus({ user: u, status: "active" })}
                              disabled={pendingStatusId === u.id}
                            >
                              <ShieldCheck size={12} /> Restore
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

      {coinUser && <CoinDialog user={coinUser} onClose={() => setCoinUser(null)} />}
      {proUser && <AuthorProDialog user={proUser} onClose={() => setProUser(null)} />}

      <ConfirmDialog
        open={!!confirmStatus}
        onOpenChange={(o) => {
          if (!o && !statusMut.isPending) setConfirmStatus(null);
        }}
        title={confirmStatus?.status === "banned" ? "Ban this user?" : "Restore this user?"}
        description={
          confirmStatus?.status === "banned"
            ? `${confirmStatus.user.name} (${confirmStatus.user.email}) will no longer be able to sign in or use the app until restored.`
            : `${confirmStatus?.user.name} (${confirmStatus?.user.email}) will regain access to the app.`
        }
        confirmLabel={confirmStatus?.status === "banned" ? "Yes, ban user" : "Yes, restore user"}
        destructive={confirmStatus?.status === "banned"}
        isPending={statusMut.isPending}
        onConfirm={() => {
          if (!confirmStatus) return;
          statusMut.mutate({ id: confirmStatus.user.id, status: confirmStatus.status });
        }}
      />
    </div>
  );
}
