"use client";

import React, { useEffect, useRef, useState } from "react";
import { Music, Upload } from "lucide-react";
import { apiGet, apiPatch, apiUploadMedia, resolveMediaUrl } from "@/lib/api-client";
import { safeMusicSource } from "@/lib/external-link-reader";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export type EpisodeMusicDraft = { music_path: string; music_title: string };
export function EpisodeMusicPanel({ episodeId, initialMusicPath = "", initialMusicTitle = "", onChange, onBusyChange, disabled = false }: {
  episodeId?: number; initialMusicPath?: string; initialMusicTitle?: string;
  onChange?: (value: EpisodeMusicDraft) => void;
  onBusyChange?: (value: boolean) => void; disabled?: boolean;
}) {
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr } = useTranslation();
  const [path, setPath] = useState(initialMusicPath);
  const [title, setTitle] = useState(initialMusicTitle);
  const [busy, setBusy] = useState(false);
  const [loading, setLoading] = useState(Boolean(episodeId));
  const [loadFailed, setLoadFailed] = useState(false);
  const [loadVersion, setLoadVersion] = useState(0);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const action = useRef(false);
  useEffect(() => {
    let cancelled = false;
    if (!episodeId) return;
    setLoading(true); setLoadFailed(false); setError("");
    void apiGet<any>(`author/episodes/${episodeId}`, undefined, { forceRefresh: true }).then((response) => {
      if (cancelled) return;
      if (!response.success) { setLoadFailed(true); setError(response.message || t.episodeMusicPanel.loadMusicError); return; }
      const episode = response.data?.episode ?? response.data;
      setPath(episode?.music_path || episode?.music_url || "");
      setTitle(episode?.music_title || "");
    }).catch(() => {
      if (!cancelled) { setLoadFailed(true); setError(t.episodeMusicPanel.loadMusicNetworkError); }
    }).finally(() => { if (!cancelled) setLoading(false); });
    return () => { cancelled = true; };
  }, [episodeId, loadVersion]);
  useEffect(() => { onBusyChange?.(busy || loading); }, [busy, loading, onBusyChange]);
  const unavailable = disabled || busy || loading || loadFailed;
  const change = (nextPath: string, nextTitle: string) => {
    setPath(nextPath); setTitle(nextTitle); setMessage(""); setError("");
    onChange?.({ music_path: nextPath, music_title: nextTitle });
  };
  const save = async (nextPath = path, nextTitle = title) => {
    if (action.current || unavailable) return;
    const safe = safeMusicSource(nextPath);
    if (safe === null) { setError(t.episodeMusicPanel.invalidMusicUrlError); return; }
    if (!episodeId) { change(safe, nextTitle.trim()); setMessage(t.episodeMusicPanel.musicSavedWithEpisodeMsg); return; }
    action.current = true; setBusy(true); setError(""); setMessage("");
    try {
      const response = await apiPatch(`author/episodes/${episodeId}`, { music_path: safe, music_title: nextTitle.trim() });
      if (!response.success) { setError(response.message || t.episodeMusicPanel.saveMusicFailedError); return; }
      change(safe, nextTitle.trim()); setMessage(safe ? t.episodeMusicPanel.bgmSavedMsg : t.episodeMusicPanel.bgmRemovedMsg);
    } catch { setError(t.episodeMusicPanel.saveMusicNetworkError); }
    finally { action.current = false; setBusy(false); }
  };
  const upload = async (file?: File) => {
    if (!file || action.current || unavailable) return;
    if (file.type && !file.type.startsWith("audio/")) { setError(t.episodeMusicPanel.invalidAudioFileError); return; }
    action.current = true; setBusy(true); setError("");
    try {
      const response = await apiUploadMedia(file, "music");
      const next = response.data?.path || response.data?.public_url || response.data?.url;
      if (!response.success || !next || safeMusicSource(next) === null) { setError(response.message || t.episodeMusicPanel.uploadAudioFailedError); return; }
      change(next, title || file.name.replace(/\.[^.]+$/, ""));
      setMessage(episodeId ? t.episodeMusicPanel.audioReadyPressSaveMsg : t.episodeMusicPanel.audioSavedWithEpisodeMsg);
    } catch { setError(t.episodeMusicPanel.uploadAudioNetworkError); }
    finally { action.current = false; setBusy(false); }
  };
  const source = safeMusicSource(path);
  return <section className="space-y-3 rounded-xl border p-4" style={{ borderColor: tokens.border, backgroundColor: tokens.surface, color: tokens.textPrimary }} aria-label={t.episodeMusicPanel.panelTitle}>
    <h3 className="flex items-center gap-2 text-balance text-sm font-bold"><Music className="size-4" />{t.episodeMusicPanel.panelTitle}</h3>
    <p className="text-pretty text-xs" style={{ color: tokens.textSecondary }}>{t.episodeMusicPanel.optionalHint}</p>
    {!episodeId && <p className="text-pretty text-xs" style={{ color: tokens.textSecondary }}>{t.episodeMusicPanel.savedWithEpisodeHint}</p>}
    <label className="block space-y-1 text-xs font-semibold">{t.episodeMusicPanel.musicTitleLabel}
      <input className="pop-input w-full" value={title} maxLength={200} disabled={unavailable} onChange={(e) => change(path, e.target.value)} />
    </label>
    <label className="block space-y-1 text-xs font-semibold">{t.episodeMusicPanel.musicHttpsUrlLabel}
      <input className="pop-input w-full" value={path} disabled={unavailable} placeholder={tr("https://.../music.mp3", "https://.../musik.mp3")} onChange={(e) => change(e.target.value, title)} />
    </label>
    <label className="inline-flex min-h-10 cursor-pointer items-center gap-2 rounded-lg border px-3 text-xs font-bold" style={{ borderColor: tokens.border }}>
      <Upload className="size-4" />{busy ? t.episodeMusicPanel.processing : t.episodeMusicPanel.uploadAudioBtn}
      <input type="file" accept="audio/*" className="hidden" disabled={unavailable} onChange={(e) => { void upload(e.target.files?.[0]); e.target.value = ""; }} />
    </label>
    {source && <audio controls preload="none" src={resolveMediaUrl(source)} className="h-10 w-full" aria-label={t.episodeMusicPanel.previewBgmAria} />}
    <div className="flex flex-wrap gap-2">
      {episodeId ? <button type="button" className="pop-btn-primary px-3 py-2 text-xs" disabled={unavailable} onClick={() => void save()}>{t.episodeMusicPanel.saveMusicBtn}</button> : null}
      {path && <button type="button" className="pop-btn-outline px-3 py-2 text-xs" disabled={unavailable} onClick={() => void save("", "")}>{t.episodeMusicPanel.removeMusicBtn}</button>}
    </div>
    {loading && <p role="status" className="text-xs">{t.episodeMusicPanel.loadingEpisodeMusic}</p>}
    {error && <p role="alert" className="text-pretty text-xs text-red-600">{error}</p>}
    {loadFailed && <button type="button" className="pop-btn-outline px-3 py-2 text-xs" onClick={() => setLoadVersion((value) => value + 1)}>{t.episodeMusicPanel.reloadMusicBtn}</button>}
    {message && <p role="status" className="text-pretty text-xs">{message}</p>}
  </section>;
}
