"use client";
import { useCallback, useEffect, useRef, useState } from "react";
import { apiGet, apiPut } from "@/lib/api-client";
import { friendlyModernError, modernIssues } from "@/lib/modern-feedback";
import {
  localModernKey,
  modernSnapshot,
  normalizeModernDocument,
  readModernRecovery,
  type ModernDocument,
} from "@/lib/modern-document";
export function useModernDocument(
  episodeId: number,
  userId: string | number | undefined,
) {
  const [document, setDocument] = useState<ModernDocument | null>(null);
  const [revision, setRevision] = useState(0);
  const [savedSceneCount, setSavedSceneCount] = useState(0);
  const [episodeStatus, setEpisodeStatus] = useState<string>("draft");
  const [seriesId, setSeriesId] = useState(0);
  const [title, setTitle] = useState("");
  const [status, setStatus] = useState("Memuat draf...");
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(true);
  const [recovery, setRecovery] =
    useState<ReturnType<typeof readModernRecovery>>(null);
  const [conflict, setConflict] = useState(false);
  const [saving, setSaving] = useState(false);
  const [history, setHistory] = useState<ModernDocument[]>([]);
  const [future, setFuture] = useState<ModernDocument[]>([]);
  const current = useRef<ModernDocument | null>(null);
  const revisionRef = useRef(0);
  const saved = useRef("");
  const busy = useRef(false);
  const generation = useRef(0);
  const key = userId ? localModernKey(userId, episodeId) : "";
  const store = useCallback(
    (d: ModernDocument) => {
      if (!key) return;
      try {
        localStorage.setItem(
          key,
          JSON.stringify({
            document: d,
            revision: revisionRef.current,
            updatedAt: new Date().toISOString(),
          }),
        );
      } catch {
        setError(
          "Penyimpanan lokal penuh. Simpan ke akun atau unduh cadangan sebelum menutup.",
        );
      }
    },
    [key],
  );
  const change = useCallback(
    (d: ModernDocument) => {
      if (current.current)
        setHistory((h) => [...h.slice(-24), current.current!]);
      setFuture([]);
      current.current = d;
      setDocument(d);
      store(d);
      setStatus("Perubahan disimpan di perangkat");
      setError("");
    },
    [store],
  );
  useEffect(() => {
    if (!userId || !episodeId) return;
    const run = ++generation.current;
    setLoading(true);
    setDocument(null);
    current.current = null;
    setRecovery(null);
    setConflict(false);
    setSaving(false);
    setError("");
    void (async () => {
      try {
        const [res, ep] = await Promise.all([
          apiGet<any>(
            "author/episodes/" + episodeId + "/modern-studio",
            undefined,
            { forceRefresh: true },
          ),
          apiGet<any>("author/episodes/" + episodeId, undefined, {
            forceRefresh: true,
          }),
        ]);
        if (run !== generation.current) return;
        if (!res.success || !res.data?.document) throw res;
        const d = normalizeModernDocument(res.data.document);
        const rev = Number(res.data.revision || 0);
        revisionRef.current = rev;
        setRevision(rev);
        setSavedSceneCount(Array.isArray(d.script?.flow?.scenes) ? d.script.flow.scenes.length : 0);
        setEpisodeStatus(String(ep.data?.episode?.status || ep.data?.status || res.data?.status || "draft").toLowerCase());
        saved.current = modernSnapshot(d);
        current.current = d;
        setDocument(d);
        setSeriesId(
          Number(
            res.data.series_id ||
              ep.data?.episode?.series_id ||
              ep.data?.series_id ||
              0,
          ),
        );
        setTitle(
          ep.data?.episode?.title ||
            ep.data?.title ||
            res.data.episode_title ||
            "Episode",
        );
        const local = readModernRecovery(localStorage.getItem(key));
        if (
          local &&
          modernSnapshot(normalizeModernDocument(local.document)) !==
            saved.current
        ) {
          setRecovery(local);
          setStatus("Draf di perangkat menunggu dipilih");
        } else {
          setStatus("Tersimpan di akun");
        }
        setHistory([]);
        setFuture([]);
      } catch (e) {
        if (run === generation.current)
          setError(friendlyModernError(e,"Draf belum dapat dibuka. Muat ulang halaman; draf di perangkat tetap tersedia."));
      } finally {
        if (run === generation.current) setLoading(false);
      }
    })();
    return () => {
      generation.current++;
    };
  }, [episodeId, userId, key]);
  const save = useCallback(async (forPublish = false): Promise<number | null> => {
    const d = current.current;
    if (!d || busy.current || recovery || conflict) return null;
    const issues = modernIssues(d, forPublish);
    if (issues.length) {
      setError(issues[0].message);
      setStatus(forPublish
        ? "Lengkapi cerita sebelum menerbitkan"
        : "Draf lokal tersimpan; lengkapi isian untuk sinkron");
      return null;
    }
    const snapshot = modernSnapshot(d);
    // A revision-zero document may still be a legacy episode. Save it to the
    // Modern Studio endpoint first so publishing has an exact draft revision.
    if (snapshot === saved.current && (!forPublish || revisionRef.current > 0)) {
      return revisionRef.current;
    }
    busy.current = true;
    setSaving(true);
    setStatus("Menyimpan ke akun...");
    const run = generation.current;
    try {
      const res = await apiPut<any>(
        "author/episodes/" + episodeId + "/modern-studio",
        { document: d, expected_revision: revisionRef.current },
      );
      if (run !== generation.current) return null;
      if (!res.success) {
        if (res.statusCode === 409) setConflict(true);
        throw res;
      }
      const remote = await apiGet<any>(
        "author/episodes/" + episodeId + "/modern-studio",
        undefined,
        { forceRefresh: true },
      );
      if (run !== generation.current) return null;
      if (!remote.success) throw remote;
      const nextRevision = Number(remote.data?.revision);
      const writtenRevision = Number(res.data?.revision);
      if (nextRevision > writtenRevision) {
        setConflict(true);
        throw { statusCode: 409 };
      }
      if (!remote.data?.document || !Number.isSafeInteger(nextRevision) || nextRevision !== writtenRevision) {
        throw new Error("Simpan belum terkonfirmasi.");
      }
      const confirmed = normalizeModernDocument(remote.data.document);
      revisionRef.current = nextRevision;
      setRevision(revisionRef.current);
      setSavedSceneCount(Array.isArray(confirmed.script?.flow?.scenes) ? confirmed.script.flow.scenes.length : 0);
      saved.current = modernSnapshot(confirmed);
      if (modernSnapshot(current.current!) === snapshot) {
        current.current = confirmed;
        setDocument(confirmed);
        localStorage.removeItem(key);
        setStatus("Tersimpan di akun");
      } else {
        store(current.current!);
        setStatus("Menyimpan perubahan berikutnya...");
        setError("");
        return null;
      }
      const savedIssue = forPublish ? modernIssues(confirmed, true)[0] : undefined;
      if (savedIssue) {
        setError(savedIssue.message);
        return null;
      }
      setError("");
      return nextRevision;
    } catch (e) {
      if (run === generation.current) {
        setError(friendlyModernError(e));
        setStatus("Draf aman di perangkat; sinkron belum selesai");
      }
      return null;
    } finally {
      busy.current = false;
      if (run === generation.current) setSaving(false);
    }
  }, [episodeId, recovery, conflict, key, store]);
  const markPublishConflict = () => {
    setConflict(true);
    setStatus("Versi draf di akun telah berubah");
  };
  useEffect(() => {
    if (
      !document ||
      loading ||
      recovery ||
      conflict ||
      error ||
      modernSnapshot(document) === saved.current
    )
      return;
    const timer = setTimeout(() => {
      void save();
    }, 1200);
    return () => clearTimeout(timer);
  }, [document, loading, recovery, conflict, error, save, saving]);
  useEffect(() => {
    const warn = (e: BeforeUnloadEvent) => {
      if (
        current.current &&
        modernSnapshot(current.current) !== saved.current
      ) {
        e.preventDefault();
        e.returnValue = "";
      }
    };
    window.addEventListener("beforeunload", warn);
    return () => window.removeEventListener("beforeunload", warn);
  }, []);
  const recover = (useLocal: boolean) => {
    if (useLocal && recovery) {
      const d = normalizeModernDocument(recovery.document);
      current.current = d;
      setDocument(d);
      store(d);
    } else localStorage.removeItem(key);
    setRecovery(null);
    setStatus(useLocal ? "Draf perangkat dipulihkan" : "Versi akun dipilih");
  };
  const resolveConflict = async (useLocal: boolean) => {
    const run = generation.current;
    const before = current.current ? modernSnapshot(current.current) : "";
    const res = await apiGet<any>(
      "author/episodes/" + episodeId + "/modern-studio",
      undefined,
      { forceRefresh: true, allowStaleFallback: false },
    );
    if (run !== generation.current) return;
    if (!res.success || !res.data?.document) {
      setError(friendlyModernError(res));
      return;
    }
    if (!useLocal && (!current.current || modernSnapshot(current.current) !== before)) {
      setConflict(true);
      setError("Draf lokal berubah saat versi akun dimuat. Tulisan terbaru tetap disimpan di perangkat; periksa kedua versi kembali.");
      return;
    }
    const nextRevision = Number(res.data.revision);
    if (!Number.isSafeInteger(nextRevision) || nextRevision < revisionRef.current) {
      setError("Versi akun belum dapat dipastikan. Coba muat lagi; draf di perangkat tetap aman.");
      return;
    }
    revisionRef.current = nextRevision;
    setRevision(revisionRef.current);
    const d = normalizeModernDocument(res.data.document);
    setSavedSceneCount(Array.isArray(d.script?.flow?.scenes) ? d.script.flow.scenes.length : 0);
    saved.current = modernSnapshot(d);
    if (!useLocal) {
      current.current = d;
      setDocument(d);
      localStorage.removeItem(key);
    } else if (current.current) store(current.current);
    setConflict(false);
    setError("");
    setStatus(
      useLocal ? "Versi perangkat dipilih; siap disimpan" : "Versi akun dimuat",
    );
  };
  const undo = () => {
    const prev = history.at(-1);
    if (!prev || !current.current) return;
    setFuture((f) => [current.current!, ...f]);
    setHistory((h) => h.slice(0, -1));
    current.current = prev;
    setDocument(prev);
    store(prev);
    setError("");
  };
  const redo = () => {
    const next = future[0];
    if (!next || !current.current) return;
    setHistory((h) => [...h, current.current!]);
    setFuture((f) => f.slice(1));
    current.current = next;
    setDocument(next);
    store(next);
    setError("");
  };
  const hasLocalChanges = () => Boolean(current.current && modernSnapshot(current.current) !== saved.current);
  const reloadFromAI = async (): Promise<boolean> => {
    if (!current.current || busy.current || recovery || conflict || hasLocalChanges()) {
      setConflict(true); setError("Draf lokal berubah. Periksa pilihan versi sebelum memuat hasil AI dari akun."); return false;
    }
    const before = modernSnapshot(current.current), run = generation.current;
    const response = await apiGet<any>("author/episodes/" + episodeId + "/modern-studio", undefined, { forceRefresh: true, allowStaleFallback: false });
    if (run !== generation.current) return false;
    if (!response.success || !response.data?.document) { setError(friendlyModernError(response)); return false; }
    if (!current.current || modernSnapshot(current.current) !== before) { setConflict(true); setError("Draf lokal berubah saat hasil AI dimuat. Tulisanmu tetap disimpan di perangkat."); return false; }
    const next = normalizeModernDocument(response.data.document), nextRevision = Number(response.data.revision);
    if (!Number.isSafeInteger(nextRevision) || nextRevision < revisionRef.current) { setConflict(true); return false; }
    current.current = next; saved.current = modernSnapshot(next); revisionRef.current = nextRevision;
    setSavedSceneCount(Array.isArray(next.script?.flow?.scenes) ? next.script.flow.scenes.length : 0);
    setDocument(next); setRevision(nextRevision); setHistory([]); setFuture([]); setError("");
    localStorage.removeItem(key); setStatus("Draf AI terkonfirmasi di akun; pembatalan tersedia melalui Teman AI"); return true;
  };
  return {
    document,
    change,
    save,
    revision,
    savedSceneCount,
    episodeStatus,
    setEpisodeStatus,
    title,
    seriesId,
    status,
    error,
    loading,
    recovery,
    recover,
    conflict,
    resolveConflict,
    markPublishConflict,
    saving,
    undo,
    redo,
    canUndo: history.length > 0,
    canRedo: future.length > 0,
    hasLocalChanges,
    reloadFromAI,
  };
}
