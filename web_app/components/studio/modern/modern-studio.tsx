"use client";
import React, { useCallback, useEffect, useRef, useState } from "react";
import { useParams, useRouter, useSearchParams } from "next/navigation";
import {
  ArrowLeft,
  Check,
  Download,
  Eye,
  Redo2,
  Save,
  Undo2,
} from "lucide-react";
import { AppShell } from "@/components/layout/app-shell";
import { EpisodeMusicPanel } from "@/components/shared/episode-music-panel";
import { AIStoryPartner } from "@/components/studio/ai/ai-story-partner";
import { ModernPhonePlayer } from "@/components/reader/modern-phone-player";
import { apiPost } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { characterList } from "@/lib/modern-document";
import { useModernDocument } from "./use-modern-document";
import { friendlyModernError,isAuthorProRestrictionMessage,modernIssues,type ModernIssue } from "@/lib/modern-feedback";
import { DetailEditor, CastEditor } from "./detail-editor";
import { SceneEditor } from "./scene-editor";
import { AppEditor } from "./app-editor";
import s from "./modern-studio.module.css";

function primaryTextColor(accent: string): string {
  const hex = /^#([0-9a-f]{6})$/i.exec(accent)?.[1];
  if (!hex) return "#fff";
  const channel = (offset: number) => {
    const value = Number.parseInt(hex.slice(offset, offset + 2), 16) / 255;
    return value <= 0.04045
      ? value / 12.92
      : ((value + 0.055) / 1.055) ** 2.4;
  };
  const luminance = 0.2126 * channel(0) + 0.7152 * channel(2) + 0.0722 * channel(4);
  // Use the foreground with the higher WCAG contrast against this accent.
  return luminance > Math.sqrt(0.05 * 1.05) - 0.05 ? "#000" : "#fff";
}
const steps = ["Detail", "Karakter", "Tulis cerita", "Coba baca", "Terbitkan"];
export function ModernStudio() {
  const params = useParams();
  const query = useSearchParams();
  const router = useRouter();
  const episodeId = Number(params?.id || 0);
  const { user, isInitialized } = useAuthStore();
  const tokens = useThemeStore((t) => t.tokens);
  const studio = useModernDocument(episodeId, user?.id);
  const [step, setStep] = useState(0);
  const [writeTab, setWriteTab] = useState("scenes");
  const [selected, setSelected] = useState("");
  const [mobilePreview, setMobilePreview] = useState(false);
  const [testKey, setTestKey] = useState(0);
  const [publishConfirm, setPublishConfirm] = useState(false);
  const [publishing, setPublishing] = useState(false);
  const [publishMessage, setPublishMessage] = useState("");
  const [tested, setTested] = useState(false);
  const [cloning, setCloning] = useState(false);
  const [cloneMessage, setCloneMessage] = useState("");
  const studioAction = useRef(false);
  const previewRef = useRef<HTMLElement | null>(null);
  const previewReady = Boolean(studio.document);
  useEffect(() => {
    if (previewReady && (mobilePreview || step === 3) && window.matchMedia("(max-width: 800px)").matches) {
      previewRef.current?.scrollIntoView({ block: "center", behavior: "instant" });
    }
  }, [mobilePreview, step, previewReady]);
  const openPublicationDialog = useCallback((dialog: HTMLDialogElement | null) => {
    if (dialog && !dialog.open) dialog.showModal();
  }, []);
  const upgradeAction = (message: string) => isAuthorProRestrictionMessage(message) ? (
    <button className={s.button} onClick={() => router.push("/author/pro")}>
      Lihat paket Author Pro
    </button>
  ) : null;
  useEffect(() => {
    if (isInitialized && !user)
      router.replace(
        "/login?next=" +
          encodeURIComponent(
            "/author/episodes/" +
              episodeId +
              "/modern-studio" +
              (query.toString() ? "?" + query.toString() : ""),
          ),
      );
  }, [isInitialized, user, episodeId, query, router]);
  const doc = studio.document;
  const issues = doc ? modernIssues(doc, true) : [];
  const seriesId = studio.seriesId || Number(query.get("seriesId") || 0);
  const theme = {
    "--m-bg": tokens.background,
    "--m-panel": tokens.surface,
    "--m-soft": tokens.surfaceAlt,
    "--m-ink": tokens.textPrimary,
    "--m-muted": tokens.textSecondary,
    "--m-line": tokens.border,
    "--m-accent": tokens.accent,
    "--m-on-accent": primaryTextColor(tokens.accent),
    "--m-danger": tokens.danger,
    "--font-display": tokens.fontDisplay,
  } as React.CSSProperties;
  const backup = () => {
    if (!doc) return;
    const url = URL.createObjectURL(
      new Blob([JSON.stringify(doc, null, 2)], { type: "application/json" }),
    );
    const a = document.createElement("a");
    a.href = url;
    a.download = "altverse-episode-" + episodeId + "-draft.json";
    a.click();
    URL.revokeObjectURL(url);
  };
  const publish = async () => {
    if (studioAction.current) return;
    studioAction.current = true;
    setPublishing(true);
    setPublishMessage("");
    try {
      const expectedRevision = await studio.save(true);
      if (expectedRevision === null) {
        setPublishMessage("Episode belum diterbitkan. Periksa status draf dan simpan perubahan terbaru sebelum mencoba lagi.");
        return;
      }
      const r = await apiPost("author/episodes/" + episodeId + "/publish", {
        expected_revision: expectedRevision,
      });
      if (r.statusCode === 409) studio.markPublishConflict();
      setPublishMessage(
        r.success
          ? "Episode berhasil diterbitkan."
          : friendlyModernError(r,"Episode belum diterbitkan. Periksa isian dan coba lagi."),
      );
      setPublishConfirm(false);
    } catch (error) {
      setPublishMessage(friendlyModernError(error, "Episode belum diterbitkan. Periksa koneksi dan coba lagi."));
    } finally {
      studioAction.current = false;
      setPublishing(false);
    }
  };
  const cloneEpisode = async (mode: "duplicate" | "continuation") => {
    if (!doc || studioAction.current) return;
    studioAction.current = true;
    setCloning(true); setCloneMessage("");
    try {
      if (await studio.save() === null) { setCloneMessage("Simpan perubahan episode ini sebelum membuat salinan."); return; }
      const response = await apiPost<any>("author/episodes/" + episodeId + "/modern-studio/duplicate", {mode, title: mode === "duplicate" ? studio.title + " (salinan)" : "Lanjutan " + studio.title});
      if (!response.success || !response.data?.episode_id) { setCloneMessage(friendlyModernError(response,"Episode baru belum dibuat. Draf saat ini tetap aman; coba lagi.")); return; }
      router.push("/author/episodes/" + response.data.episode_id + "/modern-studio?seriesId=" + (response.data.series_id || seriesId));
    } catch (error) { setCloneMessage(friendlyModernError(error,"Episode baru belum dibuat. Draf saat ini tetap aman; coba lagi.")); } finally { studioAction.current = false; setCloning(false); }
  };
  const repair=(issue:ModernIssue)=>{setStep(issue.step);setMobilePreview(false);setWriteTab("scenes");if(issue.sceneId)setSelected(issue.sceneId);window.setTimeout(()=>{const labels=Array.from(document.querySelectorAll("label"));const match=labels.find(label=>issue.label&&label.textContent?.includes(issue.label));const input=match?.querySelector<HTMLElement>("input,select,textarea");input?.focus();input?.scrollIntoView({block:"center",behavior:"smooth"});},100);};
  const go = (n: number) => {
    setStep(n);
    setMobilePreview(false);
    if (n === 3) {
      setTestKey((k) => k + 1);
      setTested(true);
    }
  };
  return (
    <AppShell>
      <div className={s.studio} style={theme}>
        <header className={s.header}>
          <div>
            <button
              className={s.button}
              onClick={() =>
                router.push("/author/series/" + seriesId + "/episodes")
              }
            >
              <ArrowLeft size={15} />
              Episode
            </button>
            <p className={s.eyebrow}>Altverse / Studio Modern</p>
            <h1 className={s.heading}>
              {studio.title || "Ruang untuk ceritamu"}
            </h1>
            <p className={s.status} role="status" aria-live="polite">
              {studio.status}
              {studio.revision > 0 ? " · Revisi " + studio.revision : ""}
            </p>
          </div>
          <div className={s.actions}>
            <button
              className={s.icon}
              aria-label="Urungkan"
              disabled={!studio.canUndo || studio.saving || publishing || cloning}
              onClick={studio.undo}
            >
              <Undo2 size={17} />
            </button>
            <button
              className={s.icon}
              aria-label="Ulangi perubahan"
              disabled={!studio.canRedo || studio.saving || publishing || cloning}
              onClick={studio.redo}
            >
              <Redo2 size={17} />
            </button>
            <AIStoryPartner episodeId={episodeId} seriesId={seriesId} mode="modern" disabled={!doc || cloning || publishing || studio.saving || Boolean(studio.recovery) || studio.conflict} beforeAI={async () => (await studio.save()) !== null} adoptAfterAI={studio.reloadFromAI} hasLocalChanges={studio.hasLocalChanges} target={selected ? {id:selected,label:String(doc?.script.flow.scenes.find((scene:Record<string,unknown>)=>scene.id===selected)?.title||"Adegan aktif")} : undefined} />
            <button className={s.button} disabled={!doc || cloning || publishing || studio.saving} onClick={() => void cloneEpisode("duplicate")}>Duplikat episode</button>
            <button className={s.button} disabled={!doc || cloning || publishing || studio.saving} onClick={() => void cloneEpisode("continuation")}>Episode lanjutan</button>
            <button className={s.button} onClick={backup} disabled={!doc}>
              <Download size={15} />
              Cadangan
            </button>
            <button
              className={s.primary}
              disabled={
                !doc ||
                publishing ||
                cloning ||
                studio.saving ||
                Boolean(studio.recovery) ||
                studio.conflict
              }
              onClick={() => void studio.save()}
            >
              <Save size={15} />
              {studio.saving ? "Menyimpan..." : "Simpan"}
            </button>
          </div>
        </header>
        <nav className={s.steps} aria-label="Langkah penulisan">
          {steps.map((label, i) => (
            <button
              className={s.step}
              key={label}
              aria-current={step === i ? "step" : undefined}
              onClick={() => go(i)}
            >
              <span>0{i + 1}</span>
              {label}
            </button>
          ))}
        </nav>
        {cloneMessage && <div role="alert" className={s.notice}><p>{cloneMessage}</p>{upgradeAction(cloneMessage)}</div>}
        {studio.error && (
          <div role="alert" className={s.notice}>
            <p className={s.error}>{studio.error}</p>
            {isAuthorProRestrictionMessage(studio.error) && upgradeAction(studio.error)}
            {!studio.conflict && !isAuthorProRestrictionMessage(studio.error) && (
              <button
                className={s.button}
                onClick={() =>
                  doc ? void studio.save() : window.location.reload()
                }
              >
                Coba lagi
              </button>
            )}
          </div>
        )}
        {studio.recovery && (
          <div className={s.notice}>
            <strong>Draf di perangkat ini berbeda dari versi akun.</strong>
            <p>
              Terakhir diubah{" "}
              {new Date(studio.recovery.updatedAt).toLocaleString("id-ID")}.
              Penyimpanan otomatis menunggu pilihanmu.
            </p>
            <div className={s.actions}>
              <button
                className={s.primary}
                onClick={() => studio.recover(true)}
              >
                Pulihkan draf perangkat
              </button>
              <button
                className={s.button}
                onClick={() => studio.recover(false)}
              >
                Gunakan versi akun
              </button>
            </div>
          </div>
        )}
        {studio.conflict && (
          <div className={s.notice}>
            <strong>Perubahan dari perangkat lain ditemukan.</strong>
            <p>
              Unduh cadangan sebelum memilih jika ingin menyimpan kedua versi.
            </p>
            <div className={s.actions}>
              <button
                className={s.primary}
                onClick={() => void studio.resolveConflict(true)}
              >
                Simpan versi perangkat ini
              </button>
              <button
                className={s.button}
                onClick={() => void studio.resolveConflict(false)}
              >
                Muat versi akun
              </button>
            </div>
          </div>
        )}
        {studio.loading ? (
          <div className={s.empty}>
            Memuat draf episode, termasuk karakter dan isi aplikasi...
          </div>
        ) : doc ? (
          <>
            <div className={s.mobileToggle}>
              <button
                className={!mobilePreview ? s.primary : s.button}
                onClick={() => setMobilePreview(false)}
              >
                Editor
              </button>
              <button
                className={mobilePreview ? s.primary : s.button}
                onClick={() => setMobilePreview(true)}
              >
                <Eye size={15} />
                Pratinjau
              </button>
            </div>
            <div className={step === 3 ? s.fullTry : s.layout}>
              <div
                className={mobilePreview ? s.hideMobile : undefined}
                inert={Boolean(studio.recovery) || studio.conflict || ((publishing || cloning) && step < 3)}
              >
                {step === 0 && (
                  <div className="space-y-4"><DetailEditor document={doc} onChange={studio.change} /><EpisodeMusicPanel episodeId={episodeId} />
                    <section className={s.panel} aria-label="Cerita dari situs lain">
                      <h2>Cerita dari situs lain</h2>
                      <p className={s.muted}>Studio ini membuat cerita interaktif di Altverse. Untuk cerita yang sudah ada di situs lain, buat episode tautan eksternal. Sumber akan diperiksa sebelum dapat diterbitkan. URL foto, video, dan artikel di dalam adegan hanya menjadi isi cerita.</p>
                      <button className={s.button} disabled={studio.saving || publishing} onClick={async () => { if (await studio.save() !== null) router.push(`/author/series/${seriesId}/episodes?newSource=external`); }}>Buat episode tautan eksternal</button>
                    </section>
                  </div>
                )}{" "}
                {step === 1 && (
                  <CastEditor document={doc} onChange={studio.change} />
                )}{" "}
                {step === 2 && (
                  <>
                    <div className={s.tabs}>
                      <button
                        className={s.button}
                        aria-pressed={writeTab === "scenes"}
                        onClick={() => setWriteTab("scenes")}
                      >
                        Adegan & cabang
                      </button>
                      <button
                        className={s.button}
                        aria-pressed={writeTab === "apps"}
                        onClick={() => setWriteTab("apps")}
                      >
                        Isi aplikasi
                      </button>
                    </div>
                    {writeTab === "scenes" ? (
                      <SceneEditor
                        document={doc}
                        onChange={studio.change}
                        selected={selected}
                        onSelect={setSelected}
                      />
                    ) : (
                      <AppEditor
                        phone={doc.phone}
                        people={characterList(doc.phone)}
                        onChange={(phone) => studio.change({ ...doc, phone })}
                      />
                    )}
                  </>
                )}
                {step === 3 && (
                  <div className={s.notice}>
                    Coba dari layar terkunci sampai akhir cerita. Pilihan di
                    sini terpisah dari progres pembaca.
                    <div className={s.actions}>
                      <button
                        className={s.button}
                        onClick={() => setTestKey((k) => k + 1)}
                      >
                        Mulai ulang uji baca
                      </button>
                      <button className={s.button} onClick={() => go(2)}>
                        Kembali menulis
                      </button>
                    </div>
                  </div>
                )}
                {step === 4 && (
                  <div className={s.panel + " " + s.publish}>
                    <p className={s.eyebrow}>Sebelum dibagikan</p>
                    <h2>Siap dibaca orang lain?</h2>
                    <p className={s.muted}>
                      Periksa alur dan media. Draf tetap pribadi sampai kamu
                      menerbitkannya.
                    </p>
                    <div className={s.card}>
                      <p>
                        <Check size={15} /> {doc.script.flow.scenes.length}{" "}
                        adegan · {characterList(doc.phone).length} karakter
                      </p>
                      <p className={s.muted}>
                        {tested
                          ? "Pratinjau sudah dibuka dalam sesi ini. Pastikan semua cabang dicoba."
                          : "Buka langkah Coba baca untuk memeriksa cerita."}
                      </p>
                    </div>
                    {issues.length ? (
                      <ul className={s.error}>
                        {issues.map((issue, i) => (
                          <li key={i}><span>{issue.message}</span><button className={s.button} onClick={()=>repair(issue)}>Perbaiki: {issue.action}</button></li>
                        ))}
                      </ul>
                    ) : (
                      <p className={s.muted}>
                        Struktur cerita siap. Periksa isi dan media melalui Coba
                        baca.
                      </p>
                    )}
                    <button
                      className={s.primary}
                      disabled={
                        issues.length > 0 || studio.saving || publishing || cloning
                      }
                      onClick={() => setPublishConfirm(true)}
                    >
                      Terbitkan episode
                    </button>
                    {publishMessage && (
                      <div role="status" className={s.notice}>
                        <p>{publishMessage}</p>
                        {upgradeAction(publishMessage)}
                      </div>
                    )}
                    {publishConfirm && (
                      <dialog
                        ref={openPublicationDialog}
                        aria-label="Konfirmasi terbitkan"
                        className={s.publicationDialog}
                        onCancel={(event) => {
                          event.preventDefault();
                          if (!publishing) setPublishConfirm(false);
                        }}
                      >
                        <strong>Terbitkan episode ini?</strong>
                        <p>
                          Episode akan tersedia sesuai pengaturan seri dan akses
                          pembaca.
                        </p>
                        <div className={s.actions}>
                          <button
                            className={s.primary}
                            disabled={publishing || cloning || studio.saving || issues.length > 0}
                            onClick={() => void publish()}
                          >
                            {publishing ? "Menerbitkan..." : "Ya, terbitkan"}
                          </button>
                          <button
                            className={s.button}
                            disabled={publishing}
                            onClick={() => setPublishConfirm(false)}
                          >
                            Batal
                          </button>
                        </div>
                      </dialog>
                    )}
                  </div>
                )}
              </div>
              <aside
                ref={previewRef}
                className={
                  s.preview +
                  (!mobilePreview && step !== 3 ? " " + s.hideMobile : "")
                }
                aria-label="Pratinjau HP"
              >
                <ModernPhonePlayer
                  key={episodeId + ":" + testKey}
                  seriesId={seriesId}
                  episodeId={episodeId}
                  phoneConfig={doc.phone}
                  auScript={doc.script}
                  isTestRig
                  onBack={() => {
                    setStep(2);
                    setMobilePreview(false);
                  }}
                />
              </aside>
            </div>
            <footer className={s.footer}>
              <button
                className={s.button}
                disabled={step === 0}
                onClick={() => go(step - 1)}
              >
                Sebelumnya
              </button>
              <button
                className={s.primary}
                disabled={step === 4}
                onClick={() => go(step + 1)}
              >
                {step === 2 ? "Coba sebagai pembaca" : "Lanjut"}
              </button>
            </footer>
          </>
        ) : null}
      </div>
    </AppShell>
  );
}
