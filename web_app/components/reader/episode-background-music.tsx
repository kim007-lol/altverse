"use client";

import React, { useEffect, useRef, useState } from "react";
import { Play, Pause, Volume2, VolumeX } from "lucide-react";
import { resolveMediaUrl } from "@/lib/api-client";
import { safeMusicSource } from "@/lib/external-link-reader";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export function EpisodeBackgroundMusic({ source, title, episodeKey, external = false, floating = false }: {
  source?: string; title?: string; episodeKey: string; external?: boolean; floating?: boolean;
}) {
  const tokens = useThemeStore((state) => state.tokens);
  const { tr } = useTranslation();
  const audio = useRef<HTMLAudioElement | null>(null);
  const [playing, setPlaying] = useState(false);
  const [muted, setMuted] = useState(external);
  const [error, setError] = useState("");
  const safe = safeMusicSource(source || "");
  const url = safe ? resolveMediaUrl(safe) : "";
  useEffect(() => {
    const element = audio.current;
    if (element && url) { element.src = url; element.muted = external; }
    setPlaying(false); setMuted(external); setError("");
    return () => { if (element) { element.pause(); element.removeAttribute("src"); element.load(); } };
  }, [url, episodeKey, external]);
  if (!url) return null;
  const fallbackTitle = tr("Background music", "Musik latar");
  return <div className={floating ? "fixed bottom-4 right-4 z-30 max-w-[calc(100%-2rem)]" : "min-w-0"} aria-label={tr("Background music controls", "Kontrol musik latar")}
    style={floating ? { paddingBottom: "env(safe-area-inset-bottom)" } : undefined}>
    <div className="flex items-center gap-1 rounded-xl border px-2 py-1" style={{ borderColor: tokens.border, backgroundColor: tokens.surface, color: tokens.textPrimary }}>
      <audio ref={audio} src={url} muted={muted} loop preload="none" onPause={() => setPlaying(false)} onPlay={() => setPlaying(true)} onError={() => { setPlaying(false); setError(tr("Music could not be played yet.", "Musik belum dapat diputar.")); }} />
      <span className="max-w-24 truncate text-xs" title={title || fallbackTitle}>{title || fallbackTitle}</span>
      <button type="button" className="flex size-10 items-center justify-center" aria-label={playing ? tr("Pause background music", "Jeda musik latar") : tr("Play background music", "Putar musik latar")}
        onClick={async () => {
          const element = audio.current;
          if (!element) return;
          if (playing) element.pause();
          else { try { element.muted = false; setMuted(false); await element.play(); setError(""); } catch { setError(tr("Press Play to try the music again.", "Tekan Putar untuk mencoba musik lagi.")); } }
        }}>{playing ? <Pause className="size-4" /> : <Play className="size-4" />}</button>
      <button type="button" className="flex size-10 items-center justify-center" aria-label={muted ? tr("Unmute background music", "Aktifkan suara musik latar") : tr("Mute background music", "Bisukan musik latar")}
        onClick={() => { if (audio.current) audio.current.muted = !muted; setMuted(!muted); }}>{muted ? <VolumeX className="size-4" /> : <Volume2 className="size-4" />}</button>
    </div>
    {error && <p role="status" className="rounded-lg p-2 text-xs" style={{ backgroundColor: tokens.surface, color: tokens.textPrimary }}>{error}</p>}
  </div>;
}
