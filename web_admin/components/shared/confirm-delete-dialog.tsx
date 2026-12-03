"use client";

import { useState, type FormEvent } from "react";
import { AlertTriangle } from "lucide-react";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { apiErrorMessage } from "@/lib/utils";

export interface ConfirmDeletePayload {
  confirmation: string;
  reason: string;
}

interface ConfirmDeleteDialogProps {
  title: string;
  targetLabel: string;
  consequences: string[];
  confirmLabel?: string;
  cancelLabel?: string;
  keyword?: string;
  showReason?: boolean;
  reasonPlaceholder?: string;
  isPending?: boolean;
  onClose: () => void;
  onConfirm: (payload: ConfirmDeletePayload) => Promise<unknown>;
}

export function ConfirmDeleteDialog({
  title,
  targetLabel,
  consequences,
  confirmLabel = "Hapus Permanen",
  cancelLabel = "Batal",
  keyword = "HAPUS",
  showReason = true,
  reasonPlaceholder = "Alasan penghapusan (opsional, dicatat di audit log)",
  isPending = false,
  onClose,
  onConfirm,
}: ConfirmDeleteDialogProps) {
  const [typed, setTyped] = useState("");
  const [reason, setReason] = useState("");
  const [error, setError] = useState("");

  const normalized = typed.trim().toUpperCase();
  const isConfirmed = normalized === keyword.toUpperCase() || normalized === "DELETE" || normalized === "HAPUS";

  async function handleSubmit(event: FormEvent) {
    event.preventDefault();
    if (isPending) return;
    if (!isConfirmed) {
      setError(`Ketik ${keyword} untuk mengonfirmasi penghapusan permanen.`);
      return;
    }
    setError("");
    try {
      await onConfirm({
        confirmation: normalized,
        reason: reason.trim(),
      });
    } catch (cause) {
      setError(apiErrorMessage(cause, "Gagal menghapus data. Silakan coba lagi."));
    }
  }

  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open && !isPending) onClose();
      }}
    >
      <DialogContent className="max-h-[calc(100dvh-2rem)] max-w-md overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2 text-destructive">
            <AlertTriangle className="h-5 w-5 shrink-0" />
            <span>{title}</span>
          </DialogTitle>
          <DialogDescription>
            Tindakan ini bersifat <strong>permanen dan tidak dapat dibatalkan</strong> untuk target{" "}
            <strong className="text-foreground">{targetLabel}</strong>.
          </DialogDescription>
        </DialogHeader>

        <form onSubmit={handleSubmit} className="space-y-4">
          {consequences.length > 0 && (
            <div className="rounded-lg border border-destructive/30 bg-destructive/5 p-3 text-xs space-y-1.5">
              <p className="font-semibold text-destructive">Data yang akan dihapus permanen:</p>
              <ul className="list-disc pl-4 space-y-1 text-muted-foreground">
                {consequences.map((item) => (
                  <li key={item}>{item}</li>
                ))}
              </ul>
            </div>
          )}

          {showReason && (
            <div className="space-y-1.5">
              <Label htmlFor="delete-reason" className="text-xs font-semibold">
                Catatan / Alasan Audit Log
              </Label>
              <Input
                id="delete-reason"
                value={reason}
                disabled={isPending}
                onChange={(e) => setReason(e.target.value)}
                placeholder={reasonPlaceholder}
                className="text-xs h-9"
              />
            </div>
          )}

          <div className="space-y-1.5">
            <Label htmlFor="delete-confirm-keyword" className="text-xs font-semibold">
              Ketik <span className="font-mono text-destructive">{keyword}</span> untuk melanjutkan
            </Label>
            <Input
              id="delete-confirm-keyword"
              value={typed}
              disabled={isPending}
              autoComplete="off"
              onChange={(e) => {
                setTyped(e.target.value);
                if (error) setError("");
              }}
              placeholder={keyword}
              className="font-mono text-sm h-9"
            />
          </div>

          {error && (
            <p role="alert" className="text-xs font-medium text-red-700 dark:text-red-400">
              {error}
            </p>
          )}

          <DialogFooter className="gap-2">
            <Button type="button" variant="ghost" disabled={isPending} onClick={onClose}>
              {cancelLabel}
            </Button>
            <Button
              type="submit"
              variant="destructive"
              className="bg-red-700 text-white hover:bg-red-800"
              disabled={isPending || !isConfirmed}
            >
              {isPending ? "Menghapus..." : confirmLabel}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
