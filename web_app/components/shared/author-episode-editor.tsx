"use client";

import React, { useEffect, useRef, useState } from "react";
import { apiGet, apiPatch, apiPost } from "@/lib/api-client";
import { externalReviewLabel, safeMusicSource, safePublicHttpsUrl } from "@/lib/external-link-reader";
import { useThemeStore } from "@/lib/theme-store";
import { EpisodeMusicPanel, type EpisodeMusicDraft } from "./episode-music-panel";

type Preview = { normalized_url: string; external_url?: string; domain: string; embeddable: boolean; review_status: string; warning?: string };
export function AuthorEpisodeEditor({ seriesId, auType, episode, nextNumber, onClose, onSaved }: {
  seriesId: number; auType: string; episode?: Record<string, any> | null; nextNumber: number;
  onClose: () => void; onSaved: (episode: Record<string, any>, openStudio: boolean) => void;
}) {
  const tokens = useThemeStore((s) => s.tokens);
  const [title, setTitle] = useState(String(episode?.title || ""));
  const [number, setNumber] = useState(Number(episode?.episode_number ?? nextNumber));
  const [price, setPrice] = useState(Number(episode?.coin_price ?? episode?.price ?? 0));
  const [source, setSource] = useState(episode?.modern_source_type === "external_link" ? "external_link" : "studio");
  const [url, setUrl] = useState(String(episode?.external_url || ""));
  const [preview, setPreview] = useState<Preview | null>(null);
  const [checkedUrl, setCheckedUrl] = useState("");
  const [revision, setRevision] = useState(Number(episode?.external_revision || 0));
  const [music, setMusic] = useState<EpisodeMusicDraft>({ music_path: episode?.music_path || "", music_title: episode?.music_title || "" });
  const [loaded, setLoaded] = useState(!episode?.id);
  const [busy, setBusy] = useState(false);
  const [musicBusy, setMusicBusy] = useState(false);
  const [checking, setChecking] = useState(false);
  const [error, setError] = useState("");
  const [openStudio, setOpenStudio] = useState(!episode?.id);
  const action = useRef(false);
  const checkEpoch = useRef(0);
  const modern = auType === "modern";
  useEffect(() => {
    let cancelled = false;
    if (episode?.id) void apiGet<any>(`author/episodes/${episode.id}`, undefined, { forceRefresh: true }).then((response) => {
      if (cancelled) return;
      if (!response.success) { setError(response.message || "Episode belum dapat dimuat."); return; }
      const ep = response.data?.episode ?? response.data;
      setTitle(ep.title || ""); setNumber(Number(ep.episode_number ?? nextNumber));
      setPrice(Number(ep.coin_price ?? ep.price ?? 0));
      setSource(ep.modern_source_type === "external_link" ? "external_link" : "studio");
      setUrl(ep.external_url || "");
      setCheckedUrl(ep.external_url || ""); setRevision(Number(ep.external_revision || 0));
      setMusic({ music_path: ep.music_path || "", music_title: ep.music_title || "" });
      if (ep.external_url) setPreview({ normalized_url: ep.external_url, domain: ep.external_domain || "",
        embeddable: ep.external_embeddable === true, review_status: ep.external_review_status || "pending_review",
        warning: ep.external_review_reason || "" });
      setLoaded(true);
    });
    return () => { cancelled = true; checkEpoch.current++; };
  }, [episode?.id, nextNumber]);
  const checkUrl = async () => {
    if (checking || busy) return;
    if (!safePublicHttpsUrl(url)) { setError("Gunakan tautan HTTPS publik, bukan alamat lokal atau tautan login."); return; }
    const epoch = ++checkEpoch.current;
    setChecking(true); setError("");
    try {
      const response = await apiPost<Preview>("author/episodes/check-external-url", { external_url: url.trim() });
      if (epoch !== checkEpoch.current) return;
      if (!response.success || !response.data?.normalized_url) { setError(response.message || "Tautan belum dapat diperiksa."); return; }
      const navigableUrl = response.data.external_url || url.trim();
      setPreview(response.data); setUrl(navigableUrl); setCheckedUrl(navigableUrl);
    } catch { if (epoch === checkEpoch.current) setError("Tautan belum dapat diperiksa. Coba lagi."); }
    finally { if (epoch === checkEpoch.current) setChecking(false); }
  };
  const save = async (event: React.FormEvent) => {
    event.preventDefault();
    if (action.current || !loaded || checking || musicBusy) return;
    if (!title.trim()) { setError("Judul episode wajib diisi."); return; }
    if (!Number.isFinite(number) || number < 0 || !Number.isInteger(price) || price < 0) { setError("Nomor episode dan harga koin harus berupa angka yang valid."); return; }
    const musicPath = safeMusicSource(music.music_path);
    if (musicPath === null) { setError("Gunakan URL musik HTTPS yang publik atau file audio yang diunggah di sini."); return; }
    if (modern && source === "external_link" && (!preview || checkedUrl !== url.trim())) {
      setError("Tekan Cek tautan terlebih dahulu sebelum menyimpan."); return;
    }
    action.current = true; setBusy(true); setError("");
    const payload = { title: title.trim(), episode_number: number, coin_price: price,
      music_path: musicPath, music_title: music.music_title.trim(), ...(modern ? { modern_source_type: source, external_url: source === "external_link" ? url.trim() : "",
        ...(episode?.id ? { expected_external_revision: revision } : {}) } : {}) };
    try {
      const response = episode?.id ? await apiPatch<any>(`author/episodes/${episode.id}`, payload)
        : await apiPost<any>(`author/series/${seriesId}/episodes`, payload);
      if (!response.success) { setError(response.message || "Episode belum berhasil disimpan."); return; }
      onSaved(response.data?.episode ?? response.data, openStudio && source !== "external_link");
    } catch { setError("Episode belum tersimpan. Periksa koneksi lalu coba lagi."); }
    finally { action.current = false; setBusy(false); }
  };
  return <dialog ref={(dialog) => { if (dialog && !dialog.open) dialog.showModal(); }}
    aria-label={episode?.id ? "Edit episode" : "Tambah episode"} className="m-auto w-[calc(100%-2rem)] max-w-xl rounded-2xl border p-0 shadow-xl backdrop:bg-black/60"
    style={{ backgroundColor: tokens.surface, color: tokens.textPrimary, borderColor: tokens.border }}
    onCancel={(event) => { event.preventDefault(); if (!busy) onClose(); }}>
    <form onSubmit={save} className="flex max-h-[calc(100dvh-2rem)] flex-col">
      <header className="flex shrink-0 items-center justify-between border-b p-4" style={{ borderColor: tokens.border }}>
        <h2 className="text-balance font-display text-base font-bold">{episode?.id ? "Edit episode" : "Tambah episode"}</h2>
        <button type="button" className="min-h-10 px-3 text-xs" disabled={busy} onClick={onClose}>Tutup</button>
      </header>
      <div className="min-h-0 space-y-4 overflow-y-auto p-4">
        {!loaded ? <p role="status" className="text-sm">Memuat episode...</p> : <>
          <label className="block space-y-1 text-xs font-semibold">Judul episode<input required className="pop-input w-full" disabled={busy} value={title} onChange={(event) => setTitle(event.target.value)} /></label>
          <div className="grid grid-cols-2 gap-3">
            <label className="space-y-1 text-xs font-semibold">Nomor episode<input type="number" min={0} step="any" value={number} disabled={busy} onChange={(event) => setNumber(Number(event.target.value))} className="pop-input w-full" /></label>
            <label className="space-y-1 text-xs font-semibold">Harga koin (0 gratis)<input type="number" min={0} step={1} value={price} disabled={busy} onChange={(event) => setPrice(Number(event.target.value))} className="pop-input w-full" /></label>
          </div>
          {modern && <fieldset className="space-y-2"><legend className="mb-2 text-xs font-bold">Cara membuat AU Modern</legend>
            <div className="grid gap-2 sm:grid-cols-2">{[
              ["studio", "Bangun di Modern Studio", "Tulis percakapan, pilihan, dan aplikasi ponsel di Altverse."],
              ["external_link", "Tempel tautan AU Modern", "Gunakan cerita publik yang kamu miliki dari situs lain."],
            ].map(([value, label, hint]) => <label key={value} className="flex cursor-pointer items-start gap-2 rounded-xl border p-3" style={{ borderColor: source === value ? tokens.accent : tokens.border }}>
              <input type="radio" name="modern-source" value={value} checked={source === value} disabled={busy} onChange={() => setSource(value)} />
              <span className="space-y-1 text-xs"><strong className="block">{label}</strong><span className="text-pretty" style={{ color: tokens.textSecondary }}>{hint}</span></span>
            </label>)}</div>
          </fieldset>}
          {modern && source === "external_link" && <section className="space-y-3">
            <label className="block space-y-1 text-xs font-semibold">Tautan cerita publik<input type="url" className="pop-input w-full" value={url} disabled={busy || checking} placeholder="https://..." onChange={(event) => { checkEpoch.current++; setUrl(event.target.value); setPreview(null); }} /></label>
            <button type="button" className="pop-btn-outline px-3 py-2 text-xs" disabled={busy || checking} onClick={() => void checkUrl()}>{checking ? "Memeriksa..." : "Cek tautan"}</button>
            {preview && <div role="status" className="rounded-xl border p-3 text-xs" style={{ borderColor: tokens.border }}>
              <strong>{preview.domain || "Sumber cerita"}</strong>
              <p>{externalReviewLabel(preview.review_status)}</p>
              <p>{preview.embeddable ? "Pratinjau Web dapat dicoba setelah tautan disetujui." : "Situs membatasi tampilan di Web. Pembaca akan mendapat tombol buka cerita."}</p>
              {preview.warning && <p className="mt-1 text-pretty">{preview.warning}</p>}
            </div>}
            <p className="text-pretty text-xs" style={{ color: tokens.textSecondary }}>Tautan baru dan perubahan alamat menunggu peninjauan sebelum bisa dibaca. Gunakan hanya karya yang kamu miliki atau punya izin untuk dibagikan.</p>
            {price > 0 && <p className="rounded-lg border p-3 text-pretty text-xs" style={{ borderColor: tokens.border }}>Koin membuka akses melalui Altverse. Tautan asli yang publik tetap bisa diakses di luar Altverse; akses situs asal tidak dapat dikunci oleh Altverse.</p>}
          </section>}
          <EpisodeMusicPanel initialMusicPath={music.music_path} initialMusicTitle={music.music_title} onChange={setMusic} onBusyChange={setMusicBusy} disabled={busy} />
          {source !== "external_link" && !episode?.id && <label className="flex items-center gap-2 text-xs"><input type="checkbox" checked={openStudio} onChange={(event) => setOpenStudio(event.target.checked)} />Langsung buka Studio setelah disimpan</label>}
        </>}
      </div>
      <footer className="shrink-0 space-y-2 border-t p-4" style={{ borderColor: tokens.border, paddingBottom: "max(1rem, env(safe-area-inset-bottom))" }}>
        {error && <p role="alert" className="text-pretty text-xs text-red-600">{error}</p>}
        <button type="submit" className="pop-btn-primary min-h-11 w-full px-3 text-sm" disabled={busy || checking || musicBusy || !loaded}>{busy ? "Menyimpan..." : episode?.id ? "Simpan perubahan" : "Buat episode"}</button>
      </footer>
    </form>
  </dialog>;
}
