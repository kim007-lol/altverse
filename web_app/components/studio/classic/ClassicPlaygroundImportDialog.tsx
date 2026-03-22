"use client";

import { useEffect, useState } from "react";
import { apiGet } from "@/lib/api-client";
import { translateServerMessage } from "@/lib/i18n";
import { useLanguageStore } from "@/lib/language-store";
import type { ClassicPlaygroundDestination } from "@/lib/classic-playground-sync";

type Item = { id: number; title?: string; au_type?: string; status?: string; episode_number?: number };
const rows = (data: unknown, key: string): Item[] => Array.isArray(data) ? data : data && typeof data === "object" && Array.isArray((data as Record<string, unknown>)[key]) ? (data as Record<string, Item[]>)[key] : [];

/** Recheck immediately before handoff, including episode ownership and empty draft state. */
export async function validateClassicPlaygroundDestination(destination: ClassicPlaygroundDestination) {
  const series = await apiGet("author/series", undefined, { forceRefresh: true });
  const selected = rows(series.data, "series").find(row => row.id === destination.seriesId && row.au_type === "classic");
  if (!series.success || !selected) throw new Error("Karya tujuan tidak tersedia. Pilih karya Classic milik akun ini.");
  if (!destination.episodeId) return;
  const episodeResult = await apiGet(`author/series/${destination.seriesId}/episodes`, undefined, { forceRefresh: true });
  const episode = rows(episodeResult.data, "episodes").find(row => row.id === destination.episodeId);
  if (!episodeResult.success || !episode || episode.status?.toLowerCase() !== "draft") throw new Error("Pilih episode draf yang belum terbit.");
  const session = await apiGet<{ panels?: unknown[]; episode?: { pages?: unknown[] } }>(`author/episodes/${destination.episodeId}/classic-studio`, undefined, { forceRefresh: true });
  if (!session.success || !Array.isArray(session.data?.panels) || session.data.panels.length || (session.data.episode?.pages?.length ?? 0) > 0) throw new Error("Episode ini sudah berisi slide. Pilih episode kosong atau buat episode baru agar tulisan lama tetap aman.");
}

export async function findEmptyClassicPlaygroundEpisode(seriesId: number, title: string, episodeNumber: number): Promise<number | null> {
  const result = await apiGet(`author/series/${seriesId}/episodes`, undefined, { forceRefresh: true });
  if (!result.success) return null;
  const candidate = rows(result.data, "episodes").find(row => row.title === title && Number(row.episode_number) === episodeNumber && row.status?.toLowerCase() === "draft");
  if (!candidate) return null;
  try {
    const session = await apiGet<{ panels?: unknown[]; episode?: { pages?: unknown[] } }>(`author/episodes/${candidate.id}/classic-studio`, undefined, { forceRefresh: true });
    return session.success && Array.isArray(session.data?.panels) && !session.data.panels.length && !(session.data.episode?.pages?.length) ? candidate.id : null;
  } catch {
    return null;
  }
}

export function ClassicPlaygroundImportDialog({ series, busy, error, onClose, onConfirm }: {
  series: Item[];
  busy: boolean;
  error?: string;
  onClose(): void;
  onConfirm(destination?: ClassicPlaygroundDestination): void;
}) {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);
  const [seriesId, setSeriesId] = useState(0);
  const [episodeId, setEpisodeId] = useState(0);
  const [episodes, setEpisodes] = useState<Item[]>([]);
  const [loading, setLoading] = useState(false);
  const [loadError, setLoadError] = useState("");
  useEffect(() => {
    let active = true;
    setEpisodes([]);
    setEpisodeId(0);
    setLoadError("");
    if (!seriesId) { setLoading(false); return; }
    setLoading(true);
    apiGet(`author/series/${seriesId}/episodes`, undefined, { forceRefresh: true }).then(result => {
      if (!active) return;
      if (result.success) setEpisodes(rows(result.data, "episodes"));
      else setLoadError(tr("Episode list could not be loaded. Re-select the series to try again.", "Daftar episode belum dapat dimuat. Pilih ulang karya untuk mencoba lagi."));
    }).catch(() => { if (active) setLoadError(tr("Connection lost. Re-select the series to try again.", "Koneksi terputus. Pilih ulang karya untuk mencoba lagi.")); }).finally(() => { if (active) setLoading(false); });
    return () => { active = false; };
  }, [seriesId]);
  const episodeNumber = episodeId ? episodes.find(row => row.id === episodeId)?.episode_number ?? 1 : Math.max(0, ...episodes.map(row => Number(row.episode_number) || 0)) + 1;
  return <div role="dialog" aria-modal="true" aria-labelledby="classic-import-title" className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
    <div className="w-full max-w-lg space-y-4 rounded-2xl border border-slate-600 bg-slate-950 p-5 text-slate-100">
      <h2 id="classic-import-title" className="text-lg font-bold">{tr("Save Playground draft", "Simpan draf Playground")}</h2>
      <p className="text-sm text-slate-300">{tr("Choose a new series or continue in an existing Classic series. Episodes that already contain slides remain protected.", "Pilih karya baru atau lanjutkan pada karya Classic yang sudah ada. Episode yang sudah berisi slide tetap dilindungi.")}</p>
      <label className="block space-y-2 text-sm">{tr("Target series", "Karya tujuan")}<select aria-label={tr("Target series", "Karya tujuan")} value={seriesId} disabled={busy} onChange={event => setSeriesId(Number(event.target.value))} className="block w-full rounded-lg border border-slate-600 bg-slate-900 p-3 text-white">
        <option value={0}>{tr("Create new series", "Buat karya baru")}</option>{series.filter(row => row.au_type === "classic").map(row => <option key={row.id} value={row.id}>{row.title}</option>)}
      </select></label>
      {seriesId > 0 && <label className="block space-y-2 text-sm">{tr("Target episode", "Episode tujuan")}<select aria-label={tr("Target episode", "Episode tujuan")} value={episodeId} disabled={busy || loading || Boolean(loadError)} onChange={event => setEpisodeId(Number(event.target.value))} className="block w-full rounded-lg border border-slate-600 bg-slate-900 p-3 text-white">
        <option value={0}>{loading ? tr("Loading episodes...", "Memuat episode...") : tr("Create new episode", "Buat episode baru")}</option>{episodes.filter(row => row.status?.toLowerCase() === "draft").map(row => <option key={row.id} value={row.id}>Episode {row.episode_number}: {row.title}</option>)}
      </select></label>}
      {(error || loadError) && <p role="alert" className="text-sm text-rose-300">{translateServerMessage(error || loadError, locale)}</p>}
      <div className="flex flex-wrap justify-end gap-3"><button type="button" disabled={busy} onClick={onClose} className="rounded-lg border border-slate-500 px-4 py-3">{tr("Cancel", "Batal")}</button><button type="button" disabled={busy || loading || Boolean(loadError)} onClick={() => onConfirm(seriesId ? { seriesId, episodeId: episodeId || undefined, episodeNumber } : undefined)} className="rounded-lg bg-indigo-600 px-4 py-3 font-semibold text-white disabled:opacity-50">{busy ? tr("Preparing draft...", "Menyiapkan draf...") : tr("Continue to Studio", "Lanjutkan ke Studio")}</button></div>
    </div>
  </div>;
}
