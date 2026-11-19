"use client";

import React, { useEffect, useRef, useState } from "react";
import { ExternalLink, Globe, RotateCcw } from "lucide-react";
import { useThemeStore } from "@/lib/theme-store";
import { accumulateForegroundMs, externalReaderDecision, EXTERNAL_FRAME_SANDBOX,
  EXTERNAL_FRAME_TIMEOUT_MS, EXTERNAL_READ_DWELL_MS } from "@/lib/external-link-reader";

export function ModernExternalWrapper({ source, title, onReport, onQualifiedRead, actions }: {
  source: Record<string, unknown>; title: string; actions?: React.ReactNode;
  onReport: (reason: string, description: string) => Promise<string | null>;
  onQualifiedRead?: () => void;
}) {
  const tokens = useThemeStore((s) => s.tokens);
  const decision = externalReaderDecision(source);
  const [loaded, setLoaded] = useState(false);
  const [fallback, setFallback] = useState(false);
  const [frameFailed, setFrameFailed] = useState(false);
  const [reload, setReload] = useState(0);
  const [info, setInfo] = useState(false);
  const [report, setReport] = useState(false);
  const [reason, setReason] = useState("Tautan tidak aman");
  const [description, setDescription] = useState("");
  const [reportError, setReportError] = useState("");
  const [reporting, setReporting] = useState(false);
  const [copied, setCopied] = useState(false);
  const reportAction = useRef(false);
  const qualifiedAction = useRef(onQualifiedRead);
  qualifiedAction.current = onQualifiedRead;
  useEffect(() => {
    if (!decision.url || decision.mode !== "iframe") return;
    setLoaded(false); setFallback(false); setFrameFailed(false);
    // Cross-origin load events cannot prove that a story escaped its own CSP.
    // Always expose the explicit fallback after 12 seconds, without proxying it.
    const timeout = setTimeout(() => setFallback(true), EXTERNAL_FRAME_TIMEOUT_MS);
    return () => clearTimeout(timeout);
  }, [decision.url, decision.mode, reload]);
  useEffect(() => {
    if (!decision.url || (decision.mode === "iframe" && !loaded)) return;
    let elapsed = 0, last = performance.now(), qualified = false;
    let active = document.visibilityState === "visible" && document.hasFocus();
    const tick = () => {
      const now = performance.now();
      elapsed = accumulateForegroundMs(elapsed, now - last, active, active);
      last = now;
      active = document.visibilityState === "visible" && document.hasFocus();
      if (!qualified && elapsed >= EXTERNAL_READ_DWELL_MS) { qualified = true; qualifiedAction.current?.(); }
    };
    const timer = setInterval(tick, 1000);
    document.addEventListener?.("visibilitychange", tick);
    globalThis.addEventListener?.("focus", tick);
    globalThis.addEventListener?.("blur", tick);
    return () => {
      clearInterval(timer);
      document.removeEventListener?.("visibilitychange", tick);
      globalThis.removeEventListener?.("focus", tick);
      globalThis.removeEventListener?.("blur", tick);
    };
  }, [decision.url, decision.mode, loaded, source.external_revision]);
  const sendReport = async (event: React.FormEvent) => {
    event.preventDefault();
    if (reportAction.current) return;
    reportAction.current = true; setReporting(true); setReportError("");
    try {
      const error = await onReport(reason, description.trim());
      if (error) setReportError(error);
      else { setReport(false); setInfo(false); }
    } catch { setReportError("Laporan belum terkirim. Coba lagi."); }
    finally { reportAction.current = false; setReporting(false); }
  };
  if (decision.mode === "unavailable") return <section className="pop-card space-y-3 p-5 text-sm" role="status">
    <h2 className="text-balance font-bold">Cerita belum tersedia</h2>
    <p className="text-pretty">Tautan belum disetujui atau sudah tidak dapat dibuka. Coba lagi nanti.</p>
  </section>;
  const url = decision.url!;
  const externalCard = <div className="space-y-3 rounded-xl border p-5 text-center" style={{ backgroundColor: tokens.surface, borderColor: tokens.border }}>
    <Globe className="mx-auto size-8" style={{ color: tokens.accent }} />
    <h2 className="text-balance font-display text-lg font-bold">{title}</h2>
    <p className="break-all text-sm">{decision.domain}</p>
    <p className="text-pretty text-xs" style={{ color: tokens.textSecondary }}>Situs sumber membatasi tampilan di dalam Web. Kamu bisa membuka cerita langsung di situsnya.</p>
    <a href={url} target="_blank" rel="noopener noreferrer" className="pop-btn-primary inline-flex min-h-11 items-center justify-center gap-2 px-4 text-sm"><ExternalLink className="size-4" />Buka cerita di tab baru</a>
  </div>;
  return <section className="min-w-0 space-y-3" aria-label="Cerita AU Modern eksternal">
    <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
      <span className="min-w-0 truncate" style={{ color: tokens.textSecondary }}>Sumber eksternal · {decision.domain}</span>
      <button type="button" className="inline-flex min-h-10 items-center gap-1.5 rounded-lg border px-3 font-bold" style={{ borderColor: tokens.border }} onClick={() => setInfo(true)}><Globe className="size-4" />Info Sumber</button>
    </div>
    {decision.mode === "iframe" && !frameFailed ? <>
      {!loaded && <p role="status" className="text-xs">Memuat cerita dari situs sumber...</p>}
      <iframe key={`${url}:${reload}`} src={url} title={`Cerita eksternal: ${title}`}
        sandbox={EXTERNAL_FRAME_SANDBOX} referrerPolicy="no-referrer"
        allow="camera 'none'; microphone 'none'; geolocation 'none'; payment 'none'; clipboard-write 'none'"
        className="h-[70dvh] min-h-80 w-full rounded-xl border bg-white" style={{ borderColor: tokens.border }}
        onLoad={() => setLoaded(true)} onError={() => { setFrameFailed(true); setFallback(true); }} />
      {fallback && <div role="status" className="space-y-2 rounded-xl border p-3 text-xs" style={{ borderColor: tokens.border, backgroundColor: tokens.surface }}>
        <p className="text-pretty">Cerita kosong atau tidak merespons? Situs sumber mungkin membatasi tampilan ini.</p>
        <div className="flex flex-wrap gap-3">
          <button type="button" className="inline-flex min-h-10 items-center gap-1 font-bold" onClick={() => setReload((value) => value + 1)}><RotateCcw className="size-3" />Muat ulang</button>
          <a href={url} target="_blank" rel="noopener noreferrer" className="inline-flex min-h-10 items-center font-bold">Buka di tab baru</a>
          <button type="button" className="min-h-10 font-bold" onClick={() => setReport(true)}>Laporkan tautan</button>
        </div>
      </div>}
    </> : externalCard}
    <p className="text-pretty text-xs" style={{ color: tokens.textSecondary }}>Jangan masukkan sandi Altverse, kode OTP, atau informasi pembayaran di situs sumber.</p>
    {actions}
    {info && <dialog ref={(dialog) => { if (dialog && !dialog.open) dialog.showModal(); }} aria-label="Info sumber cerita"
      onCancel={() => setInfo(false)} className="m-auto w-[calc(100%-2rem)] max-w-md rounded-2xl border p-5 shadow-xl backdrop:bg-black/60"
      style={{ backgroundColor: tokens.surface, color: tokens.textPrimary, borderColor: tokens.border }}>
      <h2 className="text-balance font-bold">Info Sumber</h2>
      <p className="mt-2 break-all text-sm font-semibold">{decision.domain}</p>
      <p className="my-3 max-h-28 overflow-auto break-all text-xs">{url}</p>
      <p className="text-pretty text-xs" style={{ color: tokens.textSecondary }}>Tautan ditinjau sebelum tampil. Isi situs sumber dapat berubah; laporkan jika menemukan masalah.</p>
      <div className="mt-4 flex flex-wrap gap-2 text-xs">
        <button type="button" className="pop-btn-outline px-3 py-2" onClick={async () => { try { await navigator.clipboard.writeText(url); setCopied(true); } catch { setCopied(false); } }}>{copied ? "Tautan disalin" : "Salin tautan"}</button>
        <a href={url} target="_blank" rel="noopener noreferrer" className="pop-btn-outline px-3 py-2">Buka di tab baru</a>
        <button type="button" className="pop-btn-outline px-3 py-2" onClick={() => { setInfo(false); setReport(true); }}>Laporkan tautan / klaim hak cipta</button>
        <button type="button" className="pop-btn-primary px-3 py-2" onClick={() => setInfo(false)}>Tutup</button>
      </div>
    </dialog>}
    {report && <dialog ref={(dialog) => { if (dialog && !dialog.open) dialog.showModal(); }} aria-label="Laporkan tautan" onCancel={(event) => { if (reporting) event.preventDefault(); else setReport(false); }}
      className="m-auto w-[calc(100%-2rem)] max-w-md rounded-2xl border p-5 shadow-xl backdrop:bg-black/60" style={{ backgroundColor: tokens.surface, color: tokens.textPrimary, borderColor: tokens.border }}>
      <form onSubmit={sendReport} className="space-y-3">
        <h2 className="text-balance font-bold">Laporkan tautan</h2>
        <label className="block space-y-1 text-xs">Alasan<select aria-label="Alasan" className="pop-input w-full" value={reason} onChange={(event) => setReason(event.target.value)} disabled={reporting}>{["Tautan tidak aman", "Tautan rusak", "Klaim hak cipta", "Konten tidak sesuai"].map((value) => <option key={value}>{value}</option>)}</select></label>
        <label className="block space-y-1 text-xs">Keterangan<textarea aria-label="Keterangan" className="pop-input w-full" rows={3} maxLength={300} value={description} disabled={reporting} onChange={(event) => setDescription(event.target.value)} placeholder="Jelaskan masalah atau kepemilikan karyamu." /></label>
        <p className="text-pretty text-xs" style={{ color: tokens.textSecondary }}>Laporan akan ditinjau. Tidak ada pemblokiran otomatis dari satu laporan.</p>
        {reportError && <p role="alert" className="text-xs text-red-600">{reportError}</p>}
        <div className="flex gap-2"><button type="button" disabled={reporting} className="pop-btn-outline px-3 py-2 text-xs" onClick={() => setReport(false)}>Batal</button><button type="submit" disabled={reporting} className="pop-btn-primary px-3 py-2 text-xs">{reporting ? "Mengirim..." : "Kirim laporan"}</button></div>
      </form>
    </dialog>}
  </section>;
}
