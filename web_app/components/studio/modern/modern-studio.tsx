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
import { AppIcon } from "@/components/reader/app-icons";
import { EpisodeMusicPanel } from "@/components/shared/episode-music-panel";
import { AIStoryPartner } from "@/components/studio/ai/ai-story-partner";
import { ModernPhonePlayer } from "@/components/reader/modern-phone-player";
import { apiPost, invalidateApiCache } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { translateServerMessage } from "@/lib/i18n";
import { useLanguageStore } from "@/lib/language-store";
import { useThemeStore } from "@/lib/theme-store";
import { characterList, replaceCharacters } from "@/lib/modern-document";
import { UnifiedCastImportModal } from "@/components/studio/UnifiedCastImportModal";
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
  const locale = useLanguageStore((st) => st.locale);
  const tr = (enText: string, idText: string) => (locale === "id" ? idText : enText);
  const msg = (raw: string) => translateServerMessage(raw, locale);
  const stepLabels = locale === "id" ? steps : ["Details", "Characters", "Write story", "Test read", "Publish"];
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
  const [showCastImportModal, setShowCastImportModal] = useState(false);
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
      {tr("View Author Pro plans", "Lihat paket Author Pro")}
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
        setPublishMessage(
          tr(
            "Episode not published yet. Check draft status and save your latest changes before trying again.",
            "Episode belum diterbitkan. Periksa status draf dan simpan perubahan terbaru sebelum mencoba lagi.",
          ),
        );
        return;
      }
      const r = await apiPost("author/episodes/" + episodeId + "/publish", {
        expected_revision: expectedRevision,
      });
      if (r.statusCode === 409) studio.markPublishConflict();
      if (r.success) {
        studio.setEpisodeStatus("published");
        if (seriesId > 0) {
          invalidateApiCache(`author/series/${seriesId}/episodes`);
        }
      }
      setPublishMessage(
        r.success
          ? tr("Episode published successfully!", "Episode berhasil diterbitkan.")
          : friendlyModernError(
              r,
              tr(
                "Episode not published yet. Check all fields and try again.",
                "Episode belum diterbitkan. Periksa isian dan coba lagi.",
              ),
            ),
      );
      setPublishConfirm(false);
    } catch (error) {
      setPublishMessage(
        friendlyModernError(
          error,
          tr(
            "Episode not published yet. Check your connection and try again.",
            "Episode belum diterbitkan. Periksa koneksi dan coba lagi.",
          ),
        ),
      );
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
      if (await studio.save() === null) {
        setCloneMessage(
          tr(
            "Save changes to this episode before creating a copy.",
            "Simpan perubahan episode ini sebelum membuat salinan.",
          ),
        );
        return;
      }
      const cloneTitle =
        mode === "duplicate"
          ? `${studio.title} (${tr("copy", "salinan")})`
          : `${tr("Next", "Lanjutan")} ${studio.title}`;
      const response = await apiPost<any>("author/episodes/" + episodeId + "/modern-studio/duplicate", {mode, title: cloneTitle});
      if (!response.success || !response.data?.episode_id) {
        setCloneMessage(
          friendlyModernError(
            response,
            tr(
              "Could not create new episode. Your current draft is safe; please try again.",
              "Episode baru belum dibuat. Draf saat ini tetap aman; coba lagi.",
            ),
          ),
        );
        return;
      }
      if (seriesId > 0) invalidateApiCache(`author/series/${seriesId}/episodes`);
      router.push("/author/episodes/" + response.data.episode_id + "/modern-studio?seriesId=" + (response.data.series_id || seriesId));
    } catch (error) {
      setCloneMessage(
        friendlyModernError(
          error,
          tr(
            "Could not create new episode. Your current draft is safe; please try again.",
            "Episode baru belum dibuat. Draf saat ini tetap aman; coba lagi.",
          ),
        ),
      );
    } finally { studioAction.current = false; setCloning(false); }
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
                router.push(
                  seriesId > 0
                    ? "/author/series/" + seriesId + "/episodes"
                    : "/author/series",
                )
              }
            >
              <ArrowLeft size={15} />
              {tr("Episodes", "Episode")}
            </button>
            <div className="flex items-center gap-2 mt-2">
              <div className="flex items-center -space-x-1">
                <AppIcon appKey="whatsapp" size={20} />
                <AppIcon appKey="instagram" size={20} />
                <AppIcon appKey="notes" size={20} />
                <AppIcon appKey="phone" size={20} />
              </div>
              <p className={s.eyebrow} style={{ margin: 0 }}>{tr("AltVerse / Modern Studio", "Altverse / Studio Modern")}</p>
            </div>
            <h1 className={s.heading} style={{ display: "flex", alignItems: "center", gap: "0.5rem", flexWrap: "wrap" }}>
              <span>{studio.title || tr("Space for your story", "Ruang untuk ceritamu")}</span>
              <span
                style={{
                  fontSize: "0.6875rem",
                  fontWeight: 700,
                  textTransform: "uppercase",
                  letterSpacing: "0.04em",
                  padding: "0.15rem 0.55rem",
                  borderRadius: "999px",
                  background: studio.episodeStatus === "published" ? "rgba(16, 185, 129, 0.16)" : "rgba(245, 158, 11, 0.16)",
                  color: studio.episodeStatus === "published" ? "#059669" : "#d97706",
                  border: studio.episodeStatus === "published" ? "1px solid rgba(16, 185, 129, 0.35)" : "1px solid rgba(245, 158, 11, 0.35)",
                }}
              >
                {studio.episodeStatus === "published"
                  ? tr("Published", "Terbit")
                  : tr("Draft", "Draf")}
              </span>
            </h1>
            <p className={s.status} role="status" aria-live="polite">
              {msg(studio.status)}
              {studio.revision > 0 ? (locale === "id" ? " · Revisi " : " · Revision ") + studio.revision : ""}
            </p>
          </div>
          <div className={s.actions}>
            <button
              className={s.icon}
              aria-label={tr("Undo", "Urungkan")}
              title={tr("Undo", "Urungkan")}
              disabled={!studio.canUndo || studio.saving || publishing || cloning}
              onClick={studio.undo}
            >
              <Undo2 size={17} />
            </button>
            <button
              className={s.icon}
              aria-label={tr("Redo", "Ulangi perubahan")}
              title={tr("Redo", "Ulangi perubahan")}
              disabled={!studio.canRedo || studio.saving || publishing || cloning}
              onClick={studio.redo}
            >
              <Redo2 size={17} />
            </button>
            <AIStoryPartner episodeId={episodeId} seriesId={seriesId} mode="modern" disabled={!doc || cloning || publishing || studio.saving || Boolean(studio.recovery) || studio.conflict} beforeAI={async () => (await studio.save()) !== null} adoptAfterAI={studio.reloadFromAI} hasLocalChanges={studio.hasLocalChanges} target={selected ? {id:selected,label:String(doc?.script.flow.scenes.find((scene:Record<string,unknown>)=>scene.id===selected)?.title||tr("Active scene", "Adegan aktif"))} : undefined} />
            <button className={s.button} disabled={!doc || cloning || publishing || studio.saving} onClick={() => void cloneEpisode("duplicate")}>{tr("Duplicate episode", "Duplikat episode")}</button>
            <button className={s.button} disabled={!doc || cloning || publishing || studio.saving} onClick={() => void cloneEpisode("continuation")}>{tr("Continuation episode", "Episode lanjutan")}</button>
            <button className={s.button} onClick={backup} disabled={!doc}>
              <Download size={15} />
              {tr("Backup", "Cadangan")}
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
              {studio.saving ? tr("Saving...", "Menyimpan...") : tr("Save", "Simpan")}
            </button>
            {step !== 4 && (
              <button
                className={s.button}
                disabled={!doc || publishing || cloning}
                onClick={() => go(4)}
              >
                {studio.episodeStatus === "published"
                  ? tr("Publish status", "Status terbit")
                  : tr("Publish", "Terbitkan")}
              </button>
            )}
          </div>
        </header>
        <nav className={s.steps} aria-label={tr("Writing steps", "Langkah penulisan")}>
          {stepLabels.map((label, i) => (
            <button
              className={s.step}
              key={steps[i]}
              aria-current={step === i ? "step" : undefined}
              onClick={() => go(i)}
            >
              <span>0{i + 1}</span>
              {label}
            </button>
          ))}
        </nav>
        {cloneMessage && <div role="alert" className={s.notice}><p>{msg(cloneMessage)}</p>{upgradeAction(cloneMessage)}</div>}
        {studio.error && (
          <div role="alert" className={s.notice}>
            <p className={s.error}>{msg(studio.error)}</p>
            {doc && doc.script.flow.scenes.length !== studio.savedSceneCount && (
              <p className={s.muted}>
                {locale === "id"
                  ? `Versi akun tetap menyimpan ${studio.savedSceneCount} adegan terakhir yang valid${studio.revision > 0 ? ` (Revisi ${studio.revision})` : ""}; draf lokalmu (${doc.script.flow.scenes.length} adegan) tetap aman di perangkat.`
                  : `Your account still keeps the last ${studio.savedSceneCount} valid scenes${studio.revision > 0 ? ` (Revision ${studio.revision})` : ""}; your local draft (${doc.script.flow.scenes.length} scenes) remains safe on this device.`}
              </p>
            )}
            {isAuthorProRestrictionMessage(studio.error) && upgradeAction(studio.error)}
            {!studio.conflict && !isAuthorProRestrictionMessage(studio.error) && (
              <button
                className={s.button}
                onClick={() =>
                  doc ? void studio.save() : window.location.reload()
                }
              >
                {tr("Try again", "Coba lagi")}
              </button>
            )}
          </div>
        )}
        {studio.recovery && (
          <div className={s.notice}>
            <strong>{tr("The draft on this device differs from your account version.", "Draf di perangkat ini berbeda dari versi akun.")}</strong>
            <p>
              {tr("Last modified", "Terakhir diubah")}{" "}
              {new Date(studio.recovery.updatedAt).toLocaleString(locale === "id" ? "id-ID" : "en-US")}.
              {" "}{tr("Autosave is waiting for your choice.", "Penyimpanan otomatis menunggu pilihanmu.")}
            </p>
            <div className={s.actions}>
              <button
                className={s.primary}
                onClick={() => studio.recover(true)}
              >
                {tr("Restore device draft", "Pulihkan draf perangkat")}
              </button>
              <button
                className={s.button}
                onClick={() => studio.recover(false)}
              >
                {tr("Use account version", "Gunakan versi akun")}
              </button>
            </div>
          </div>
        )}
        {studio.conflict && (
          <div className={s.notice}>
            <strong>{tr("Changes from another device were found.", "Perubahan dari perangkat lain ditemukan.")}</strong>
            <p>
              {tr("Download a backup before choosing if you want to keep both versions.", "Unduh cadangan sebelum memilih jika ingin menyimpan kedua versi.")}
            </p>
            <div className={s.actions}>
              <button
                className={s.primary}
                onClick={() => void studio.resolveConflict(true)}
              >
                {tr("Save this device's version", "Simpan versi perangkat ini")}
              </button>
              <button
                className={s.button}
                onClick={() => void studio.resolveConflict(false)}
              >
                {tr("Load account version", "Muat versi akun")}
              </button>
            </div>
          </div>
        )}
        {studio.loading ? (
          <div className={s.empty}>
            {tr("Loading episode draft, including characters and app contents...", "Memuat draf episode, termasuk karakter dan isi aplikasi...")}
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
                {tr("Preview", "Pratinjau")}
              </button>
            </div>
            <div className={step === 3 ? s.fullTry : s.layout}>
              <div
                className={mobilePreview ? s.hideMobile : undefined}
                inert={Boolean(studio.recovery) || studio.conflict || ((publishing || cloning) && step < 3)}
              >
                {step === 0 && (
                  <div className="space-y-4"><DetailEditor document={doc} onChange={studio.change} /><EpisodeMusicPanel episodeId={episodeId} />
                    <section className={s.panel} aria-label={tr("Story from another site", "Cerita dari situs lain")}>
                      <h2>{tr("Story from another site", "Cerita dari situs lain")}</h2>
                      <p className={s.muted}>{tr("This studio builds interactive stories on AltVerse. For a story hosted on another website, create an external link episode. The source will be reviewed before publishing. Photo, video, and article URLs inside scenes are only story content.", "Studio ini membuat cerita interaktif di Altverse. Untuk cerita yang sudah ada di situs lain, buat episode tautan eksternal. Sumber akan diperiksa sebelum dapat diterbitkan. URL foto, video, dan artikel di dalam adegan hanya menjadi isi cerita.")}</p>
                      <button className={s.button} disabled={studio.saving || publishing} onClick={async () => { if (await studio.save() !== null) router.push(`/author/series/${seriesId}/episodes?newSource=external`); }}>{tr("Create external link episode", "Buat episode tautan eksternal")}</button>
                    </section>
                  </div>
                )}{" "}
                {step === 1 && (
                  <CastEditor
                    document={doc}
                    onChange={studio.change}
                    onOpenCastImport={
                      seriesId > 0 ? () => setShowCastImportModal(true) : undefined
                    }
                  />
                )}{" "}
                {step === 2 && (
                  <>
                    <div className={s.tabs}>
                      <button
                        className={s.button}
                        aria-pressed={writeTab === "scenes"}
                        onClick={() => setWriteTab("scenes")}
                      >
                        {tr("Scenes & branches", "Adegan & cabang")}
                      </button>
                      <button
                        className={s.button}
                        aria-pressed={writeTab === "apps"}
                        onClick={() => setWriteTab("apps")}
                      >
                        {tr("App contents", "Isi aplikasi")}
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
                    {tr("Test from the lock screen to the end of the story. Choices here are separate from reader progress.", "Coba dari layar terkunci sampai akhir cerita. Pilihan di sini terpisah dari progres pembaca.")}
                    <div className={s.actions}>
                      <button
                        className={s.button}
                        onClick={() => setTestKey((k) => k + 1)}
                      >
                        {tr("Restart test read", "Mulai ulang coba baca")}
                      </button>
                      <button className={s.button} onClick={() => go(2)}>
                        {tr("Back to writing", "Kembali menulis")}
                      </button>
                    </div>
                  </div>
                )}
                {step === 4 && (
                  <div className={s.panel + " " + s.publish}>
                    <p className={s.eyebrow}>{tr("Before sharing", "Sebelum dibagikan")}</p>
                    <h2>{tr("Ready for readers?", "Siap dibaca orang lain?")}</h2>
                    <p className={s.muted}>
                      {tr("Check your flow and media. Your draft remains private until you publish it.", "Periksa alur dan media. Draf tetap pribadi sampai kamu menerbitkannya.")}
                    </p>
                    <div className={s.card}>
                      <p>
                        <Check size={15} /> {doc.script.flow.scenes.length}{" "}
                        {tr("scenes", "adegan")} · {characterList(doc.phone).length} {tr("characters", "karakter")} ·{" "}
                        <strong>
                          {studio.episodeStatus === "published"
                            ? tr("Status: Published", "Status: Terbit")
                            : tr("Status: Draft", "Status: Draf")}
                        </strong>
                      </p>
                      <p className={s.muted}>
                        {tested
                          ? tr("Preview was opened in this session. Make sure you test all branches.", "Pratinjau sudah dibuka dalam sesi ini. Pastikan semua cabang dicoba.")
                          : tr("Open the Test read step to check your story.", "Buka langkah Coba baca untuk memeriksa cerita.")}
                      </p>
                    </div>
                    {issues.length ? (
                      <ul className={s.error}>
                        {issues.map((issue, i) => (
                          <li key={i}><span>{msg(issue.message)}</span><button className={s.button} onClick={()=>repair(issue)}>{tr("Fix", "Perbaiki")}: {msg(issue.action)}</button></li>
                        ))}
                      </ul>
                    ) : (
                      <p className={s.muted}>
                        {tr("Story structure is ready. Check content and media via Test read.", "Struktur cerita siap. Periksa isi dan media melalui Coba baca.")}
                      </p>
                    )}
                    <button
                      className={s.primary}
                      disabled={
                        issues.length > 0 || studio.saving || publishing || cloning
                      }
                      onClick={() => setPublishConfirm(true)}
                    >
                      {studio.episodeStatus === "published"
                        ? tr("Update published episode", "Perbarui episode terbit")
                        : tr("Publish episode", "Terbitkan episode")}
                    </button>
                    {publishMessage && (
                      <div role="status" className={s.notice}>
                        <p>{msg(publishMessage)}</p>
                        {upgradeAction(publishMessage)}
                      </div>
                    )}
                    {publishConfirm && (
                      <dialog
                        ref={openPublicationDialog}
                        aria-label={tr("Confirm publish", "Konfirmasi terbitkan")}
                        className={s.publicationDialog}
                        onCancel={(event) => {
                          event.preventDefault();
                          if (!publishing) setPublishConfirm(false);
                        }}
                      >
                        <strong>{tr("Publish this episode?", "Terbitkan episode ini?")}</strong>
                        <p>
                          {tr("This episode will become available according to your series settings and reader access.", "Episode akan tersedia sesuai pengaturan seri dan akses pembaca.")}
                        </p>
                        <div className={s.actions}>
                          <button
                            className={s.primary}
                            disabled={publishing || cloning || studio.saving || issues.length > 0}
                            onClick={() => void publish()}
                          >
                            {publishing ? tr("Publishing...", "Menerbitkan...") : tr("Yes, publish", "Ya, terbitkan")}
                          </button>
                          <button
                            className={s.button}
                            disabled={publishing}
                            onClick={() => setPublishConfirm(false)}
                          >
                            {tr("Cancel", "Batal")}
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
                aria-label={tr("Phone preview", "Pratinjau HP")}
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
                {tr("Previous", "Sebelumnya")}
              </button>
              <button
                className={s.primary}
                disabled={step === 4}
                onClick={() => go(step + 1)}
              >
                {step === 2 ? tr("Test read", "Coba baca") : tr("Next", "Lanjut")}
              </button>
            </footer>
          </>
        ) : null}
        {doc && seriesId > 0 && (
          <UnifiedCastImportModal
            open={showCastImportModal}
            onClose={() => setShowCastImportModal(false)}
            mode="modern"
            themeVariant="editorial"
            seriesId={seriesId}
            currentModernCharacters={characterList(doc.phone)}
            onImportedModern={(mergedCharacters) => {
              studio.change({
                ...doc,
                phone: replaceCharacters(doc.phone, mergedCharacters),
              });
            }}
          />
        )}
      </div>
    </AppShell>
  );
}
