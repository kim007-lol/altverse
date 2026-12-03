"use client";

import { useRef, useState, type FormEvent } from "react";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { apiErrorMessage } from "@/lib/utils";
import { buildUserRestriction, type UserRestriction, type UserRestrictionMode } from "@/lib/user-restriction";

export function UserBanDialog({ user, isPending, onClose, onConfirm }: {
  user: { name: string; email: string };
  isPending: boolean;
  onClose(): void;
  onConfirm(restriction: UserRestriction): Promise<unknown>;
}) {
  const [mode, setMode] = useState<UserRestrictionMode>("week");
  const [until, setUntil] = useState("");
  const [error, setError] = useState("");
  const sending = useRef(false);

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (isPending || sending.current) return;
    setError("");
    let restriction: UserRestriction;
    try {
      restriction = buildUserRestriction(mode, until);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Periksa masa pemblokiran.");
      return;
    }
    sending.current = true;
    try {
      await onConfirm(restriction);
    } catch (cause) {
      setError(apiErrorMessage(cause, "Pemblokiran belum disimpan. Coba lagi."));
    } finally {
      sending.current = false;
    }
  }

  return <Dialog open onOpenChange={(open) => { if (!open && !isPending) onClose(); }}>
    <DialogContent className="max-h-[calc(100dvh-2rem)] max-w-md overflow-y-auto">
      <DialogHeader>
        <DialogTitle>Blokir pengguna</DialogTitle>
        <DialogDescription>{user.name} ({user.email}) tidak dapat masuk dan karyanya disembunyikan dari pembaca selama diblokir.</DialogDescription>
      </DialogHeader>
      <form onSubmit={submit} className="space-y-4">
        <div className="space-y-2">
          <Label htmlFor="ban-duration">Masa pemblokiran</Label>
          <select id="ban-duration" className="h-10 w-full rounded-lg border border-input bg-background px-3 text-sm" disabled={isPending}
            value={mode} onChange={(event) => { setMode(event.target.value as UserRestrictionMode); setError(""); }}>
            <option value="day">Sementara: 1 hari</option>
            <option value="week">Sementara: 7 hari</option>
            <option value="month">Sementara: 30 hari</option>
            <option value="custom">Sementara: pilih tanggal berakhir</option>
            <option value="permanent">Permanen: sampai dipulihkan Admin</option>
          </select>
        </div>
        {mode === "custom" && <div className="space-y-2">
          <Label htmlFor="ban-until">Tanggal dan waktu berakhir</Label>
          <Input id="ban-until" type="datetime-local" required value={until} disabled={isPending}
            aria-describedby="ban-timezone" onChange={(event) => { setUntil(event.target.value); setError(""); }} />
          <p id="ban-timezone" className="text-xs text-muted-foreground">Mengikuti zona waktu perangkatmu. Pilih waktu yang masih akan datang.</p>
        </div>}
        <p className="text-xs text-muted-foreground">Ban sementara berakhir otomatis. Karya yang sebelumnya diturunkan melalui tindakan moderasi tetap perlu ditinjau tersendiri.</p>
        {error && <p role="alert" className="text-sm text-red-700 dark:text-red-400">{error}</p>}
        <DialogFooter className="gap-2">
          <Button type="button" variant="ghost" disabled={isPending} onClick={onClose}>Batal</Button>
          <Button type="submit" variant="destructive" className="bg-red-700 text-white hover:bg-red-800" disabled={isPending}>{isPending ? "Menyimpan..." : mode === "permanent" ? "Blokir permanen" : "Blokir sementara"}</Button>
        </DialogFooter>
      </form>
    </DialogContent>
  </Dialog>;
}
