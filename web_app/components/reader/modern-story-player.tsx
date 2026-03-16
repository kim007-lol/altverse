"use client";
import React, { useEffect, useMemo, useRef, useState } from "react";
import {
  ArrowLeft,
  Battery,
  ChevronRight,
  Home,
  Lock,
  RotateCcw,
  Signal,
  SlidersHorizontal,
  Wifi,
  X,
} from "lucide-react";
import {
  apiGet,
  apiPost,
  apiPut,
  resolveMediaUrl,
  safeCssUrl,
} from "@/lib/api-client";
import { AU_APPS, minuteToClock } from "@/lib/au-schema";
import { useAuthStore } from "@/lib/auth-store";
import { useLanguageStore } from "@/lib/language-store";
import {
  normalizeModernDocument,
  type ModernRecord,
} from "@/lib/modern-document";
import {
  acceptModernGate,
  activeModernScene,
  chooseModernFlow,
  hasModernText,
  initialModernFlow,
  isModernOwnerSender,
  modernAppStatus,
  modernPhotoChoices,
  modernPhotoUrl,
  modernScenePhoto,
  modernSpeaker,
  resolveUnlockedNoteContent,
  resolvedModernEnding,
  restoreModernFlow,
  sceneMessages,
  stepModernFlow,
  type ModernFlowState,
} from "@/lib/modern-flow";
import { AppIcon } from "./app-icons";
import s from "./modern-story-player.module.css";

type Props = {
  phoneConfig: any;
  auScript: any;
  seriesId?: number;
  episodeId?: number;
  isTestRig?: boolean;
  modernPasscodeRequired?: boolean;
  fullScreen?: boolean;
  episodeTitle?: string;
  onBack?: () => void;
  onReaderDocumentLoaded?: (doc: any) => void;
};
export function ModernStoryPlayer({
  phoneConfig,
  auScript,
  seriesId = 0,
  episodeId = 0,
  isTestRig = false,
  episodeTitle,
  modernPasscodeRequired = false,
  onBack,
  onReaderDocumentLoaded,
}: Props) {
  const viewerId = useAuthStore((state) => state.user?.id || "guest");
  const isId = useLanguageStore((state) => state.locale) === "id";
  const key =
    "altverse_modern_graph_" + viewerId + "_" + seriesId + "_" + episodeId;
  const inputSignature = JSON.stringify([phoneConfig, auScript]);
  const activeInput = useRef({ key, signature: inputSignature });
  activeInput.current = { key, signature: inputSignature };
  const [verification, setVerification] = useState<{
    key: string;
    sourceSignature: string;
    document: ModernRecord;
  } | null>(null);
  const verifiedDocument = verification?.key === key &&
    (verification.sourceSignature === inputSignature ||
      JSON.stringify([verification.document.phone, verification.document.script]) === inputSignature)
    ? verification.document
    : null;
  const pinVerificationInFlight = useRef(false);
  const needsDocument = !isTestRig &&
    (modernPasscodeRequired || (phoneConfig?.has_passcode === true && !Object.keys(auScript || {}).length));
  const hasReaderDocument = !needsDocument || verifiedDocument !== null;
  const signature = JSON.stringify([phoneConfig, auScript, verifiedDocument]);
  const doc = useMemo(
    () => normalizeModernDocument(verifiedDocument ?? { phone: phoneConfig, script: auScript }),
    [signature],
  );
  const device = doc.phone.device || {};
  const apps = doc.phone.apps || {};
  const home = device.home_screen || {};
  const weatherTemperature = [apps.weather?.temperature, device.weather_temp].find(value => value !== null && value !== undefined && String(value).trim() !== "");
  const pin = String(device.passcode || "");
  const hasPin = Boolean(doc.phone.has_passcode || device.has_passcode || pin);
  const revision = Number(doc.script.revision || doc.phone.revision || 0);
  const [flow, setFlow] = useState<ModernFlowState>(() =>
    initialModernFlow(doc),
  );
  const [currentScreen, setScreen] = useState("lockscreen");
  const screen = !hasReaderDocument && !["lockscreen", "passcode"].includes(currentScreen)
    ? "lockscreen"
    : currentScreen;
  const [app, setApp] = useState("chat");
  const [detail, setDetail] = useState<ModernRecord | null>(null);
  const [verifiedUnlocked, setUnlocked] = useState(!hasPin);
  const unlocked = hasReaderDocument && verifiedUnlocked;
  const [pinInput, setPinInput] = useState("");
  const [error, setError] = useState("");
  const [appNotice, setAppNotice] = useState("");
  const progressIdentity = key + ":" + revision;
  const [hydratedIdentity, setHydratedIdentity] = useState("");
  const hydrated = hydratedIdentity === progressIdentity;
  const [overlay, setOverlay] = useState("");
  const [notifications, setNotifications] = useState(true);
  const [text, setText] = useState("");
  const [noteCode, setNoteCode] = useState("");
  const [openedNotes, setOpenedNotes] = useState<string[]>([]);
  const [writtenNotes, setWrittenNotes] = useState<ModernRecord[]>([]);
  const [posts, setPosts] = useState<ModernRecord[]>([]);
  const [sentMail, setSentMail] = useState<ModernRecord[]>([]);
  const [readerName, setReaderName] = useState("Kamu");
  const [acceptedCall, setAcceptedCall] = useState(false);
  const [draftText, setDraftText] = useState("");
  const [mailFolder, setMailFolder] = useState("inbox");
  const [appSearch, setAppSearch] = useState("");
  const [selectedDay, setSelectedDay] = useState(0);
  const [selectedPhoto, setSelectedPhoto] = useState<ModernRecord | null>(null);
  const [waiting, setWaiting] = useState(false);
  const stepTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const [dark, setDark] = useState(device.appearance !== "light");
  const [volume, setVolume] = useState(0.7);
  const [brightness, setBrightness] = useState(1);
  const [wifi, setWifi] = useState(true);
  const [airplane, setAirplane] = useState(false);
  const [confirmReset, setConfirmReset] = useState(false);
  const [pendingChoice, setPendingChoice] = useState<number | null>(null);
  const [choiceDraft, setChoiceDraft] = useState("");
  const [callExpanded,setCallExpanded]=useState(false);
  const [callSeconds,setCallSeconds]=useState(0);
  const [guidedTyped,setGuidedTyped]=useState(0);
  const contentRef = useRef<HTMLDivElement>(null);
  const baseScene = activeModernScene(doc, flow);
  const mailRows: ModernRecord[] = Array.isArray(apps.mail) ? apps.mail : Array.isArray(apps.mail?.messages) ? apps.mail.messages : [];
  const scene = baseScene?.type === "mail" ? {...baseScene,mail:{...(mailRows.find(m=>m.id===baseScene.mail_id)||{}),...baseScene.mail,direction:baseScene.mail?.direction||baseScene.action||"receive"}} : baseScene;
  const lines = sceneMessages(scene);
  const doneMessages = flow.message_index >= lines.length;
  const choice = Boolean(
    scene?.choices?.length || ["choice", "reply_choices"].includes(scene?.type),
  );
  const gateDone = Boolean(scene && flow.gate_accepted.includes(scene.id));
  const guidedPlayback = doc.script.flow?.playback !== "manual";
  const ending = resolvedModernEnding(doc, flow);
  const interpolate = (v: any) =>
    String(v ?? "").replace(/{{(?:reader_name|name)}}/gi, readerName);
  useEffect(() => {
    if (isTestRig) return;
    // Runtime actions belong to the current reader and published revision.
    // The progress loader below restores only that identity's matching state.
    setFlow(initialModernFlow(doc));
    setScreen(verifiedDocument ? "home" : "lockscreen");
    setUnlocked(Boolean(verifiedDocument || !hasPin));
    setDetail(null);
    setOpenedNotes([]);
    setWrittenNotes([]);
    setPosts([]);
    setSentMail([]);
    setReaderName("Kamu");
    setPinInput("");
    setError("");
  }, [key, revision, isTestRig]);
  useEffect(() => {
    let cancelled = false;
    setHydratedIdentity("");
    if (!hasReaderDocument) return;
    const apply = (raw: any) => {
      if (cancelled) return;
      if (raw && (!raw.revision || raw.revision === revision)) {
        setFlow(restoreModernFlow(doc, raw.flow_state));
        const runtimeApps = raw.flow_state?.apps || {};
        const restoredUnlocked = Boolean(verifiedDocument || raw.pin_unlocked || !hasPin);
        const savedScreen = raw.screen || raw.phone_screen;
        if (restoredUnlocked && savedScreen && savedScreen !== "passcode" && savedScreen !== "lockscreen")
          setScreen(savedScreen);
        setUnlocked(restoredUnlocked);
        setOpenedNotes(raw.opened_notes || runtimeApps.opened_notes || []);
        setWrittenNotes(raw.written_notes || runtimeApps.written_notes || []);
        setPosts(raw.posts || runtimeApps.posts || []);
        setSentMail(raw.sent_mail || runtimeApps.sent_mail || []);
        setReaderName(raw.reader_name || raw.flow_state?.reader_name || "Kamu");
      } else setFlow(initialModernFlow(doc));
      setHydratedIdentity(progressIdentity);
    };
    if (isTestRig) {
      apply(null);
      return;
    }
    try {
      const raw = localStorage.getItem(key);
      if (raw) {
        apply(JSON.parse(raw));
        return;
      }
      if (viewerId !== "guest" && seriesId && episodeId) {
        void apiGet<any>(
          "reader/series/" +
            seriesId +
            "/episodes/" +
            episodeId +
            "/au-progress?by=id",
          undefined,
          { forceRefresh: true },
        )
          .then((r) => apply(r.success ? r.data?.au_state : null))
          .catch(() => apply(null));
      } else apply(null);
    } catch {
      apply(null);
    }
    return () => {
      cancelled = true;
    };
  }, [key, revision, isTestRig, hasReaderDocument]);
  useEffect(() => {
    if (isTestRig) setDark(device.appearance !== "light");
  }, [isTestRig, device.appearance]);
  useEffect(() => {
    if (!isTestRig) return;
    setFlow((previous) =>
      doc.script.flow.scenes.some(
        (s: ModernRecord) => s.id === previous.scene_id,
      )
        ? previous
        : initialModernFlow(doc),
    );
  }, [isTestRig, doc.script.flow]);
  useEffect(() => {
    if (!isTestRig) return;
    setFlow(initialModernFlow(doc));
    setScreen("lockscreen");
    setUnlocked(!hasPin);
    setPinInput("");
    setPosts([]);
    setWrittenNotes([]);
    setSentMail([]);
    setOpenedNotes([]);
    setDark(device.appearance !== "light");
  }, [isTestRig, key, pin, hasPin]);
  useEffect(() => {
    if (!hydrated || isTestRig || !hasReaderDocument) return;
    const allScenes = Array.isArray(doc.script.flow?.scenes)
      ? doc.script.flow.scenes
      : [];
    const totalScenes = Math.max(1, allScenes.length);
    const currentSceneIdx = allScenes.findIndex(
      (sc: ModernRecord) => sc.id === flow.scene_id,
    );
    const progressPercent = flow.finished
      ? 100
      : Math.min(
          99,
          Math.max(
            5,
            Math.round(
              (((currentSceneIdx >= 0 ? currentSceneIdx : 0) + 1) /
                totalScenes) *
                100,
            ),
          ),
        );
    const state = {
      revision,
      progress_percent: progressPercent,
      flow_state: {
        ...flow,
        apps: {
          opened_notes: openedNotes,
          written_notes: writtenNotes,
          posts,
          sent_mail: sentMail,
        },
        reader_name: readerName,
      },
      screen,
      phone_screen: screen,
      pin_unlocked: unlocked,
      opened_notes: openedNotes,
      written_notes: writtenNotes,
      posts,
      sent_mail: sentMail,
      reader_name: readerName,
    };
    try {
      localStorage.setItem(key, JSON.stringify(state));
    } catch {}
    const timer = setTimeout(() => {
      if (viewerId !== "guest" && seriesId && episodeId)
        void apiPut(
          "reader/series/" +
            seriesId +
            "/episodes/" +
            episodeId +
            "/au-progress?by=id",
          { mode: "modern", ...state },
        ).catch(() => {});
    }, 1200);
    return () => clearTimeout(timer);
  }, [
    flow,
    screen,
    unlocked,
    openedNotes,
    writtenNotes,
    posts,
    sentMail,
    readerName,
    key,
    revision,
    hydrated,
    isTestRig,
    seriesId,
    episodeId,
  ]);
  useEffect(() => {
    setPendingChoice(null);
    setChoiceDraft("");
    setGuidedTyped(0);setCallExpanded(false);setCallSeconds(0);
    setSelectedPhoto(null);
    setAcceptedCall(false);
    setText(scene?.post_text || scene?.note_text || scene?.mail?.body || "");
    setError("");
    setNoteCode("");
  }, [scene?.id]);
  useEffect(() => {
    contentRef.current?.scrollTo({
      top: contentRef.current.scrollHeight,
      behavior: "auto",
    });
  }, [flow.history.length, draftText]);
  useEffect(() => {
    const nextLine =
      flow.pending_target !== null
        ? flow.responses[0]
        : lines[flow.message_index];
    const drafts = nextLine?.drafts || [];
    if (!drafts.length) {
      setDraftText("");
      return;
    }
    let i = 0;
    setDraftText(interpolate(drafts[0]));
    const timer = setInterval(() => {
      i++;
      setDraftText(i < drafts.length ? interpolate(drafts[i]) : "");
      if (i >= drafts.length) clearInterval(timer);
    }, 850);
    return () => clearInterval(timer);
  }, [scene?.id, flow.message_index, flow.responses.length]);
  const open = (id: string) => {
    const access = modernAppStatus(doc.phone, id);
    if (access !== "active") {
      setAppNotice(access === "locked" ? appLabel(id) + " terkunci." : "Aplikasi ini disembunyikan.");
      return;
    }
    setAppNotice("");
    setApp(id);
    setDetail(null);
    setScreen("app");
    setError("");
    setAppSearch("");
    setSelectedDay(0);
  };
  const goStory = () => {
    setAppNotice("");
    setNotifications(false);
    setScreen("story");
    setDetail(null);
  };
  const advance = () => {
    if (waiting) return;
    const line =
      flow.pending_target !== null
        ? flow.responses[0]
        : lines[flow.message_index];
    const delay = Math.min(30000, Math.max(0, Number(line?.delay_ms || 0)));
    if (delay) {
      setWaiting(true);
      stepTimer.current = setTimeout(() => {
        setFlow((old) => stepModernFlow(doc, old));
        setWaiting(false);
      }, delay);
    } else setFlow((old) => stepModernFlow(doc, old));
  };
  useEffect(
    () => () => {
      if (stepTimer.current) clearTimeout(stepTimer.current);
    },
    [],
  );
  const accept = (value: string) => {
    const isId = (globalThis as Record<string, unknown>).__altverse_locale === "id";
    const next = acceptModernGate(doc, flow, value);
    if (next === flow) {
      setError(isId ? "Pilihan belum cocok. Periksa kembali petunjuk cerita." : "Choice does not match yet. Check the story clues again.");
      return false;
    }
    setFlow(next);
    setError("");
    return true;
  };
  const verify = async (candidate: string) => {
    const isId = (globalThis as Record<string, unknown>).__altverse_locale === "id";
    if (!hasPin || (isTestRig && candidate === pin)) {
      setUnlocked(true);
      setScreen("home");
      setPinInput("");
      return;
    }
    if (isTestRig) {
      setError(isId ? "PIN belum cocok." : "Incorrect PIN.");
      setPinInput("");
      return;
    }
    if (pinVerificationInFlight.current || !seriesId || !episodeId) return;
    pinVerificationInFlight.current = true;
    const requestKey = key;
    const requestSignature = inputSignature;
    try {
      const r = await apiPost<any>(
        "reader/series/" + seriesId + "/verify-passcode",
        { passcode: candidate, episode_id: episodeId },
      );
      const readerDocument = r.data?.reader_document;
      if (activeInput.current.key !== requestKey || activeInput.current.signature !== requestSignature) return;
      const completeDocument = readerDocument?.phone && readerDocument?.script;
      if (r.success && r.data?.valid && (completeDocument || !needsDocument)) {
        if (completeDocument) {
          setVerification({ key: requestKey, sourceSignature: requestSignature, document: readerDocument });
          setFlow(initialModernFlow(normalizeModernDocument(readerDocument)));
          onReaderDocumentLoaded?.(readerDocument);
        }
        setUnlocked(true);
        setScreen("home");
        setError("");
        setPinInput("");
      } else {
        setError(r.success && !r.data?.valid
          ? (isId ? "PIN belum cocok. Periksa petunjuk lalu coba lagi." : "Incorrect PIN. Check the clue and try again.")
          : (isId ? "Cerita belum berhasil dimuat. Coba lagi." : "Unable to load story. Please try again."));
        setPinInput("");
      }
    } catch {
      setError(isId ? "Cerita gagal dimuat. Periksa koneksi lalu coba lagi." : "Failed to load story. Check your connection and try again.");
      setPinInput("");
    } finally {
      pinVerificationInFlight.current = false;
    }
  };
  const reset = () => {
    if (stepTimer.current) clearTimeout(stepTimer.current);
    setWaiting(false);
    setFlow(initialModernFlow(doc));
    setScreen("lockscreen");
    setUnlocked(!hasPin);
    setPinInput("");
    setOpenedNotes([]);
    setWrittenNotes([]);
    setPosts([]);
    setSentMail([]);
    setConfirmReset(false);
    setNotifications(true);
  };
  const rows = (items: any): ModernRecord[] =>
    Array.isArray(items)
      ? items.map((x: any) =>
          typeof x === "string" ? { title: x, text: x } : x,
        )
      : [];
  const gallery = modernPhotoChoices(doc);
  const photoUrl = modernPhotoUrl;
  const noteItems = rows(apps.notes).concat(writtenNotes);
  const xPosts = rows(apps.social?.posts).concat(posts);
  const inbox = mailRows.concat(sentMail);
  const allowed = (id: string) => modernAppStatus(doc.phone, id) !== "hidden";
  const locked = (id: string) => modernAppStatus(doc.phone, id) === "locked";
  const homeApps = (home.apps || []).filter(allowed);
  const dockApps = (home.dock || []).filter(allowed);
  const icon = (id: string) =>
    id === "chat" ? device.chat_app || "whatsapp" : id === "social" ? "x" : id;
  const appLabel = (id: string) =>
    id === "chat"
      ? AU_APPS[device.chat_app || "whatsapp"] || "Chat"
      : AU_APPS[id] || id;
  const button = (
    label: string,
    action: () => void,
    primary = false,
    disabled = false,
  ) => (
    <button
      className={s.action + (primary ? " " + s.primary : "")}
      onClick={action}
      disabled={disabled}
    >
      {label}
    </button>
  );
  const empty = (label = "Belum ada isi di aplikasi ini.") => (
    <div className={s.empty}>{label}</div>
  );
  const media = (url: string, kind = "image") =>
    url ? (
      kind === "audio" ? (
        <audio
          controls
          src={resolveMediaUrl(url)}
          onVolumeChange={(e) => setVolume(e.currentTarget.volume)}
        />
      ) : kind === "video" ? (
        <video className={s.media} controls src={resolveMediaUrl(url)} />
      ) : (
        <img
          className={s.media}
          src={resolveMediaUrl(url)}
          alt="Media cerita"
        />
      )
    ) : (
      <p className={s.banner}>
        Media belum tersedia. Transkrip atau teks cerita tetap bisa dibaca.
      </p>
    );
  const renderStory = () => {
    if (flow.finished) {
      const presentation = ending?.presentation || doc.script.flow?.ending_presentation || "message";
      const targetContent = ["note", "notes"].includes(presentation)
        ? noteItems.find((item) => item.id === ending?.target)
        : presentation === "instagram"
          ? rows(apps.instagram?.posts).find((item) => item.id === ending?.target)
          : undefined;
      return (
        <div className={s.note}>
          <small>
            {["note","notes"].includes(presentation)
              ? "Catatan penutup"
              : presentation === "instagram"
                ? "Postingan penutup"
                : "Akhir cerita"}{" "}
            · {flow.points} poin
          </small>
          {ending?.target && !["note", "notes", "instagram"].includes(presentation) && (
            <p className={s.banner}>{modernSpeaker(doc, ending.target)}</p>
          )}
          <h3>{ending?.title || scene?.title || "Cerita selesai"}</h3>
          <p>
            {interpolate(
              ending?.summary ||
                scene?.text ||
                "Sampai di sini kisah episode ini.",
            )}
          </p>
          {rows(ending?.lines).map((line: any, i) => (
            <p key={i}>{Array.isArray(line) ? line.join(": ") : line.text}</p>
          ))}
          {targetContent && <section aria-label={presentation === "instagram" ? "Postingan penutup" : "Catatan penutup"}>
            <h4>{targetContent.title || targetContent.name || targetContent.username || "Penutup cerita"}</h4>
            <p>{interpolate(targetContent.body || targetContent.text || targetContent.caption || "")}</p>
            {photoUrl(targetContent) && media(photoUrl(targetContent))}
            {targetContent.video_url && media(targetContent.video_url, "video")}
          </section>}
          {button("Kembali ke ponsel", () => setScreen("home"))}
          {button("Baca ulang", () => setConfirmReset(true))}
        </div>
      );
    }
    if (!scene)
      return empty(
        "Belum ada adegan. Tambahkan cerita untuk mencobanya di sini.",
      );
    return (
      <>
        {scene.atmosphere?.transition_text && (
          <p className={s.banner}>
            {interpolate(scene.atmosphere.transition_text)}
          </p>
        )}
        {flow.history.map((line, i) => (
          <div
            className={s.bubble}
            data-me={isModernOwnerSender(doc, line.sender)}
            key={line.id || i}
          >
            {line.kind === "post_on_x" && <strong>Post X · Terkirim</strong>}
            {line.kind === "note_unlock" && (
              <strong>{line.title || "Catatan terbuka"}</strong>
            )}
            <small>
              {modernSpeaker(doc, line.sender, {
                contact: line.contact || scene.contact,
              })}
              {line.time ? " · " + line.time : ""}
            </small>
            {interpolate(line.text)}
            {line.media_url && media(line.media_url)}
          </div>
        ))}
        {draftText && (
          <div className={s.bubble}>
            <small>Sedang mengetik...</small>
            {draftText}
          </div>
        )}
        {doneMessages &&
          choice &&
          flow.choices[scene.id] === undefined &&
          pendingChoice === null &&
          (scene.choices || []).map((c: ModernRecord, i: number) => (
            <React.Fragment key={scene.id + ":" + i}>
              {button(interpolate(c.text), () => {
                setPendingChoice(i);
                setChoiceDraft(guidedPlayback ? "" : interpolate(c.text));
                setGuidedTyped(0);
              })}
            </React.Fragment>
          ))}
        {doneMessages &&
          choice &&
          pendingChoice !== null &&
          flow.choices[scene.id] === undefined && (
            <div className={s.note}>
              <small>Pilihan pembaca</small>
              <h3>
                {interpolate(scene.choices?.[pendingChoice]?.text || "Balasan")}
              </h3>
              <p className={s.banner}>
                Ketik balasanmu, lalu tekan Kirim. Pilihan tujuan berjalan
                setelah kirim.
              </p>
              <input
                className={s.input}
                aria-label="Balasan pilihan"
                value={choiceDraft}
                onChange={(e) => setChoiceDraft(e.target.value)}
                placeholder="Tulis balasan..."
              />
              <div className={s.virtualKeys}>
                {"QWERTYUIOPASDFGHJKLZXCVBNM".split("").map((key) => (
                  <button
                    type="button"
                    key={key}
                    onClick={() => {const target=interpolate(scene.choices?.[pendingChoice]?.text||"");if(guidedPlayback){const next=Math.min(target.length,guidedTyped+Math.max(1,Math.ceil(target.length/8)));setGuidedTyped(next);setChoiceDraft(target.slice(0,next));}else setChoiceDraft(v=>v+key.toLowerCase());}}
                  >
                    {key}
                  </button>
                ))}
                <button
                  type="button"
                  onClick={() => {const target=interpolate(scene.choices?.[pendingChoice]?.text||"");if(guidedPlayback){const next=Math.min(target.length,guidedTyped+Math.max(1,Math.ceil(target.length/8)));setGuidedTyped(next);setChoiceDraft(target.slice(0,next));}else setChoiceDraft(v=>v+" ");}}
                >
                  Spasi
                </button>
                <button
                  type="button"
                  onClick={() => setChoiceDraft((v) => v.slice(0, -1))}
                >
                  Hapus
                </button>
              </div>
              {button(
                "Kirim balasan",
                () => {
                  const trimmed = choiceDraft.trim();
                  if (!trimmed || pendingChoice === null) return;
                  const chosenIndex = pendingChoice;
                  setPendingChoice(null);
                  setChoiceDraft("");
                  setFlow((st) => chooseModernFlow(doc, st, chosenIndex, trimmed));
                },
                true,
                !choiceDraft.trim(),
              )}
            </div>
          )}
        {doneMessages && !gateDone && scene.type === "send_photo" && (
          <>
            <p className={s.banner}>Galeri · pilih foto lalu pratinjau penerima sebelum mengirim.</p>
            {!selectedPhoto ? <div className={s.photos}>
              {modernPhotoChoices(doc, scene).map((p, i) => <button key={p.id || i} onClick={() => setSelectedPhoto(p)}>
                {media(photoUrl(p))}<span>{p.title || p.caption || "Foto " + (i + 1)}</span>
              </button>)}
            </div> : <div className={s.note}>
              <h3>Pratinjau kirim</h3><p className={s.muted}>Kepada {modernSpeaker(doc, scene.contact || "them", scene)}</p>
              {media(photoUrl(selectedPhoto))}<p>{selectedPhoto.title || selectedPhoto.caption || "Foto terpilih"}</p>
              <div className={s.actions}><button className={s.action} onClick={() => setSelectedPhoto(null)}>Ganti foto</button>{button("Kirim foto", () => { if (accept(photoUrl(selectedPhoto))) { setFlow(st => ({ ...st, history: [...st.history, { id: scene.id + ":photo", sender: "me", text: selectedPhoto.caption || "", media_url: photoUrl(selectedPhoto) }] })); setSelectedPhoto(null); } }, true)}</div>
            </div>}
          </>
        )}
        {doneMessages &&
          ["photo", "image", "open_instagram"].includes(scene.type) &&
          media(modernScenePhoto(scene))}
        {doneMessages && !gateDone && ["call", "incoming_call", "facetime"].includes(scene.type) && !callExpanded && <div className={s.callBanner}><span className={s.avatar}>{modernSpeaker(doc,scene.contact||"them",scene).slice(0,1)}</span><span><strong>{modernSpeaker(doc,scene.contact||"them",scene)}</strong><small>Panggilan {scene.type==='facetime'?'video':'suara'}</small></span><button aria-label="Buka panggilan" onClick={()=>setCallExpanded(true)}>Buka</button><button aria-label="Terima panggilan dari banner" onClick={()=>{setCallExpanded(true);setAcceptedCall(true);}}>Terima</button></div>}
        {doneMessages &&
          !gateDone && callExpanded &&
          ["call", "incoming_call", "facetime"].includes(scene.type) && (
            <div className={s.note}>
              <h3>{modernSpeaker(doc, scene.contact || "them", scene)}</h3>
              <p>{acceptedCall ? String(Math.floor(callSeconds/60)).padStart(2,"0")+":"+String(callSeconds%60).padStart(2,"0") : "Panggilan masuk"}</p>
              {acceptedCall ? (
                <>
                  {hasModernText(scene.video_url) && media(scene.video_url, "video")}
                  {hasModernText(scene.audio_url) && media(scene.audio_url, "audio")}
                  <p>{interpolate([scene.transcript, scene.text, scene.dialogue, scene.content].find(hasModernText))}</p>
                  {button(
                    "Selesai mendengarkan",
                    () => accept("accepted"),
                    true,
                  )}
                </>
              ) : (
                <>
                  {button(
                    "Terima panggilan",
                    () => setAcceptedCall(true),
                    true,
                  )}
                  {button("Tolak dan baca transkrip", () => {
                    setFlow((st) => ({
                      ...st,
                      history: [
                        ...st.history,
                        {
                          id: scene.id + ":declined",
                          sender: scene.contact || "them",
                          text: [scene.declined_text, scene.transcript, scene.text, scene.dialogue, scene.content].find(hasModernText) || "Panggilan berakhir.",
                        },
                      ],
                      gate_accepted: [...st.gate_accepted, scene.id],
                    }));
                  })}
                </>
              )}
            </div>
          )}
        {doneMessages &&
          !gateDone &&
          ["post_on_x", "write_note"].includes(scene.type) && (
            <div className={s.note}>
              <h3>
                {scene.type === "write_note" ? "Tulis catatan" : "Tulis post X"}
              </h3>
              <textarea
                className={s.input + " " + s.textarea}
                aria-label="Teks yang akan disimpan"
                value={text}
                onChange={(e) => setText(e.target.value)}
              />
              {button(
                scene.type === "write_note"
                  ? "Simpan catatan"
                  : "Kirim post dalam cerita",
                () => {
                  if (!accept(text)) return;
                  const item = {
                    id: scene.id,
                    title: scene.title || "Catatan",
                    body: text,
                    text,
                    name: device.owner,
                    handle: doc.phone.characters?.owner?.handle,
                  };
                  if (scene.type === "write_note")
                    setWrittenNotes((n) => [
                      ...n.filter((x) => x.id !== scene.id),
                      item,
                    ]);
                  else {
                    setPosts((p) => [
                      ...p.filter((x) => x.id !== scene.id),
                      item,
                    ]);
                    setFlow((st) => ({ ...st, history: [...st.history, { id: scene.id + ":post", sender: "me", text, kind: "post_on_x" }] }));
                  }
                },
                true,
                !text.trim(),
              )}
            </div>
          )}
        {doneMessages && !gateDone && scene.type === "note_unlock" && (
          <div className={s.note}>
            <h3>Buka catatan</h3>
            <input
              className={s.input}
              value={noteCode}
              onChange={(e) => setNoteCode(e.target.value)}
              aria-label="Kata pembuka catatan"
              placeholder="Kata pembuka"
            />
            {button(
              "Buka catatan",
              () => {
                if (accept(noteCode)) {
                  const unlocked = resolveUnlockedNoteContent(doc, scene);
                  setOpenedNotes((x) => [...x, scene.note_id || scene.id]);
                  if (unlocked.body)
                    setWrittenNotes((x) => [
                      ...x.filter((item) => item.id !== (scene.note_id || scene.id)),
                      {
                        id: scene.note_id || scene.id,
                        title: unlocked.title,
                        body: unlocked.body,
                      },
                    ]);
                  setNoteCode("");
                }
              },
              true,
            )}
          </div>
        )}
        {doneMessages && !gateDone && scene.type === "mail" && (
          <div className={s.note}>
            <h3>{scene.mail?.subject || scene.title || "Email"}</h3>
            <small>
              Dari {scene.mail?.from} · Kepada {scene.mail?.to}
            </small>
            {scene.mail?.direction === "send" ? (
              <>
                <textarea
                  className={s.input + " " + s.textarea}
                  aria-label="Isi email cerita"
                  value={text}
                  onChange={(e) => setText(e.target.value)}
                />
                {button(
                  "Kirim dalam cerita",
                  () => {
                    if (accept(text))
                      setSentMail((m) => [
                        ...m.filter((x) => x.id !== scene.id),
                        {
                          ...scene.mail,
                          id: scene.id,
                          body: text,
                          direction: "send",
                        },
                      ]);
                  },
                  true,
                  !text.trim(),
                )}
              </>
            ) : (
              <>
                <p>{scene.mail?.body || scene.text}</p>
                {button("Selesai membaca", () => accept("read"), true)}
              </>
            )}
          </div>
        )}
        {doneMessages &&
          scene.type === "youtube" &&
          media(scene.video_url || scene.audio_url, "video")}
        {doneMessages && scene.type === "bank" && (
          <p className={s.banner}>
            Catatan dunia fiksi. Tidak ada transaksi uang.
          </p>
        )}
        {error && (
          <p role="alert" className={s.error}>
            {error}
          </p>
        )}
      </>
    );
  };
  const list = (items: ModernRecord[], name: string) =>
    items.length
      ? items.map((item, i) => (
          <button
            key={item.id || i}
            className={s.row}
            onClick={() => setDetail(item)}
          >
            <span>
              <strong>
                {item.title ||
                  item.subject ||
                  item.name ||
                  item.city ||
                  item.label ||
                  name + " " + (i + 1)}
              </strong>
              <small>
                {item.text ||
                  item.caption ||
                  item.body ||
                  item.description ||
                  item.time ||
                  item.status}
              </small>
            </span>
            <ChevronRight size={15} />
          </button>
        ))
      : empty();
  const renderApp = () => {
    const data = apps[app] || {};
    if (detail) {
      const locked = detail.locked && !openedNotes.includes(detail.id);
      return (
        <div className={s.note}>
          <h3>
            {detail.title || detail.subject || detail.name || appLabel(app)}
          </h3>
          {locked ? (
            <>
              <p>Catatan terkunci</p>
              <input
                className={s.input}
                aria-label="Kata pembuka"
                value={noteCode}
                onChange={(e) => setNoteCode(e.target.value)}
              />
              {button("Buka", () => {
                if (
                  noteCode.toLowerCase().trim() ===
                  String(detail.passcode || detail.unlock_code || "")
                    .toLowerCase()
                    .trim()
                ) {
                  setOpenedNotes((x) => [...x, detail.id]);
                  setError("");
                } else setError("Kata pembuka belum cocok.");
              })}
              {error && <p className={s.error}>{error}</p>}
            </>
          ) : (
            <>
              {detail.from && (
                <small>
                  Dari {detail.from} · Kepada {detail.to}
                </small>
              )}
              {detail.date && (
                <small>
                  {detail.date} {detail.time || ""}
                  {detail.all_day ? " · Sepanjang hari" : ""}
                </small>
              )}
              {detail.source && (
                <small>
                  {detail.source} · {detail.category || ""}
                </small>
              )}
              <p>
                {interpolate(
                  detail.body ||
                    detail.text ||
                    detail.caption ||
                    detail.description ||
                    detail.summary ||
                    detail.bio ||
                    detail.address ||
                    "",
                )}
              </p>
              {detail.note && <p className={s.banner}>{detail.note}</p>}
              {photoUrl(detail) && media(photoUrl(detail))}
              {detail.audio_url && media(detail.audio_url, "audio")}
              {detail.video_url && media(detail.video_url, "video")}
              {detail.conversation &&
                detail.conversation.map((line: ModernRecord, i: number) => (
                  <div
                    className={s.bubble}
                    data-me={line.sender === "me"}
                    key={i}
                  >
                    <small>{modernSpeaker(doc, line.sender)}</small>
                    {interpolate(line.text)}
                  </div>
                ))}
            </>
          )}
        </div>
      );
    }
    if (["chat", "whatsapp", "imessage", "line", "kakao"].includes(app)) {
      const chat = apps[app] || apps.chat || {};
      const selectedChat = app === "chat" ? device.chat_app || "whatsapp" : app;
      const archive = (lines: ModernRecord[]) =>
        (lines || []).filter((line) => !line.app || line.app === selectedChat);
      const secondary = device.secondary_chat_app;
      return (
        <>
          {secondary && (
            <div className={s.segment}>
              <button onClick={() => open(device.chat_app || "chat")}>
                {AU_APPS[device.chat_app || "whatsapp"]}
              </button>
              <button onClick={() => open(secondary)}>
                {AU_APPS[secondary]}
              </button>
            </div>
          )}
          {button(
            flow.finished ? "Lihat akhir cerita" : "Lanjutkan cerita",
            goStory,
            true,
          )}
          {list(
            [
              {
                id: "today",
                title: "Hari ini",
                conversation: archive(chat.today || []),
              },
              {
                id: "history",
                title: "Riwayat percakapan",
                conversation: archive(chat.history || []),
              },
              ...Object.entries(chat.conversations || {}).map(
                ([id, conversation]) => ({
                  id,
                  title: modernSpeaker(doc, id),
                  conversation: archive(conversation as ModernRecord[]),
                }),
              ),
            ],
            "Percakapan",
          )}
        </>
      );
    }
    if (app === "notes") return list(noteItems, "Catatan");
    if (app === "mail") {
      const filtered = inbox.filter(
        (m) =>
          (mailFolder === "sent"
            ? m.direction === "send"
            : m.direction !== "send") &&
          JSON.stringify(m).toLowerCase().includes(appSearch.toLowerCase()),
      );
      return (
        <>
          <div className={s.mailTitle}>
            <h2>{mailFolder === "sent" ? "Terkirim" : "Kotak masuk"}</h2>
            <small>{filtered.length} pesan</small>
          </div>
          <div className={s.segment}>
            <button
              aria-pressed={mailFolder === "inbox"}
              onClick={() => setMailFolder("inbox")}
            >
              Masuk
            </button>
            <button
              aria-pressed={mailFolder === "sent"}
              onClick={() => setMailFolder("sent")}
            >
              Terkirim
            </button>
          </div>
          <input
            className={s.input}
            aria-label="Cari email"
            placeholder="Cari email"
            value={appSearch}
            onChange={(e) => setAppSearch(e.target.value)}
          />
          {filtered.length
            ? filtered.map((m, i) => (
                <button
                  className={s.mailRow}
                  key={m.id || i}
                  onClick={() => setDetail(m)}
                >
                  <span className={s.unread} data-unread={m.unread !== false} />
                  <div>
                    <strong>
                      {mailFolder === "sent" ? m.to : m.from || "Pengirim"}
                    </strong>
                    <time>{m.date || ""}</time>
                    <b>{m.subject || "Tanpa subjek"}</b>
                    <p>{m.body || ""}</p>
                  </div>
                  <ChevronRight size={13} />
                </button>
              ))
            : empty("Tidak ada email dalam folder ini.")}
        </>
      );
    }
    if (app === "photos")
      return gallery.length ? (
        <div className={s.photos}>
          {gallery.map((p, i) => (
            <button key={p.id || i} onClick={() => setDetail(p)}>
              {media(photoUrl(p))}
              <span>{p.title || p.caption || "Foto " + (i + 1)}</span>
            </button>
          ))}
        </div>
      ) : (
        empty()
      );
    if (["social", "instagram", "tiktok"].includes(app)) {
      const items = app === "social" ? xPosts : rows(data.posts);
      const stories = app === "instagram" ? rows(data.stories) : [];
      const reels = app === "instagram" ? rows(data.reels) : [];
      return (
        <>
          {(data.name || data.username) && (
            <div className={s.note}>
              <h3>{data.name || data.username}</h3>
              <p>{data.bio}</p>
            </div>
          )}
          {stories.length > 0 && <section aria-label="Instagram Stories">
            <h3>Stories</h3>
            {list(stories, "Story")}
          </section>}
          {items.length
            ? items.map((p, i) => (
                <article key={p.id || i} className={s.post}>
                  <button
                    className={s.row}
                    onClick={() =>
                      setDetail(
                        rows(data.profiles).find(
                          (x) => x.handle === p.handle,
                        ) || {
                          ...p,
                          body:
                            p.bio ||
                            "Profil " + (p.name || p.username || device.owner),
                        },
                      )
                    }
                  >
                    <strong>
                      {p.name || p.username || p.handle || device.owner}
                    </strong>
                  </button>
                  <p>{interpolate(p.text || p.caption)}</p>
                  {photoUrl(p) && media(photoUrl(p))}
                  {p.video_url && media(p.video_url, "video")}
                  <small>{p.date || ""}</small>
                </article>
              ))
            : !stories.length && !reels.length && empty()}
          {reels.length > 0 && <section aria-label="Instagram Reels">
            <h3>Reels</h3>
            {list(reels, "Reel")}
          </section>}
        </>
      );
    }
    if (app === "weather")
      return (
        <div className={s.weather}>
          <header>
            <p>{data.city || device.city || "Kota cerita"}</p>
            <strong>{weatherTemperature === undefined ? "Suhu belum diatur" : `${weatherTemperature}°`}</strong>
            <p>{data.condition || device.weather_cond}</p>
            <small>
              Tertinggi {data.high ?? "--"}° · Terendah {data.low ?? "--"}°
            </small>
          </header>
          {data.summary && <p className={s.weatherCard}>{data.summary}</p>}
          <div className={s.hourly}>
            {rows(data.hourly).map((h, i) => (
              <div key={i}>
                <small>{h.time || h.hour}</small>
                <span>{h.condition || "Cuaca"}</span>
                <strong>{h.temperature ?? "--"}°</strong>
              </div>
            ))}
          </div>
          <div className={s.weatherCard}>
            <h4>Prakiraan harian</h4>
            {rows(data.daily).map((d, i) => (
              <div className={s.forecast} key={i}>
                <span>{d.date || d.day}</span>
                <small>{d.condition}</small>
                <span>
                  {d.low ?? d.temperature ?? "--"}° /{" "}
                  {d.high ?? d.temperature ?? "--"}°
                </span>
              </div>
            ))}
          </div>
          <div className={s.weatherMetrics}>
            {[
              ["Terasa seperti", data.feels_like, "°"],
              ["Kelembapan", data.humidity, "%"],
              ["Angin", data.wind, " km/j"],
              ["Indeks UV", data.uv, ""],
              ["Hujan", data.precipitation, "%"],
              ["Terbit", data.sunrise, ""],
              ["Terbenam", data.sunset, ""],
            ].map(([label, value, suffix]) => (
              <div className={s.weatherCard} key={String(label)}>
                <small>{label}</small>
                <strong>
                  {value ?? "--"}
                  {suffix}
                </strong>
              </div>
            ))}
          </div>
        </div>
      );
    if (app === "calendar") {
      const base = /^\d{4}-\d{2}/.test(device.start_date || "")
        ? new Date(device.start_date + "T12:00:00")
        : new Date(2026, 10, 16);
      const year = Number(data.year) || base.getFullYear();
      const month = Math.min(
        12,
        Math.max(1, Number(data.month) || base.getMonth() + 1),
      );
      const first = new Date(year, month - 1, 1);
      const count = new Date(year, month, 0).getDate();
      const events = rows(data.events);
      const dayEvents = selectedDay
        ? events.filter(
            (e) => Number(String(e.date || "").slice(-2)) === selectedDay,
          )
        : events;
      return (
        <>
          <header className={s.calendarTitle}>
            <small>{year}</small>
            <h2>{first.toLocaleDateString("id-ID", { month: "long" })}</h2>
          </header>
          <div className={s.monthGrid}>
            {["M", "S", "S", "R", "K", "J", "S"].map((x, i) => (
              <small key={"h" + i}>{x}</small>
            ))}
            {Array.from({ length: first.getDay() }, (_, i) => (
              <span key={"empty" + i} />
            ))}
            {Array.from({ length: count }, (_, i) => {
              const n = i + 1;
              const has = events.some(
                (e) => Number(String(e.date || "").slice(-2)) === n,
              );
              return (
                <button
                  key={n}
                  aria-pressed={selectedDay === n}
                  aria-label={"Tanggal " + n}
                  onClick={() => setSelectedDay(n)}
                >
                  {n}
                  <i data-event={has} />
                </button>
              );
            })}
          </div>
          <h4>
            {selectedDay ? "Agenda tanggal " + selectedDay : "Semua agenda"}
          </h4>
          {list(dayEvents, "Acara")}
        </>
      );
    }
    if (app === "clock")
      return (
        <>
          <h2>{minuteToClock(device.start_minute || 0)}</h2>
          {list(rows(data.alarms), "Alarm")}
          {list(rows(data.world_clocks), "Jam dunia")}
        </>
      );
    if (app === "journal")
      return (
        <>
          <h2 className={s.appHeading}>Journal</h2>
          {list(rows(data.entries), "Catatan harian")}
        </>
      );
    if (app === "voice")
      return (
        <>
          <h2 className={s.appHeading}>Memo suara</h2>
          {list(rows(data.memos), "Rekaman")}
        </>
      );
    if (app === "music")
      return (
        <>
          <h2 className={s.appHeading}>{data.title || "Musik"}</h2>
          <p className={s.banner}>{data.note}</p>
          {rows(data.tracks).length
            ? rows(data.tracks).map((track, i) => (
                <button
                  key={track.id || i}
                  className={s.row}
                  onClick={() => setDetail(track)}
                >
                  {track.image_url ? (
                    <img
                      className={s.trackCover}
                      src={resolveMediaUrl(track.image_url)}
                      alt="Cover lagu"
                    />
                  ) : (
                    <div className={s.trackCover}>♪</div>
                  )}
                  <span>
                    <strong>{track.title || "Lagu"}</strong>
                    <small>{track.artist || "Artis cerita"}</small>
                  </span>
                  <small>{track.duration || ""}</small>
                  <ChevronRight size={14} />
                </button>
              ))
            : empty("Belum ada lagu.")}
        </>
      );
    if (app === "maps")
      return (
        <>
          <p className={s.banner}>Lokasi dalam cerita</p>
          {list(rows(data.places), "Tempat")}
          {list(rows(data.recents), "Riwayat")}
        </>
      );
    if (app === "browser") {
      const articles = rows(data.articles).filter((a) =>
        JSON.stringify(a).toLowerCase().includes(appSearch.toLowerCase()),
      );
      return (
        <>
          <div className={s.addressBar}>
            <Lock size={13} />
            <input
              aria-label="Cari bacaan cerita"
              placeholder="Cari bacaan dalam cerita"
              value={appSearch}
              onChange={(e) => setAppSearch(e.target.value)}
            />
          </div>
          <h2 className={s.appHeading}>Daftar bacaan</h2>
          {articles.map((a, i) => (
            <button
              className={s.articleCard}
              key={a.id || i}
              onClick={() => setDetail(a)}
            >
              {a.image_url && (
                <img
                  src={resolveMediaUrl(a.image_url)}
                  alt="Ilustrasi artikel"
                />
              )}
              <small>
                {a.category || a.type || "Bacaan"} ·{" "}
                {a.source || "Arsip cerita"}
              </small>
              <strong>{a.title || "Artikel"}</strong>
              <p>{a.summary || a.note || ""}</p>
              <time>{a.date || ""}</time>
            </button>
          ))}
          {!articles.length && empty("Tidak ada bacaan yang cocok.")}
          <h4>Pencarian terakhir</h4>
          {(data.searches || []).map((q: string, i: number) => (
            <button className={s.row} key={i} onClick={() => setAppSearch(q)}>
              {q}
            </button>
          ))}
        </>
      );
    }
    if (app === "phone" || app === "facetime")
      return (
        <>
          <h2 className={s.appHeading}>Terbaru</h2>
          {rows(data.calls).map((call, i) => (
            <button
              key={call.id || i}
              className={s.row}
              onClick={() => setDetail(call)}
            >
              <span className={s.callGlyph}>↗</span>
              <span>
                <strong
                  style={{
                    color: call.status === "missed" ? "#e05858" : undefined,
                  }}
                >
                  {call.name || "Panggilan"}
                </strong>
                <small>
                  {call.status || "Panggilan suara"}{" "}
                  {call.duration ? "· " + call.duration : ""}
                </small>
              </span>
              <small>{call.time || ""}</small>
            </button>
          ))}
        </>
      );
    if (app === "camera")
      return (
        <>
          {media(data.photo)}
          {button("Ambil foto dalam cerita", () =>
            data.photo
              ? setDetail({ title: "Foto kamera", image_url: data.photo })
              : setError("Penulis belum menyiapkan foto kamera."),
          )}
          {data.video_asset && media(data.video_asset, "video")}
          {error && <p className={s.error}>{error}</p>}
        </>
      );
    if (app === "settings")
      return (
        <>
          <label className={s.row}>
            <span>Tampilan gelap</span>
            <input
              type="checkbox"
              checked={dark}
              onChange={(e) => setDark(e.target.checked)}
            />
          </label>
          {device.allow_reader_name && (
            <label>
              Nama pembaca
              <input
                className={s.input}
                value={readerName}
                onChange={(e) => setReaderName(e.target.value)}
              />
            </label>
          )}
          {button("Kunci ponsel", () => {
            setScreen("lockscreen");
            setUnlocked(!hasPin);
          })}
        </>
      );
    if (app === "youtube") return list([...rows(data.videos), ...rows(data.posts)], "Video");
    if (app === "shopee") return list(rows(data.orders), "Paket");
    if (app === "wallet" || app === "bank")
      return (
        <>
          <p className={s.banner}>
            Simulasi fiksi. Tanpa transaksi uang atau pembayaran.
          </p>
          {data.name && <h2>{data.name}</h2>}
          {data.balance !== undefined && data.balance !== "" && <p>Saldo fiksi: {String(data.balance)}</p>}
          {list([...rows(data.items), ...rows(data.transactions)], "Catatan")}
        </>
      );
    return list(rows(data.items), "Konten");
  };
  useEffect(() => {
    if (!guidedPlayback || screen !== "story" || !scene || flow.finished || waiting || pendingChoice !== null) return;
    const currentLine = flow.pending_target !== null ? flow.responses[0] : lines[flow.message_index];
    if (currentLine && !isModernOwnerSender(doc, currentLine.sender)) {
      const timer = setTimeout(() => setFlow(old => stepModernFlow(doc, old)), Math.min(30000, Math.max(700, Number(currentLine.delay_ms || 0))));
      return () => clearTimeout(timer);
    }
  }, [guidedPlayback, screen, scene?.id, flow.message_index, flow.responses.length, flow.pending_target, flow.finished, waiting, pendingChoice]);

  useEffect(()=>{if(!acceptedCall)return;const timer=setInterval(()=>setCallSeconds(s=>s+1),1000);return()=>clearInterval(timer);},[acceptedCall]);
  const advanceDisabled =
    doneMessages &&
    ((choice &&
      (flow.choices[scene?.id || ""] === undefined ||
        pendingChoice !== null)) ||
      ([
        "send_photo",
        "post_on_x",
        "write_note",
        "note_unlock",
        "mail",
        "call",
        "incoming_call",
        "facetime",
      ].includes(scene?.type) &&
        !gateDone));
  return (
    <div
      className={s.host}
      data-dark={dark}
      data-frame={device.frame || "iphone"}
      data-screen={screen}
    >
      <div className={s.outerbar} role="toolbar" aria-label="Navigasi pembaca">
        <button
          className={s.outerBack}
          aria-label={isTestRig ? "Kembali ke editor" : "Keluar cerita"}
          onClick={onBack || (() => setScreen("home"))}
        >
          <ArrowLeft size={18} aria-hidden="true" />
          <span>{isTestRig ? "Editor" : "Kembali"}</span>
        </button>
        <span className={s.outerTitle} title={episodeTitle || doc.phone.meta?.title || "AU Modern"}>
          {episodeTitle || doc.phone.meta?.title || "AU Modern"}
          <small>{isTestRig ? "Pratinjau pembaca" : "Ponsel cerita"}</small>
        </span>
        <button
          aria-label="Ulang dari awal"
          title="Ulang dari awal"
          onClick={() => setConfirmReset(true)}
        >
          <RotateCcw size={18} aria-hidden="true" />
        </button>
      </div>
      <div className={s.frame}>
        <div
          className={s.screen}
          style={{ filter: "brightness(" + Math.max(0.4, brightness) + ")" }}
        >
          <div
            className={s.wallpaper}
            style={{
              backgroundImage: safeCssUrl(device.wallpapers?.[0]),
              display: ["lockscreen", "passcode", "home"].includes(screen)
                ? "block"
                : "none",
            }}
          />
          <div
            className={
              s.status +
              (["lockscreen", "passcode", "home"].includes(screen)
                ? " " + s.lightStatus
                : "")
            }
          >
            <button
              aria-label="Pusat notifikasi"
              onClick={() => setOverlay("notifications")}
            >
              {minuteToClock(device.start_minute ?? 0)}
            </button>
            <div className={s.island} />
            <button
              className={s.statusRight}
              aria-label="Pusat kontrol"
              onClick={() => setOverlay("controls")}
            >
              <Signal size={12} />
              {wifi && <Wifi size={12} />}
              <Battery size={20} />
            </button>
          </div>
          {screen === "lockscreen" ? (
            <div className={s.lock}>
              <Lock size={19} />
              {device.start_date && <p>{device.start_date}</p>}
              <time>{minuteToClock(device.start_minute ?? 0)}</time>
              <p>{device.owner || "Ponsel cerita"}</p>
              {notifications && (scene || hasPin) && (
                <button
                  className={s.glass + " " + s.notification}
                  onClick={() =>
                    setScreen(hasPin && !unlocked ? "passcode" : "home")
                  }
                >
                  <strong>
                    {scene ? modernSpeaker(doc, scene.contact || "them", scene) : "Cerita menunggu"}
                  </strong>
                  <span>
                    {interpolate(
                      sceneMessages(scene)[0]?.text ||
                        scene?.title ||
                        "Cerita menunggu",
                    )}
                  </span>
                </button>
              )}
              <div className={s.lockBottom}>
                <button
                  className={s.lockButton}
                  onClick={() => setOverlay("controls")}
                  aria-label="Kontrol cepat"
                >
                  <SlidersHorizontal size={19} />
                </button>
                <button
                  className={s.lockButton}
                  onClick={() =>
                    setScreen(hasPin && !unlocked ? "passcode" : "home")
                  }
                >
                  Buka ponsel ↑
                </button>
              </div>
            </div>
          ) : screen === "passcode" ? (
            <div className={s.lock}>
              <h3>Masukkan PIN cerita</h3>
              <p>
                {device.passcode_clue ||
                  doc.phone.passcode_clue ||
                  "Temukan petunjuk di cerita."}
              </p>
              {!isTestRig && <p className={s.muted}>Progres tersimpan di perangkat ini. Masukkan PIN untuk memuat cerita dan melanjutkan bacaanmu.</p>}
              <strong>
                {"●".repeat(pinInput.length)}
                {"○".repeat(
                  Math.max(
                    0,
                    Number(
                      doc.phone.passcode_length ||
                        device.passcode_length ||
                        pin.length ||
                        4,
                    ) - pinInput.length,
                  ),
                )}
              </strong>
              {error && <p>{error}</p>}
              <div className={s.pin}>
                {[
                  "1",
                  "2",
                  "3",
                  "4",
                  "5",
                  "6",
                  "7",
                  "8",
                  "9",
                  "←",
                  "0",
                  "×",
                ].map((n) => (
                  <button
                    key={n}
                    onClick={() => {
                      if (n === "×") {
                        setScreen("lockscreen");
                        return;
                      }
                      if (n === "←") {
                        setPinInput((p) => p.slice(0, -1));
                        return;
                      }
                      if (pinVerificationInFlight.current) return;
                      const val = pinInput + n;
                      setPinInput(val);
                      if (
                        val.length >=
                        Number(
                          doc.phone.passcode_length ||
                            device.passcode_length ||
                            pin.length ||
                            4,
                        )
                      )
                        void verify(val);
                    }}
                  >
                    {n}
                  </button>
                ))}
              </div>
            </div>
          ) : screen === "home" ? (
            <div className={s.home}>
              <div className={s.widgets}>
                {(home.widgets || []).filter((id: string) => allowed(id) && !locked(id)).map((id: string) => (
                  <button
                    key={id}
                    className={s.glass + " " + s.widget}
                    onClick={() => open(id)}
                  >
                    {locked(id) && <Lock size={12} aria-label="Terkunci" />}
                    {id === "weather" ? (
                      <>
                        {device.city || "Cuaca"}
                        <strong>{weatherTemperature === undefined ? "Cuaca" : `${weatherTemperature}°`}</strong>
                        {apps.weather?.condition || device.weather_cond || "Belum diatur"}
                      </>
                    ) : (
                      <>
                        {id === "clock" ? "Jam cerita" : "Kalender"}
                        <strong>
                          {minuteToClock(device.start_minute ?? 0)}
                        </strong>
                        {device.start_date}
                      </>
                    )}
                  </button>
                ))}
              </div>
              <div className={s.apps}>
                {homeApps.map((id: string) => (
                  <button key={id} className={s.app} title={locked(id) ? appLabel(id) + " (terkunci)" : undefined} onClick={() => open(id)}>
                    <AppIcon appKey={icon(id)} size={52} />
                    <span>{locked(id) && <Lock size={10} aria-label="Terkunci" />} {appLabel(id)}</span>
                  </button>
                ))}
              </div>
              <button className={s.search} onClick={goStory}>
                {flow.finished ? "Baca akhir cerita" : "Lanjutkan cerita"}
              </button>
              <div className={s.dock + " " + s.glass}>
                {dockApps.map((id: string) => (
                  <button
                    key={id}
                    className={s.app}
                    aria-label={appLabel(id) + (locked(id) ? " (terkunci)" : "")}
                    onClick={() => open(id)}
                  >
                    <AppIcon appKey={icon(id)} size={51} />
                    {locked(id) && <Lock size={10} aria-hidden="true" />}
                  </button>
                ))}
              </div>
            </div>
          ) : (
            <>
              <div className={s.toolbar}>
                <button
                  aria-label="Kembali"
                  onClick={() => (detail ? setDetail(null) : setScreen("home"))}
                >
                  <ArrowLeft size={19} />
                </button>
                <strong>
                  {screen === "story"
                    ? flow.finished
                      ? ending?.title || scene?.title || "Akhir cerita"
                      : (["chat", "choice", "reply_choices", "linear"].includes(scene?.type)
                          ? scene?.group_name ||
                            (scene?.contact && modernSpeaker(doc, scene.contact, scene))
                          : null) ||
                        scene?.title ||
                        modernSpeaker(doc, scene?.contact || "them", scene)
                    : appLabel(app)}
                  <small>
                    {screen === "story"
                      ? isTestRig
                        ? "Pratinjau · " + flow.points + " poin"
                        : ["chat", "choice", "reply_choices", "linear"].includes(scene?.type)
                          ? AU_APPS[device.chat_app || "imessage"] || "Messages"
                          : "Cerita interaktif"
                      : device.owner || "Ponsel cerita"}
                  </small>
                </strong>
                <button
                  aria-label="Beranda ponsel"
                  onClick={() => setScreen("home")}
                >
                  <Home size={19} />
                </button>
              </div>
              <div
                ref={contentRef}
                className={s.content + " " + s.fade}
                key={screen + app}
              >
                {screen === "story" ? renderStory() : renderApp()}
              </div>
              {screen === "story" && !flow.finished && scene && (
                <div className={s.bottom}>
                  {button(
                    waiting
                      ? "Sedang mengetik..."
                      : !doneMessages
                        ? "Pesan berikutnya"
                        : flow.pending_target !== null
                          ? flow.responses.length
                            ? "Balasan berikutnya"
                            : "Lanjutkan setelah balasan"
                          : advanceDisabled
                            ? "Selesaikan aksi di atas"
                            : "Lanjutkan cerita",
                    advance,
                    true,
                    advanceDisabled || waiting,
                  )}
                </div>
              )}
            </>
          )}
          {appNotice && <p className={s.appNotice} role="status">{appNotice}</p>}
          {!["lockscreen", "passcode"].includes(screen) && (
            <button
              className={s.homebar}
              style={{ color: screen === "home" ? "white" : "var(--p-ink)" }}
              aria-label="Home"
              onClick={() => setScreen("home")}
            />
          )}
          {overlay && (
            <div className={s.overlay}>
              <div className={s.toolbar}>
                <strong>
                  {overlay === "controls" ? "Pusat kontrol" : "Notifikasi"}
                </strong>
                <button aria-label="Tutup panel" onClick={() => setOverlay("")}>
                  <X size={20} />
                </button>
              </div>
              {overlay === "controls" ? (
                <>
                  <div className={s.controlGrid}>
                    <button
                      aria-pressed={wifi}
                      onClick={() => setWifi((v) => !v)}
                    >
                      Wi-Fi {wifi ? (isId ? "aktif" : "on") : (isId ? "mati" : "off")}
                    </button>
                    <button
                      aria-pressed={airplane}
                      onClick={() => setAirplane((v) => !v)}
                    >
                      {isId ? "Mode pesawat" : "Airplane mode"}
                    </button>
                    <button
                      aria-pressed={dark}
                      onClick={() => setDark((v) => !v)}
                    >
                      {isId ? "Tampilan gelap" : "Dark mode"}
                    </button>
                    <button
                      onClick={() => {
                        setOverlay("");
                        open("settings");
                      }}
                    >
                      {isId ? "Pengaturan" : "Settings"}
                    </button>
                  </div>
                  <label>
                    {isId ? "Kecerahan" : "Brightness"}
                    <input
                      aria-label={isId ? "Kecerahan" : "Brightness"}
                      className={s.range}
                      type="range"
                      min="0.4"
                      max="1"
                      step="0.05"
                      value={brightness}
                      onChange={(e) => setBrightness(Number(e.target.value))}
                    />
                  </label>
                  <label>
                    Volume
                    <input
                      aria-label="Volume"
                      className={s.range}
                      type="range"
                      min="0"
                      max="1"
                      step="0.05"
                      value={volume}
                      onChange={(e) => setVolume(Number(e.target.value))}
                    />
                  </label>
                </>
              ) : notifications && scene ? (
                <>
                  {button(
                    scene.title || (isId ? "Lanjutkan cerita" : "Continue story"),
                    () => {
                      setOverlay("");
                      goStory();
                    },
                  )}
                  {button(
                    isId ? "Hapus notifikasi" : "Clear notifications",
                    () => setNotifications(false),
                  )}
                </>
              ) : (
                empty(isId ? "Tidak ada notifikasi." : "No notifications.")
              )}
            </div>
          )}
          {confirmReset && (
            <div
              role="dialog"
              aria-modal="true"
              aria-label={isId ? "Ulangi cerita" : "Restart story"}
              className={s.overlay}
            >
              <h3>
                {isId ? "Ulangi cerita dari awal?" : "Restart story from the beginning?"}
              </h3>
              <p className={s.banner}>
                {isId
                  ? "Pilihan dan isi yang kamu tulis selama membaca akan direset."
                  : "Your choices and text entered while reading will be reset."}
              </p>
              {button(isId ? "Ulangi" : "Restart", reset, true)}
              {button(isId ? "Batal" : "Cancel", () => setConfirmReset(false))}
            </div>
          )}
        </div>
      </div>
      <p className={s.footer}>
        {isId ? "Altverse · Cerita Fiksi" : "Altverse · Fictional Story"}
      </p>
    </div>
  );
}
