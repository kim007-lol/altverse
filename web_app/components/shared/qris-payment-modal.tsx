"use client";

import React, { useState, useEffect, useRef } from "react";
import {
  X,
  Copy,
  Check,
  Upload,
  Clock,
  ShieldCheck,
  QrCode,
  Download,
  MessageCircle,
} from "lucide-react";
import { toast } from "sonner";
import { generateDynamicQris, formatRupiah } from "@/lib/qris-helper";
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
}

export function QrisPaymentModal({
  isOpen,
  onClose,
  title,
  packageName,
  amountIdr,
  userName = "User",
  orderId,
  initialProofUrl,
  onUploadProof,
  isUploadingProof = false,
}: QrisPaymentModalProps) {
  const tokens = useThemeStore((s) => s.tokens);
  const [copied, setCopied] = useState(false);
  const [orderCopied, setOrderCopied] = useState(false);
  const [timeLeft, setTimeLeft] = useState(900); // 15 menit
  const [proofFile, setProofFile] = useState<File | null>(null);
  const [proofPreviewUrl, setProofPreviewUrl] = useState<string | null>(null);
  const [proofSent, setProofSent] = useState(
    Boolean(initialProofUrl && initialProofUrl.trim().length > 0)
  );
  const [isSubmittingProof, setIsSubmittingProof] = useState(false);
  const [isDownloadingQr, setIsDownloadingQr] = useState(false);
  const submittingProof = useRef(false);
  const fileInput = useRef<HTMLInputElement | null>(null);
  const busy = isUploadingProof || isSubmittingProof;
  const hasOrder = typeof orderId === "string" && orderId.trim().length > 0;

  // Keep the original QRIS payload generation, but never expose an unbound QR.
  const dynamicPayload = isOpen && hasOrder ? generateDynamicQris(amountIdr) : "";

  useEffect(() => {
    setProofSent(Boolean(initialProofUrl && initialProofUrl.trim().length > 0));
  }, [orderId, initialProofUrl]);

  useEffect(() => {
    if (!proofFile || typeof URL === "undefined" || typeof URL.createObjectURL !== "function") {
      setProofPreviewUrl(null);
      return;
    }
    const objUrl = URL.createObjectURL(proofFile);
    setProofPreviewUrl(objUrl);
    return () => {
      if (typeof URL.revokeObjectURL === "function") {
        URL.revokeObjectURL(objUrl);
      }
    };
  }, [proofFile]);

  useEffect(() => {
    if (!isOpen) {
      setTimeLeft(900);
      setProofFile(null);
      setProofSent(false);
      return;
    }
    const timer = setInterval(() => {
      setTimeLeft((prev) => (prev > 0 ? prev - 1 : 0));
    }, 1000);
    return () => clearInterval(timer);
  }, [isOpen]);

  if (!isOpen || !hasOrder) return null;

  const handleSubmitProof = async () => {
    if (!proofFile || !onUploadProof || busy || submittingProof.current) return;
    submittingProof.current = true;
    setIsSubmittingProof(true);
    try {
      if (await onUploadProof(proofFile) === true) {
        setProofFile(null);
        setProofSent(true);
        if (fileInput.current) fileInput.current.value = "";
      }
    } catch {
      toast.error("Gagal mengunggah bukti transfer. Coba lagi.");
    } finally {
      submittingProof.current = false;
      setIsSubmittingProof(false);
    }
  };

  const minutes = Math.floor(timeLeft / 60)
    .toString()
    .padStart(2, "0");
  const seconds = (timeLeft % 60).toString().padStart(2, "0");

  const handleCopyPayload = () => {
    navigator.clipboard.writeText(dynamicPayload);
    setCopied(true);
    toast.success("Kode QRIS Dinamis berhasil disalin ke clipboard!");
    setTimeout(() => setCopied(false), 2500);
  };

  const handleCopyOrderId = () => {
    navigator.clipboard.writeText(String(orderId));
    setOrderCopied(true);
    toast.success(`Nomor pemesanan ${orderId} disalin!`);
    setTimeout(() => setOrderCopied(false), 2500);
  };

  const qrImageUrl = `https://api.qrserver.com/v1/create-qr-code/?size=260x260&margin=10&data=${encodeURIComponent(
    dynamicPayload
  )}`;

  const handleDownloadQr = async () => {
    if (isDownloadingQr) return;
    setIsDownloadingQr(true);
    try {
      const resp = await fetch(qrImageUrl);
      if (!resp.ok) throw new Error("fetch_qr_failed");
      const blob = await resp.blob();
      const blobUrl = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = blobUrl;
      a.download = `qris-altverse-${String(orderId)}.png`;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      setTimeout(() => URL.revokeObjectURL(blobUrl), 1500);
      toast.success("Gambar QRIS berhasil diunduh!");
    } catch {
      window.open(qrImageUrl, "_blank", "noopener,noreferrer");
      toast.info("Gambar QRIS dibuka di tab baru untuk disimpan.");
    } finally {
      setIsDownloadingQr(false);
    }
  };

  const supportSubject = encodeURIComponent(
    `Verifikasi Pembayaran Altverse (${orderId || "Order"})`
  );
  const supportBody = encodeURIComponent(
    [
      "Halo Tim Support Altverse,",
      "",
      `- Nomor Pemesanan: ${orderId || "-"}`,
      `- Paket: ${packageName}`,
      `- Nominal QRIS: Rp ${formatRupiah(amountIdr)}`,
      `- Akun: ${userName}`,
      "",
      "Mohon bantuan pengecekan pesanan saya. Terima kasih.",
    ].join("\n")
  );
  const supportMailHref = `mailto:support@altverse.web.id?subject=${supportSubject}&body=${supportBody}`;

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm animate-in fade-in duration-200">
      <div
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
        }}
        className="relative w-full max-w-lg rounded-2xl border-[1.5px] shadow-[4px_4px_0px_rgba(29,22,17,0.35)] overflow-hidden flex flex-col max-h-[92vh]"
      >
        {/* Modal Header */}
        <div
          style={{ borderColor: tokens.border }}
          className="p-4 sm:p-5 border-b flex items-center justify-between"
        >
          <div className="flex items-center gap-2.5">
            <div
              style={{ backgroundColor: tokens.accent }}
              className="p-2 rounded-lg text-white"
            >
              <QrCode className="w-5 h-5" />
            </div>
            <div>
              <h2 className="font-display font-extrabold text-base sm:text-lg">
                {title}
              </h2>
              <div
                style={{ color: tokens.textSecondary }}
                className="text-xs font-semibold"
              >
                {packageName} • Rp {formatRupiah(amountIdr)}
              </div>
            </div>
          </div>
          <button
            onClick={() => { if (!busy && !submittingProof.current) onClose(); }}
            disabled={busy}
            className="p-1.5 rounded-lg border hover:opacity-80 transition cursor-pointer"
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Modal Body */}
        <div className="p-4 sm:p-6 overflow-y-auto space-y-5">
          {/* Timer & Nomor Pemesanan Bar */}
          <div className="space-y-2">
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-3 rounded-xl border flex items-center justify-between text-xs font-bold"
            >
              <div>
                <div
                  style={{ color: tokens.textSecondary }}
                  className="text-[10px] uppercase tracking-wider"
                >
                  Nomor Pemesanan
                </div>
                <div className="font-mono text-xs sm:text-sm font-black">
                  {orderId}
                </div>
              </div>
              <button
                type="button"
                onClick={handleCopyOrderId}
                style={{
                  backgroundColor: tokens.surface,
                  borderColor: tokens.border,
                }}
                className="px-2.5 py-1.5 rounded-lg border text-[11px] font-bold flex items-center gap-1 hover:opacity-80 cursor-pointer"
              >
                {orderCopied ? (
                  <>
                    <Check className="w-3.5 h-3.5 text-emerald-500" />
                    <span className="text-emerald-500">Disalin</span>
                  </>
                ) : (
                  <>
                    <Copy className="w-3.5 h-3.5" />
                    <span>Salin</span>
                  </>
                )}
              </button>
            </div>

            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-3 rounded-xl border flex items-center justify-between text-xs font-bold"
            >
              <span className="flex items-center gap-2">
                <Clock style={{ color: tokens.accent }} className="w-4 h-4" />
                <span>Selesaikan dalam:</span>
              </span>
              <span
                style={{ color: tokens.accent }}
                className="font-mono text-sm font-extrabold"
              >
                {minutes}:{seconds}
              </span>
            </div>
          </div>

          {/* QR Code Container */}
          <div className="flex flex-col items-center justify-center space-y-3">
            <div
              style={{
                borderColor: tokens.border,
                backgroundColor: "#ffffff",
              }}
              className="p-3 rounded-2xl border-[2px] shadow-[3px_3px_0px_rgba(29,22,17,0.25)] flex flex-col items-center"
            >
              {/* QRIS Header Label */}
              <div className="w-full text-center pb-2 border-b border-zinc-200 mb-2">
                <div className="font-black text-xs text-zinc-900 tracking-wider uppercase">
                  QRIS • STANDAR EMVCO
                </div>
              </div>

              {/* QR Image */}
              <div className="relative w-56 h-56 flex items-center justify-center bg-white rounded-lg">
                <img
                  src={qrImageUrl}
                  alt="QRIS pembayaran Altverse"
                  className="w-full h-full object-contain"
                />
              </div>

            </div>

            <div className="text-center space-y-1">
              <div className="font-display font-black text-xl text-amber-500">
                Rp {formatRupiah(amountIdr)}
              </div>
              <div
                style={{ color: tokens.textSecondary }}
                className="text-[11px]"
              >
                Scan menggunakan BCA, Mandiri, BRI, BNI, GoPay, OVO, Dana, ShopeePay
              </div>
            </div>
          </div>

          {/* Action Buttons */}
          <div className="space-y-2.5">
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
              <button
                type="button"
                onClick={handleDownloadQr}
                disabled={isDownloadingQr}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="w-full py-2.5 px-3 rounded-xl border-[1.5px] text-xs font-bold flex items-center justify-center gap-2 hover:opacity-90 transition cursor-pointer"
              >
                <Download className="w-4 h-4" />
                <span>{isDownloadingQr ? "Mengunduh..." : "Download QRIS"}</span>
              </button>

              {/* Copy Payload Button */}
              <button
                type="button"
                onClick={handleCopyPayload}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="w-full py-2.5 px-3 rounded-xl border-[1.5px] text-xs font-bold flex items-center justify-center gap-2 hover:opacity-90 transition cursor-pointer"
              >
                {copied ? (
                  <>
                    <Check className="w-4 h-4 text-emerald-500" />
                    <span className="text-emerald-500">Kode QRIS Tersalin!</span>
                  </>
                ) : (
                  <>
                    <Copy className="w-4 h-4" />
                    <span>Salin String QRIS</span>
                  </>
                )}
              </button>
            </div>

            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
                color: tokens.textSecondary,
              }}
              className="w-full py-2.5 px-3 rounded-xl border-[1.5px] text-[11px] font-semibold flex items-center justify-center gap-2 text-center"
            >
              <ShieldCheck
                style={{ color: tokens.accent }}
                className="w-4 h-4 shrink-0"
              />
              <span>
                Setelah membayar, pilih foto bukti transfer lalu tekan &quot;Kirim&quot; agar Admin memverifikasi di Web Admin.
              </span>
            </div>
          </div>

          {/* Proof Upload Section */}
          {onUploadProof && (
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-4 rounded-xl border space-y-3"
            >
              <div className="flex items-center justify-between">
                <span className="text-xs font-bold flex items-center gap-1.5">
                  <ShieldCheck
                    style={{ color: tokens.accent }}
                    className="w-4 h-4"
                  />
                  <span>Unggah Bukti Transfer</span>
                </span>
                {proofFile && (
                  <span className="text-[11px] font-semibold text-emerald-500 truncate max-w-[160px]">
                    {proofFile.name}
                  </span>
                )}
              </div>

              {proofPreviewUrl && (
                <div className="rounded-xl overflow-hidden border border-zinc-700/50 bg-black/20 flex justify-center">
                  <img
                    src={proofPreviewUrl}
                    alt="Preview bukti pembayaran"
                    className="max-h-40 object-contain"
                  />
                </div>
              )}

              <div className="flex gap-2">
                <label
                  style={{
                    backgroundColor: tokens.surface,
                    borderColor: tokens.border,
                  }}
                  className="flex-1 py-2 px-3 rounded-lg border text-xs font-bold text-center cursor-pointer hover:opacity-80 transition truncate"
                >
                  <input
                    ref={fileInput}
                    type="file"
                    accept="image/*"
                    className="hidden"
                    disabled={busy}
                    onChange={(e) => {
                      if (!busy && !submittingProof.current && e.target.files && e.target.files[0]) {
                        setProofFile(e.target.files[0]);
                      }
                    }}
                  />
                  {proofFile ? "Ganti File" : "Pilih Foto Struk / Screenshot"}
                </label>

                {proofFile && (
                  <button
                    disabled={busy}
                    onClick={handleSubmitProof}
                    className="pop-btn-primary px-4 py-2 text-xs flex items-center gap-1.5 cursor-pointer"
                  >
                    <Upload className="w-3.5 h-3.5" />
                    <span>{busy ? "Mengunggah..." : "Kirim"}</span>
                  </button>
                )}
              </div>
            </div>
          )}

          {/* Post-submit Verification Notice (In-App) */}
          {proofSent && (
            <div className="p-4 rounded-xl border border-emerald-500/40 bg-emerald-500/10 space-y-2.5">
              <div className="flex items-center gap-2 text-xs font-extrabold text-emerald-400">
                <Check className="w-4 h-4 shrink-0" />
                <span>Bukti Pembayaran Terkirim ke Sistem Verifikasi!</span>
              </div>
              <p
                style={{ color: tokens.textSecondary }}
                className="text-[11px] leading-relaxed"
              >
                Nomor pemesanan <strong className="font-mono">{orderId}</strong> sedang dalam antrean verifikasi Admin (status <em>Menunggu Verifikasi</em>). Saldo koin atau status Author Pro akan aktif otomatis begitu disetujui.
              </p>
              <a
                href={supportMailHref}
                className="w-full py-2 px-3 rounded-xl border border-emerald-500/40 text-emerald-400 hover:bg-emerald-500/15 text-[11px] font-extrabold flex items-center justify-center gap-2 transition"
              >
                <MessageCircle className="w-3.5 h-3.5" />
                <span>Butuh bantuan? Hubungi support@altverse.web.id</span>
              </a>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

