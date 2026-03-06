"use client";

import React, { useEffect, useMemo, useRef, useState } from "react";
import Link from "next/link";
import { Download, LogIn, Plus, RotateCcw, Sparkles, Trash2 } from "lucide-react";
import { toast } from "sonner";
import {
  CLASSIC_ASPECT_RATIOS,
  CLASSIC_CHAT_PALETTES,
  CLASSIC_DEFAULT_WATERMARK,
  CLASSIC_FONT_FAMILY,
  CLASSIC_SAFE_INSET,
  captureClassicSlideNode,
  clampWatermarkText,
  getClassicCanvasDimensions,
  type ClassicAspectRatio,
} from "@/lib/classic-render-engine";
import {
  clearLocalClassicDraft,
  createEmptyLocalClassicDraft,
  loadLocalClassicDraft,
  saveLocalClassicDraft,
  type LocalClassicDraft,
} from "@/lib/classic-local-draft";
import { useTranslation } from "@/lib/use-translation";

type PlaygroundSkin = "imessage_glass" | "whatsapp" | "twitter" | "light";

interface ChatLine {
  id: string;
  sender: string;
  text: string;
  time: string;
  isMe: boolean;
}

const DEFAULT_LINES_EN: ChatLine[] = [
  {
    id: "m_1",
    sender: "Haechan",
    text: "Did you really wait at the library until this late?",
    time: "21:14",
    isMe: false,
  },
  {
    id: "m_2",
    sender: "You",
    text: "Because you said you would explain everything tonight.",
    time: "21:15",
    isMe: true,
  },
];

const DEFAULT_LINES_ID: ChatLine[] = [
  {
    id: "m_1",
    sender: "Haechan",
    text: "Kamu beneran nunggu di perpus sampai jam segini?",
    time: "21:14",
    isMe: false,
  },
  {
    id: "m_2",
    sender: "Kamu",
    text: "Soalnya kamu bilang mau jelasin semuanya malam ini.",
    time: "21:15",
    isMe: true,
  },
];

export default function ClassicPlaygroundPage() {
  const { locale, t, tr } = useTranslation();
  const defaultTitle = tr("Rainy Night AU at the Library", "AU Malam Hujan di Perpus");
  const defaultLines = locale === "id" ? DEFAULT_LINES_ID : DEFAULT_LINES_EN;

  const [title, setTitle] = useState(defaultTitle);
  const [contactName, setContactName] = useState("Haechan");
  const [skin, setSkin] = useState<PlaygroundSkin>("imessage_glass");
  const [theme, setTheme] = useState<"light" | "dark">("light");
  const [aspectRatio, setAspectRatio] = useState<ClassicAspectRatio>("4:5");
  const [watermarkText, setWatermarkText] = useState(CLASSIC_DEFAULT_WATERMARK);
  const [lines, setLines] = useState<ChatLine[]>(defaultLines);
  const [draftInput, setDraftInput] = useState("");
  const [isMeNext, setIsMeNext] = useState(true);
  const [exporting, setExporting] = useState(false);

  const canvasRef = useRef<HTMLDivElement | null>(null);
  const [cloudTarget, setCloudTarget] = useState<LocalClassicDraft["cloudTarget"]>(undefined);
  const [draftLoaded,setDraftLoaded]=useState(false);
  const restoredDraftRef = useRef(false);
  const initialFormRef = useRef(JSON.stringify({ title, contactName, skin, theme, aspectRatio, watermarkText, lines }));

  useEffect(() => {
    const saved = loadLocalClassicDraft();
    setDraftLoaded(true);
    if (!saved) return;
    restoredDraftRef.current = true;
    setCloudTarget(saved.cloudTarget);
    setTitle(saved.title || defaultTitle);
    setAspectRatio(saved.aspectRatio || "4:5");
    setWatermarkText(saved.watermarkText || CLASSIC_DEFAULT_WATERMARK);
    const firstChar = saved.characters[0];
    if (firstChar?.display_name) setContactName(firstChar.display_name);
    const firstPanel = saved.panels[0];
    if (firstPanel) {
      if (
        firstPanel.skin === "imessage_glass" ||
        firstPanel.skin === "whatsapp" ||
        firstPanel.skin === "twitter" ||
        firstPanel.skin === "light"
      ) {
        setSkin(firstPanel.skin);
      }
      if (firstPanel.theme === "dark" || firstPanel.theme === "light") {
        setTheme(firstPanel.theme);
      }
      const msgs = firstPanel.doc_json?.messages;
      if (Array.isArray(msgs)) {
        setLines(
          msgs.slice(0, 40).map((m, idx) => {
            const row = m as Record<string, unknown>;
            return {
              id: `restored_${idx}`,
              sender: typeof row.sender === "string" ? row.sender : contactName,
              text: typeof row.text === "string" ? row.text : "",
              time: typeof row.time === "string" ? row.time : "21:15",
              isMe: Boolean(row.isMe),
            };
          })
        );
      }
    }
  }, []);

  useEffect(() => {
    if(!draftLoaded)return;
    if (cloudTarget?.seriesId) return;
    // Merely reopening the sample must not recreate a successfully imported draft.
    if (!restoredDraftRef.current && !cloudTarget && initialFormRef.current === JSON.stringify({ title, contactName, skin, theme, aspectRatio, watermarkText, lines })) return;
    const draft: LocalClassicDraft = {
      cloudTarget,
      ...createEmptyLocalClassicDraft(title),
      aspectRatio,
      watermarkText: clampWatermarkText(watermarkText),
      characters: [
        {
          char_key: "c_lead",
          display_name: contactName.trim() || tr("Lead Character", "Tokoh Utama"),
          handle: (contactName.trim() || "character").toLowerCase().replace(/[^a-z0-9_]/g, ""),
          avatar_color: "#6366F1",
          verified_tier: "blue",
        },
      ],
      panels: [
        {
          local_id: "loc_slide_1",
          mode: skin === "twitter" ? "post" : skin === "light" ? "narration" : "chat",
          skin,
          theme,
          aspect_ratio: aspectRatio,
          doc_json: {
            contactId: "c_lead",
            messages: lines.map((l) => ({
              senderId: l.isMe ? "me" : "c_lead",
              sender: l.isMe ? t.classicPlayground.youSender : contactName,
              text: l.text,
              time: l.time,
              isMe: l.isMe,
            })),
          },
        },
      ],
    };
    saveLocalClassicDraft(draft);
  }, [draftLoaded, title, contactName, skin, theme, aspectRatio, watermarkText, lines, cloudTarget]);

  const dims = useMemo(() => getClassicCanvasDimensions(aspectRatio), [aspectRatio]);
  const chatPalette =
    CLASSIC_CHAT_PALETTES[skin === "whatsapp" ? "whatsapp" : "imessage_glass"][theme];

  function addMessage() {
    const clean = draftInput.trim();
    if (!clean) return;
    setLines((prev) => [
      ...prev.slice(-14),
      {
        id: `m_${Date.now()}`,
        sender: isMeNext ? t.classicPlayground.youSender : contactName,
        text: clean.slice(0, 500),
        time: new Date().toLocaleTimeString(locale === "id" ? "id-ID" : "en-US", {
          hour: "2-digit",
          minute: "2-digit",
          hour12: false,
        }),
        isMe: isMeNext,
      },
    ]);
    setDraftInput("");
  }

  async function handleExportSlide() {
    if (!canvasRef.current) return;
    setExporting(true);
    try {
      const captured = await captureClassicSlideNode(canvasRef.current, aspectRatio, {
        backgroundColor: skin === "twitter" ? (theme === "dark" ? "#000000" : "#FFFFFF") : chatPalette.bg,
      });
      const ext = captured.mimeType === "image/webp" ? "webp" : captured.mimeType === "image/jpeg" ? "jpg" : "png";
      const url = URL.createObjectURL(captured.blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = `altverse-classic-${aspectRatio.replace(":", "x")}.${ext}`;
      a.click();
      URL.revokeObjectURL(url);
      toast.success(
        t.classicPlayground.slideExportReadyToast(
          captured.width,
          captured.height,
          Math.round(captured.blob.size / 1024)
        )
      );
    } catch (err) {
      toast.error(err instanceof Error ? err.message : t.classicPlayground.exportSlideFailedToast);
    } finally {
      setExporting(false);
    }
  }

  function handleReset() {
    restoredDraftRef.current = false;
    clearLocalClassicDraft();
    setCloudTarget(undefined);
    setTitle(defaultTitle);
    setContactName("Haechan");
    setSkin("imessage_glass");
    setTheme("light");
    setAspectRatio("4:5");
    setWatermarkText(CLASSIC_DEFAULT_WATERMARK);
    setLines(defaultLines);
    toast.success(t.classicPlayground.draftResetToast);
  }

  return (
    <div className="min-h-screen bg-[#0D0F14] text-slate-100">
      <header className="sticky top-0 z-20 border-b border-white/10 bg-[#0D0F14]/90 backdrop-blur">
        <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-3 px-4 py-3">
          <div className="flex items-center gap-2.5">
            <span className="inline-flex h-8 w-8 items-center justify-center rounded-xl bg-indigo-500/20 text-indigo-300">
              <Sparkles className="h-4 w-4" />
            </span>
            <div>
              <h1 className="text-sm font-semibold text-white">
                {t.classicPlayground.headerTitle}
              </h1>
              <p className="text-xs text-slate-400">
                {t.classicPlayground.headerSubtitle(dims.outputWidth, dims.outputHeight)}
              </p>
            </div>
          </div>

          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={handleReset}
              className="inline-flex items-center gap-1.5 rounded-xl border border-white/10 px-3 py-2 text-xs font-medium text-slate-300 hover:bg-white/5"
            >
              <RotateCcw className="h-3.5 w-3.5" />
              {t.classicPlayground.resetBtn}
            </button>
            <button
              type="button"
              onClick={handleExportSlide}
              disabled={exporting}
              className="inline-flex items-center gap-1.5 rounded-xl border border-indigo-400/40 bg-indigo-500/20 px-3 py-2 text-xs font-semibold text-indigo-200 hover:bg-indigo-500/30 disabled:opacity-50"
            >
              <Download className="h-3.5 w-3.5" />
              {exporting ? t.classicPlayground.rendering : t.classicPlayground.downloadSlideBtn}
            </button>
            <Link
              href="/login?next=%2Fauthor%2Fseries%3Fsync%3Dclassic-playground"
              className="inline-flex items-center gap-1.5 rounded-xl bg-indigo-500 px-3.5 py-2 text-xs font-semibold text-white hover:bg-indigo-400"
            >
              <LogIn className="h-3.5 w-3.5" />
              {t.classicPlayground.saveToAccountBtn}
            </Link>
          </div>
        </div>
      </header>

      {Boolean(cloudTarget?.seriesId) && (
        <p className="mx-auto max-w-6xl px-4 pt-5 text-sm text-indigo-200" role="status">
          {t.classicPlayground.preparedForAccountNotice}
        </p>
      )}
      <main className="mx-auto grid max-w-6xl gap-6 px-4 py-6 lg:grid-cols-[380px_1fr]">
        <fieldset disabled={Boolean(cloudTarget?.seriesId)} className="min-w-0 space-y-4 rounded-2xl border border-white/10 bg-white/[0.03] p-4 disabled:opacity-75">
          <div>
            <label className="mb-1 block text-xs font-medium text-slate-300">
              {t.classicPlayground.draftTitleLabel}
            </label>
            <input
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              maxLength={120}
              className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-sm text-white outline-none focus:border-indigo-400"
            />
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="mb-1 block text-xs font-medium text-slate-300">
                {t.classicPlayground.panelSkinLabel}
              </label>
              <select
                value={skin}
                onChange={(e) => setSkin(e.target.value as PlaygroundSkin)}
                className="w-full rounded-xl border border-white/10 bg-[#151822] px-2.5 py-2 text-xs text-white outline-none focus:border-indigo-400"
              >
                <option value="imessage_glass">iMessage Glass</option>
                <option value="whatsapp">WhatsApp iOS</option>
                <option value="twitter">X / Twitter Post</option>
                <option value="light">Apple Notes</option>
              </select>
            </div>
            <div>
              <label className="mb-1 block text-xs font-medium text-slate-300">
                {t.classicPlayground.carouselRatioLabel}
              </label>
              <select
                value={aspectRatio}
                onChange={(e) => setAspectRatio(e.target.value as ClassicAspectRatio)}
                className="w-full rounded-xl border border-white/10 bg-[#151822] px-2.5 py-2 text-xs text-white outline-none focus:border-indigo-400"
              >
                {Object.values(CLASSIC_ASPECT_RATIOS).map((r) => (
                  <option key={r.ratio} value={r.ratio}>
                    {r.label}
                  </option>
                ))}
              </select>
            </div>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="mb-1 block text-xs font-medium text-slate-300">
                {t.classicPlayground.characterNameLabel}
              </label>
              <input
                value={contactName}
                onChange={(e) => setContactName(e.target.value)}
                maxLength={60}
                className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-xs text-white outline-none focus:border-indigo-400"
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-medium text-slate-300">
                {t.classicPlayground.themeLabel}
              </label>
              <div className="grid grid-cols-2 gap-1.5 rounded-xl border border-white/10 bg-black/30 p-1">
                {(["light", "dark"] as const).map((mode) => (
                  <button
                    key={mode}
                    type="button"
                    onClick={() => setTheme(mode)}
                    className={`rounded-lg py-1.5 text-xs font-medium ${
                      theme === mode ? "bg-indigo-500 text-white" : "text-slate-400 hover:text-white"
                    }`}
                  >
                    {mode === "light" ? tr("Light", "Terang") : tr("Dark", "Gelap")}
                  </button>
                ))}
              </div>
            </div>
          </div>

          <div>
            <label className="mb-1 block text-xs font-medium text-slate-300">
              {t.classicPlayground.watermarkLabel}
            </label>
            <input
              value={watermarkText}
              onChange={(e) => setWatermarkText(e.target.value.slice(0, 48))}
              placeholder={CLASSIC_DEFAULT_WATERMARK}
              className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-xs text-white outline-none focus:border-indigo-400"
            />
          </div>

          <div className="border-t border-white/10 pt-3">
            <div className="mb-2 flex items-center justify-between">
              <span className="text-xs font-medium text-slate-300">{t.classicPlayground.quickDialogueLabel}</span>
              <button
                type="button"
                onClick={() => setIsMeNext((v) => !v)}
                className="rounded-lg bg-white/10 px-2 py-1 text-[11px] font-medium text-slate-200"
              >
                {t.classicPlayground.sideLabelPrefix} {isMeNext ? t.classicPlayground.youRight : `${contactName || t.classicPlayground.characterFallback} ${t.classicPlayground.leftSuffix}`}
              </button>
            </div>
            <div className="flex gap-2">
              <input
                value={draftInput}
                onChange={(e) => setDraftInput(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === "Enter") {
                    e.preventDefault();
                    addMessage();
                  }
                }}
                placeholder={t.classicPlayground.chatInputPlaceholder}
                className="flex-1 rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-xs text-white outline-none focus:border-indigo-400"
              />
              <button
                type="button"
                onClick={addMessage}
                className="inline-flex items-center justify-center rounded-xl bg-indigo-500 px-3 py-2 text-white hover:bg-indigo-400"
                aria-label={t.classicPlayground.addMessageAria}
              >
                <Plus className="h-4 w-4" />
              </button>
            </div>
          </div>

          <ul className="max-h-48 space-y-1.5 overflow-y-auto pr-1">
            {lines.map((line) => (
              <li
                key={line.id}
                className="flex items-center justify-between gap-2 rounded-lg bg-black/25 px-2.5 py-1.5 text-xs"
              >
                <span className="truncate text-slate-200">
                  <strong className="text-indigo-300">
                    {line.isMe ? t.classicPlayground.youSender : contactName}:
                  </strong>{" "}
                  {line.text}
                </span>
                <button
                  type="button"
                  onClick={() =>
                    setLines((prev) => prev.filter((item) => item.id !== line.id))
                  }
                  className="text-slate-500 hover:text-rose-400"
                  aria-label={t.classicPlayground.deleteMessageAria}
                >
                  <Trash2 className="h-3.5 w-3.5" />
                </button>
              </li>
            ))}
          </ul>
        </fieldset>

        <section className="flex flex-col items-center justify-center rounded-2xl border border-white/10 bg-black/40 p-6">
          <div className="max-w-full overflow-x-auto">
            <div
              ref={canvasRef}
              style={{
                width: `${dims.logicalWidth}px`,
                height: `${dims.logicalHeight}px`,
                padding: `${CLASSIC_SAFE_INSET}px`,
                fontFamily: CLASSIC_FONT_FAMILY,
                backgroundColor:
                  skin === "twitter"
                    ? theme === "dark"
                      ? "#000000"
                      : "#FFFFFF"
                    : skin === "light"
                      ? theme === "dark"
                        ? "#18181B"
                        : "#FFFDF7"
                      : chatPalette.bg,
                color:
                  skin === "twitter" || skin === "light"
                    ? theme === "dark"
                      ? "#F8FAFC"
                      : "#0F172A"
                    : chatPalette.otherText,
              }}
              className="relative flex flex-col justify-between overflow-hidden rounded-[24px] shadow-2xl"
            >
              <div className="flex items-center justify-between text-[11px] font-semibold opacity-75">
                <span>21:15</span>
                <span>5G · 100%</span>
              </div>

              <div className="my-4 flex-1 overflow-hidden">
                {skin === "twitter" ? (
                  <div className="space-y-3 rounded-2xl border border-slate-500/20 p-4">
                    <div className="flex items-center gap-3">
                      <div className="flex h-10 w-10 items-center justify-center rounded-full bg-indigo-500 font-bold text-white">
                        {(contactName || "C").slice(0, 1).toUpperCase()}
                      </div>
                      <div>
                        <p className="text-[15px] font-semibold">{contactName || t.classicPlayground.characterFallback}</p>
                        <p className="text-xs opacity-60">
                          @{(contactName || "character").toLowerCase().replace(/[^a-z0-9_]/g, "")}
                        </p>
                      </div>
                    </div>
                    <p className="text-[16px] leading-[22px]">
                      {lines[0]?.text || t.classicPlayground.twitterEmptyPrompt}
                    </p>
                  </div>
                ) : skin === "light" ? (
                  <div className="space-y-3 pt-2">
                    <p className="text-xs font-semibold uppercase tracking-wider text-amber-500">
                      Notes
                    </p>
                    <h2 className="text-lg font-bold">{title}</h2>
                    {lines.map((l) => (
                      <p key={l.id} className="text-[17px] leading-[27px]">
                        {l.text}
                      </p>
                    ))}
                  </div>
                ) : (
                  <div className="flex h-full flex-col">
                    <div
                      style={{ backgroundColor: chatPalette.headerBg }}
                      className="mb-4 flex items-center gap-3 rounded-2xl px-3.5 py-2.5"
                    >
                      <div className="flex h-9 w-9 items-center justify-center rounded-full bg-indigo-500 text-sm font-bold text-white">
                        {(contactName || "C").slice(0, 1).toUpperCase()}
                      </div>
                      <div>
                        <p className="text-[16px] font-semibold leading-[20px]">
                          {contactName || t.classicPlayground.characterFallback}
                        </p>
                        <p
                          style={{ color: chatPalette.subText }}
                          className="text-[12px] leading-[15px]"
                        >
                          online
                        </p>
                      </div>
                    </div>
                    <div className="space-y-2.5">
                      {lines.map((l) => (
                        <div
                          key={l.id}
                          className={`flex ${l.isMe ? "justify-end" : "justify-start"}`}
                        >
                          <div
                            style={{
                              backgroundColor: l.isMe
                                ? chatPalette.meBubble
                                : chatPalette.otherBubble,
                              color: l.isMe ? chatPalette.meText : chatPalette.otherText,
                            }}
                            className="max-w-[78%] rounded-[18px] px-3.5 py-2 text-[15.5px] leading-[21px]"
                          >
                            <p>{l.text}</p>
                            <p className="mt-1 text-right text-[11px] opacity-70">{l.time}</p>
                          </div>
                        </div>
                      ))}
                    </div>
                  </div>
                )}
              </div>

              <div className="flex items-center justify-between gap-2 border-t border-current/10 pt-2.5 text-[11px] font-semibold opacity-65">
                <span className="min-w-0 truncate">
                  {CLASSIC_DEFAULT_WATERMARK}
                  {clampWatermarkText(watermarkText) !== CLASSIC_DEFAULT_WATERMARK
                    ? ` · ${clampWatermarkText(watermarkText)}`
                    : ""}
                </span>
                <span className="shrink-0">{t.classicPlayground.slide1Label}</span>
              </div>
            </div>
          </div>
        </section>
      </main>
    </div>
  );
}

