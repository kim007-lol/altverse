"use client";

import React, { useState, useEffect, useRef } from "react";
import { X, Copy, Check, Upload, QrCode, Download, MessageCircle } from "lucide-react";
import { toast } from "sonner";
import { generateDynamicQris, formatRupiah, isUploadedProofUrl, QRIS_MERCHANT_NAME, QRIS_NMID, paymentRemainingSeconds, formatPaymentCountdown } from "@/lib/qris-helper";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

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
  expiresAt?: string | null;
  serverTime?: string | null;
}

export function QrisPaymentModal({
  isOpen, onClose, title, packageName, amountIdr, userName = "User",
  orderId, initialProofUrl, onUploadProof, isUploadingProof = false, proofUploadMessage, expiresAt,
}: QrisPaymentModalProps) {
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr } = useTranslation();
  const [copied, setCopied] = useState(false);
  const [proofFile, setProofFile] = useState<File | null>(null);
  const [proofPreviewUrl, setProofPreviewUrl] = useState<string | null>(null);
  const [proofSent, setProofSent] = useState(isUploadedProofUrl(initialProofUrl));
  const [proofError, setProofError] = useState("");
  const [isSubmittingProof, setIsSubmittingProof] = useState(false);
  const [isDownloadingQr, setIsDownloadingQr] = useState(false);
  const submittingProof = useRef(false);
  const fileInput = useRef<HTMLInputElement | null>(null);
  const [now, setNow] = useState(() => Date.now());
  const remaining = paymentRemainingSeconds(expiresAt, now);
  const expired = remaining === 0;
  const busy = isUploadingProof || isSubmittingProof;
  const hasSubmittedProof = proofSent;
  const hasOrder = typeof orderId === "string" && orderId.trim().length > 0;
  const dynamicPayload = isOpen && hasOrder ? generateDynamicQris(amountIdr) : "";

  useEffect(() => {
    if (!isOpen) return;
    const update = () => setNow(Date.now());
    update();
    const timer = window.setInterval(update, 1000);
    window.addEventListener("focus", update);
    document.addEventListener("visibilitychange", update);
    return () => { window.clearInterval(timer); window.removeEventListener("focus", update); document.removeEventListener("visibilitychange", update); };
  }, [isOpen, orderId, expiresAt]);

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
        setProofError(t.qrisModal.proofNotSentError);
      }
    } catch {
      setProofError(t.qrisModal.proofSendFailedError);
    } finally {
      submittingProof.current = false;
      setIsSubmittingProof(false);
    }
  };

  const handleCopyOrderId = async () => {
    try {
      await navigator.clipboard.writeText(String(orderId));
      setCopied(true);
      toast.success(t.qrisModal.orderCopiedToast);
    } catch {
      toast.error(t.qrisModal.orderCopyFailedToast);
    }
  };

  const qrImageUrl = "https://api.qrserver.com/v1/create-qr-code/?size=260x260&margin=10&data=" +
    encodeURIComponent(dynamicPayload);
  const handleDownloadQr = async () => {
    if (isDownloadingQr || expired) return;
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
      toast.success(t.qrisModal.qrisDownloadedToast);
    } catch {
      toast.error(t.qrisModal.qrisDownloadFailedToast);
    } finally {
      setIsDownloadingQr(false);
    }
  };

  const waMessage = [
    t.qrisModal.waGreeting,
    t.qrisModal.waOrder + String(orderId),
    t.qrisModal.waPackage + packageName,
    t.qrisModal.waAmount + formatRupiah(amountIdr),
    t.qrisModal.waAccount + userName,
    t.qrisModal.waClosing,
  ].join("\n");
  const whatsappHref = "https://wa.me/6285755334065?text=" + encodeURIComponent(waMessage);
  const supportMailHref = "mailto:support@altverse.web.id?subject=" +
    encodeURIComponent(t.qrisModal.supportMailSubjectPrefix + String(orderId));

  return (
    <dialog
      ref={(dialog) => { if (dialog && !dialog.open) dialog.showModal(); }}
      onCancel={(event) => {
        if (event.target !== event.currentTarget) return;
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
              <strong className="shrink-0 tabular-nums" style={{ color: tokens.textPrimary }} aria-label={t.qrisModal.totalPaymentAria}>Rp {formatRupiah(amountIdr)}</strong>
            </div>
          </div>
          <button type="button" aria-label={t.qrisModal.closePaymentAria} disabled={busy}
            onClick={() => { if (!busy && !submittingProof.current) onClose(); }}
            className="flex size-10 shrink-0 items-center justify-center rounded-lg border disabled:opacity-50"
            style={{ borderColor: tokens.border }}>
            <X className="size-4" />
          </button>
        </header>

        <div className="min-h-0 flex-1 space-y-3 overflow-y-auto p-3 sm:p-4" data-payment-scroll>
          <div className="flex items-center justify-between gap-2 rounded-xl border px-3 py-2" style={{ borderColor: tokens.border, backgroundColor: tokens.surfaceAlt }}>
            <div className="min-w-0">
              <p className="text-xs" style={{ color: tokens.textSecondary }}>{t.qrisModal.orderNumberLabel}</p>
              <p className="truncate font-mono text-xs font-bold">{orderId}</p>
            </div>
            <button type="button" onClick={handleCopyOrderId} className="flex min-h-10 items-center gap-1.5 px-2 text-xs font-bold" aria-label={t.qrisModal.copyOrderAria}>
              {copied ? <Check className="size-4" /> : <Copy className="size-4" />} {copied ? t.qrisModal.copied : t.qrisModal.copy}
            </button>
          </div>

          <div className="flex flex-col items-center gap-2">
            {remaining !== null && <div role="timer" aria-label={t.qrisModal.remainingTimeAria} className="text-center text-sm font-bold tabular-nums">{expired ? t.qrisModal.paymentExpired : `${t.qrisModal.remainingTimePrefix} ${formatPaymentCountdown(remaining)}`}</div>}
            {!expired && <>
            <div className="rounded-xl border bg-white p-2" style={{ borderColor: tokens.border }}>
              <div className="mb-1 flex items-center justify-center gap-1.5 text-xs font-bold text-zinc-900">
                <QrCode className="size-4" /> QRIS
              </div>
              <img src={qrImageUrl} alt={t.qrisModal.qrisAlt} className="size-44 object-contain sm:size-52" />
              <p className="mt-2 text-center text-sm font-bold text-zinc-900">{QRIS_MERCHANT_NAME}</p>
              <p className="text-center text-xs text-zinc-700">NMID: {QRIS_NMID}</p>
            </div>
            <p className="font-display text-xl font-extrabold tabular-nums" style={{ color: tokens.accent }}>Rp {formatRupiah(amountIdr)}</p>
            <button type="button" onClick={handleDownloadQr} disabled={isDownloadingQr}
              className="flex min-h-10 items-center justify-center gap-2 rounded-lg border px-4 text-xs font-bold disabled:opacity-50"
              style={{ borderColor: tokens.border }}>
              <Download className="size-4" /> {isDownloadingQr ? t.qrisModal.downloading : t.qrisModal.downloadQris}
            </button>
            </>}
          </div>

          <p className="text-pretty text-center text-xs leading-relaxed" style={{ color: tokens.textSecondary }}>
            {expired ? t.qrisModal.expiredNotice : t.qrisModal.activeNotice}
          </p>
          <p className="text-center text-xs leading-relaxed" style={{ color: tokens.textSecondary }}>
            {remaining === null ? t.qrisModal.timeUnavailableNotice : t.qrisModal.limit24hNotice}
          </p>

          {proofFile && (
            <div className="space-y-2 rounded-xl border p-3" style={{ borderColor: tokens.border }}>
              {proofPreviewUrl && <img src={proofPreviewUrl} alt={t.qrisModal.proofPreviewAlt} className="mx-auto max-h-28 rounded-lg object-contain" />}
              <div className="flex items-center gap-2 text-xs">
                <span className="min-w-0 flex-1 truncate">{proofFile.name}</span>
                <button type="button" disabled={busy} onClick={() => fileInput.current?.click()} className="min-h-10 shrink-0 px-2 font-bold disabled:opacity-50">{t.qrisModal.changePhoto}</button>
              </div>
            </div>
          )}
          <a href={supportMailHref} className="block py-1 text-center text-xs underline" style={{ color: tokens.textSecondary }}>{t.qrisModal.paymentHelp}</a>
        </div>

        <footer className="shrink-0 space-y-2 border-t px-3 pt-3 sm:px-4"
          style={{ borderColor: tokens.border, backgroundColor: tokens.surface, paddingBottom: "max(0.75rem, env(safe-area-inset-bottom))" }}>
          <label htmlFor="qris-proof-file" className={`flex min-h-10 items-center justify-center rounded-lg border px-3 text-xs font-bold ${busy ? "pointer-events-none opacity-50" : "cursor-pointer"}`} style={{ borderColor: tokens.border }}>{t.qrisModal.selectProofPhoto}</label>
          <input id="qris-proof-file" ref={fileInput} type="file" accept="image/jpeg,image/png,image/webp" aria-label={t.qrisModal.selectProofPhoto} className="sr-only" disabled={busy}
            onChange={(event) => {
              if (!busy && !submittingProof.current && event.target.files?.[0]) {
                const file = event.target.files[0];
                const imageType = ["image/jpeg", "image/png", "image/webp"].includes(file.type) || (!file.type && /\.(?:jpe?g|png|webp)$/i.test(file.name));
                if (!imageType || file.size > 5 * 1024 * 1024) {
                  setProofError(t.qrisModal.invalidFileError);
                  event.target.value = "";
                  return;
                }
                setProofFile(file);
                setProofError("");
              }
            }} />
          {proofError && <p role="alert" className="text-pretty text-xs text-red-600">{proofUploadMessage || proofError}</p>}
          <p role="status" className="text-pretty text-xs leading-relaxed" style={{ color: tokens.textSecondary }}>
            {proofFile ? t.qrisModal.photoReadyStatus : hasSubmittedProof ? t.qrisModal.proofSentWaitingStatus : t.qrisModal.alreadyPaidPrompt}
          </p>
          {proofSent && <p className="text-pretty text-xs leading-relaxed" style={{ color: tokens.textSecondary }}>{t.qrisModal.replaceProofNotice}</p>}
          <button type="button" disabled={busy || !onUploadProof}
            onClick={() => {
              if (busy || submittingProof.current) return;
              if (proofFile) {
                void handleSubmitProof();
                return;
              }
              if (proofSent) {
                fileInput.current?.click();
                return;
              }
              setProofError(
                tr(
                  "Please select a transfer proof photo first before submitting.",
                  "Pilih foto bukti transfer terlebih dahulu sebelum mengirim."
                )
              );
            }}
            className="pop-btn-primary flex min-h-11 w-full items-center justify-center gap-2 px-3 text-sm font-bold disabled:opacity-50">
            <Upload className="size-4" /> {busy ? t.qrisModal.uploading : proofSent ? proofFile ? t.qrisModal.sendReplacementProof : t.qrisModal.replaceTransferProof : t.qrisModal.sendTransferProof}
          </button>
          {hasSubmittedProof && !busy ? (
            <a href={whatsappHref} target="_blank" rel="noopener noreferrer"
              className="flex min-h-11 w-full items-center justify-center gap-2 rounded-xl border px-3 text-sm font-bold" style={{ borderColor: tokens.border }}>
              <MessageCircle className="size-4" /> {t.qrisModal.chatWhatsappAdmin}
            </a>
          ) : (
            <button type="button" disabled aria-describedby="whatsapp-requirement"
              className="flex min-h-11 w-full items-center justify-center gap-2 rounded-xl border px-3 text-sm font-bold opacity-50" style={{ borderColor: tokens.border }}>
              <MessageCircle className="size-4" /> {t.qrisModal.chatWhatsappAdmin}
            </button>
          )}
          <p id="whatsapp-requirement" className="text-pretty text-center text-xs" style={{ color: tokens.textSecondary }}>
            {hasSubmittedProof ? t.qrisModal.attachSameScreenshotHint : t.qrisModal.whatsappActiveAfterUploadHint}
          </p>
        </footer>
      </div>
    </dialog>
  );
}
