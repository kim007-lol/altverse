"use client";

import React, { useState, useEffect, useRef } from "react";
import { X, Copy, Check, Upload, QrCode, Download, MessageCircle } from "lucide-react";
import { toast } from "sonner";
import { generateDynamicQris, formatRupiah, isUploadedProofUrl } from "@/lib/qris-helper";
import { useThemeStore } from "@/lib/theme-store";

interface QrisPaymentModalProps {
  isOpen: boolean;
  onClose: () => void;
  title: string;
  packageName: string;
  amountIdr: number;
  userName?: string;
  orderId?: string | number;
  initialProofUrl?: string | null;
  onUploadProof?: (file: File) => Promise<boolean>;
  isUploadingProof?: boolean;
  proofUploadMessage?: string;
}

export function QrisPaymentModal({
  isOpen, onClose, title, packageName, amountIdr, userName = "User",
  orderId, initialProofUrl, onUploadProof, isUploadingProof = false, proofUploadMessage,
}: QrisPaymentModalProps) {
  const tokens = useThemeStore((s) => s.tokens);
  const [copied, setCopied] = useState(false);
  const [proofFile, setProofFile] = useState<File | null>(null);
  const [proofPreviewUrl, setProofPreviewUrl] = useState<string | null>(null);
  const [proofSent, setProofSent] = useState(isUploadedProofUrl(initialProofUrl));
  const [proofError, setProofError] = useState("");
  const [isSubmittingProof, setIsSubmittingProof] = useState(false);
  const [isDownloadingQr, setIsDownloadingQr] = useState(false);
  const submittingProof = useRef(false);
  const fileInput = useRef<HTMLInputElement | null>(null);
  const busy = isUploadingProof || isSubmittingProof;
  const hasSubmittedProof = proofSent;
  const hasOrder = typeof orderId === "string" && orderId.trim().length > 0;
  const dynamicPayload = isOpen && hasOrder ? generateDynamicQris(amountIdr) : "";

  useEffect(() => {
    setProofSent(isUploadedProofUrl(initialProofUrl));
    setProofFile(null);
    setProofError("");
  }, [orderId, initialProofUrl]);

  useEffect(() => {
    if (!proofFile || typeof URL === "undefined" || typeof URL.createObjectURL !== "function") {
      setProofPreviewUrl(null);
      return;
    }
    const objectUrl = URL.createObjectURL(proofFile);
    setProofPreviewUrl(objectUrl);
    return () => URL.revokeObjectURL?.(objectUrl);
  }, [proofFile]);

  if (!isOpen || !hasOrder) return null;

  const handleSubmitProof = async () => {
    if (!proofFile || !onUploadProof || busy || submittingProof.current) return;
    submittingProof.current = true;
    setIsSubmittingProof(true);
    setProofError("");
    try {
      if (await onUploadProof(proofFile) === true) {
        setProofFile(null);
        setProofSent(true);
        if (fileInput.current) fileInput.current.value = "";
      } else {
        setProofError("Bukti belum terkirim. Coba kirim lagi.");
      }
    } catch {
      setProofError("Bukti gagal dikirim. Periksa koneksi lalu coba lagi.");
    } finally {
      submittingProof.current = false;
      setIsSubmittingProof(false);
    }
  };

  const handleCopyOrderId = async () => {
    try {
      await navigator.clipboard.writeText(String(orderId));
      setCopied(true);
      toast.success("Nomor pesanan disalin.");
    } catch {
      toast.error("Nomor pesanan belum bisa disalin.");
    }
  };

  const qrImageUrl = "https://api.qrserver.com/v1/create-qr-code/?size=260x260&margin=10&data=" +
    encodeURIComponent(dynamicPayload);
  const handleDownloadQr = async () => {
    if (isDownloadingQr) return;
    setIsDownloadingQr(true);
    try {
      const response = await fetch(qrImageUrl);
      if (!response.ok) throw new Error("qr_unavailable");
      const blobUrl = URL.createObjectURL(await response.blob());
      const anchor = document.createElement("a");
      anchor.href = blobUrl;
      anchor.download = "qris-altverse-" + String(orderId) + ".png";
      document.body.appendChild(anchor);
      anchor.click();
      anchor.remove();
      setTimeout(() => URL.revokeObjectURL(blobUrl), 1500);
      toast.success("QRIS berhasil diunduh.");
    } catch {
      toast.error("QRIS belum bisa diunduh. Coba lagi.");
    } finally {
      setIsDownloadingQr(false);
    }
  };

  const waMessage = [
    "Halo Admin Altverse, saya ingin mengonfirmasi pembayaran.",
    "Order: " + String(orderId),
    "Paket: " + packageName,
    "Nominal: Rp " + formatRupiah(amountIdr),
    "Akun: " + userName,
    "Bukti screenshot sudah saya unggah. Saya lampirkan foto yang sama di chat ini.",
  ].join("\n");
  const whatsappHref = "https://wa.me/6285755334065?text=" + encodeURIComponent(waMessage);
  const supportMailHref = "mailto:support@altverse.web.id?subject=" +
    encodeURIComponent("Bantuan pembayaran " + String(orderId));

  return (
    <dialog
      ref={(dialog) => { if (dialog && !dialog.open) dialog.showModal(); }}
      onCancel={(event) => {
        event.preventDefault();
        if (!busy && !submittingProof.current) onClose();
      }}
      aria-labelledby="qris-payment-title"
      style={{
        width: "calc(100% - 2rem)", backgroundColor: tokens.surface,
        color: tokens.textPrimary, borderColor: tokens.border,
      }}
      className="m-auto max-w-md rounded-2xl border p-0 shadow-xl backdrop:bg-black/60"
    >
      <div className="flex max-h-[calc(100dvh-2rem)] flex-col">
        <header className="flex shrink-0 items-center justify-between gap-3 border-b p-3 sm:p-4" style={{ borderColor: tokens.border }}>
          <div className="min-w-0 flex-1">
            <h2 id="qris-payment-title" className="text-balance font-display text-base font-extrabold">{title}</h2>
            <div className="mt-0.5 flex min-w-0 items-center gap-2 text-xs" style={{ color: tokens.textSecondary }}>
              <span className="truncate">{packageName}</span>
              <strong className="shrink-0 tabular-nums" style={{ color: tokens.textPrimary }} aria-label="Total pembayaran">Rp {formatRupiah(amountIdr)}</strong>
            </div>
          </div>
          <button type="button" aria-label="Tutup pembayaran" disabled={busy}
            onClick={() => { if (!busy && !submittingProof.current) onClose(); }}
            className="flex size-10 shrink-0 items-center justify-center rounded-lg border disabled:opacity-50"
            style={{ borderColor: tokens.border }}>
            <X className="size-4" />
          </button>
        </header>

        <div className="min-h-0 flex-1 space-y-3 overflow-y-auto p-3 sm:p-4" data-payment-scroll>
          <div className="flex items-center justify-between gap-2 rounded-xl border px-3 py-2" style={{ borderColor: tokens.border, backgroundColor: tokens.surfaceAlt }}>
            <div className="min-w-0">
              <p className="text-xs" style={{ color: tokens.textSecondary }}>Nomor pesanan</p>
              <p className="truncate font-mono text-xs font-bold">{orderId}</p>
            </div>
            <button type="button" onClick={handleCopyOrderId} className="flex min-h-10 items-center gap-1.5 px-2 text-xs font-bold" aria-label="Salin nomor pesanan">
              {copied ? <Check className="size-4" /> : <Copy className="size-4" />} {copied ? "Disalin" : "Salin"}
            </button>
          </div>

          <div className="flex flex-col items-center gap-2">
            <div className="rounded-xl border bg-white p-2" style={{ borderColor: tokens.border }}>
              <div className="mb-1 flex items-center justify-center gap-1.5 text-xs font-bold text-zinc-900">
                <QrCode className="size-4" /> QRIS
              </div>
              <img src={qrImageUrl} alt="QRIS pembayaran Altverse" className="size-44 object-contain sm:size-52" />
            </div>
            <p className="font-display text-xl font-extrabold tabular-nums" style={{ color: tokens.accent }}>Rp {formatRupiah(amountIdr)}</p>
            <button type="button" onClick={handleDownloadQr} disabled={isDownloadingQr}
              className="flex min-h-10 items-center justify-center gap-2 rounded-lg border px-4 text-xs font-bold disabled:opacity-50"
              style={{ borderColor: tokens.border }}>
              <Download className="size-4" /> {isDownloadingQr ? "Mengunduh..." : "Download QRIS"}
            </button>
          </div>

          <p className="text-pretty text-center text-xs leading-relaxed" style={{ color: tokens.textSecondary }}>
            Scan atau simpan QRIS, bayar sesuai nominal, lalu kirim screenshot bukti transfer.
          </p>

          {proofFile && (
            <div className="space-y-2 rounded-xl border p-3" style={{ borderColor: tokens.border }}>
              {proofPreviewUrl && <img src={proofPreviewUrl} alt="Preview bukti transfer" className="mx-auto max-h-28 rounded-lg object-contain" />}
              <div className="flex items-center gap-2 text-xs">
                <span className="min-w-0 flex-1 truncate">{proofFile.name}</span>
                <button type="button" disabled={busy} onClick={() => fileInput.current?.click()} className="min-h-10 shrink-0 px-2 font-bold disabled:opacity-50">Ganti foto</button>
              </div>
            </div>
          )}
          <a href={supportMailHref} className="block py-1 text-center text-xs underline" style={{ color: tokens.textSecondary }}>Bantuan pembayaran</a>
        </div>

        <footer className="shrink-0 space-y-2 border-t px-3 pt-3 sm:px-4"
          style={{ borderColor: tokens.border, backgroundColor: tokens.surface, paddingBottom: "max(0.75rem, env(safe-area-inset-bottom))" }}>
          <input ref={fileInput} type="file" accept="image/*" aria-label="Bukti transfer" className="hidden" disabled={busy}
            onChange={(event) => {
              if (!busy && !submittingProof.current && event.target.files?.[0]) {
                setProofFile(event.target.files[0]);
                setProofError("");
              }
            }} />
          {proofError && <p role="alert" className="text-pretty text-xs text-red-600">{proofUploadMessage || proofError}</p>}
          <p role="status" className="text-pretty text-xs leading-relaxed" style={{ color: tokens.textSecondary }}>
            {proofFile ? "Foto siap dikirim. Periksa kembali sebelum mengirim." : hasSubmittedProof ? "Bukti terkirim. Menunggu verifikasi." : "Sudah membayar? Kirim screenshot bukti transfer di sini."}
          </p>
          {proofSent && <p className="text-pretty text-xs leading-relaxed" style={{ color: tokens.textSecondary }}>Mengirim bukti baru akan mengganti bukti sebelumnya untuk pesanan ini.</p>}
          <button type="button" disabled={busy || !onUploadProof}
            onClick={() => { if (busy || submittingProof.current) return; if (proofFile) void handleSubmitProof(); else fileInput.current?.click(); }}
            className="pop-btn-primary flex min-h-11 w-full items-center justify-center gap-2 px-3 text-sm font-bold disabled:opacity-50">
            <Upload className="size-4" /> {busy ? "Mengunggah..." : proofSent ? proofFile ? "Kirim bukti pengganti" : "Ganti bukti transfer" : "Kirim bukti transfer"}
          </button>
          {hasSubmittedProof && !busy ? (
            <a href={whatsappHref} target="_blank" rel="noopener noreferrer"
              className="flex min-h-11 w-full items-center justify-center gap-2 rounded-xl border px-3 text-sm font-bold" style={{ borderColor: tokens.border }}>
              <MessageCircle className="size-4" /> Chat WhatsApp Admin
            </a>
          ) : (
            <button type="button" disabled aria-describedby="whatsapp-requirement"
              className="flex min-h-11 w-full items-center justify-center gap-2 rounded-xl border px-3 text-sm font-bold opacity-50" style={{ borderColor: tokens.border }}>
              <MessageCircle className="size-4" /> Chat WhatsApp Admin
            </button>
          )}
          <p id="whatsapp-requirement" className="text-pretty text-center text-xs" style={{ color: tokens.textSecondary }}>
            {hasSubmittedProof ? "Lampirkan screenshot yang sama saat menghubungi admin." : "WhatsApp aktif setelah bukti berhasil terkirim."}
          </p>
        </footer>
      </div>
    </dialog>
  );
}
