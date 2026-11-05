"use client";

import React, { useState } from "react";
import {
  Lock,
  Unlock,
  MessageSquare,
  Camera,
  FileText,
  Image as ImageIcon,
  Compass,
  Phone,
  PhoneOff,
  Home,
  Wifi,
  Battery,
  Heart,
  ChevronLeft,
} from "lucide-react";
import { toast } from "sonner";
import { apiPost, parseJsonSafe, resolveMediaUrl } from "@/lib/api-client";

type PhoneScreenState =
  | "lockscreen"
  | "passcode"
  | "homescreen"
  | "messages"
  | "instagram"
  | "notes"
  | "photos"
  | "safari"
  | "call"
  | "blackout";

export function ModernPhonePlayer({
  seriesId,
  phoneConfig: rawConfig,
  auScript: rawScript,
}: {
  seriesId?: number;
  phoneConfig: any;
  auScript: any;
}) {
  const cfg = parseJsonSafe<Record<string, any>>(rawConfig, {});
  const script = parseJsonSafe<Record<string, any>>(rawScript, {});

  const storyClock = String(cfg.story_clock || "23:15");
  const storyDate = String(cfg.story_date || "Sabtu, 4 November");
  const wallpaperUrl = resolveMediaUrl(cfg.wallpaper_url);
  const passcode = String(cfg.passcode || "").trim();
  const hasPasscode = Boolean(cfg.has_passcode || passcode.length > 0);
  const passcodeLength = Math.max(
    4,
    Number(cfg.passcode_length || passcode.length || 4)
  );
  const passcodeClue = String(
    cfg.passcode_clue ||
      "Petunjuk ada di bio Instagram atau tanggal penting cerita"
  );
  const appStatus: Record<string, string> =
    cfg.app_status && typeof cfg.app_status === "object"
      ? cfg.app_status
      : {
          messages: "active",
          instagram: "active",
          notes: "active",
          photos: "active",
          safari: "active",
        };

  const instaPosts: any[] = Array.isArray(cfg.instagram_posts)
    ? cfg.instagram_posts
    : [];
  const notes: any[] = Array.isArray(cfg.notes) ? cfg.notes : [];
  const photos: any[] = Array.isArray(cfg.photos) ? cfg.photos : [];
  const checkpoints: any[] = Array.isArray(script.checkpoints)
    ? script.checkpoints
    : [];

  const [screen, setScreen] = useState<PhoneScreenState>("lockscreen");
  const [enteredPin, setEnteredPin] = useState("");
  const [unlockedPin, setUnlockedPin] = useState(!hasPasscode);
  const [activeCheckpointIdx, setActiveCheckpointIdx] = useState(0);
  const [callAccepted, setCallAccepted] = useState(false);

  const currentCheckpoint = checkpoints[activeCheckpointIdx] ?? {
    title: "Checkpoint 1",
    scenes: Array.isArray(script.blocks) ? script.blocks : [],
  };
  const scenes: any[] = Array.isArray(currentCheckpoint?.scenes)
    ? currentCheckpoint.scenes
    : [];

  const handleUnlockAttempt = async (candidate: string) => {
    if (!hasPasscode) {
      setUnlockedPin(true);
      setScreen("homescreen");
      return;
    }
    if (passcode && candidate === passcode) {
      setUnlockedPin(true);
      setScreen("homescreen");
      toast.success("PIN Benar! Layar HP terbuka.");
      return;
    }
    if (seriesId) {
      const res = await apiPost(`reader/series/${seriesId}/verify-passcode`, {
        passcode: candidate,
      });
      if (res.success && res.data?.valid) {
        setUnlockedPin(true);
        setScreen("homescreen");
        toast.success("PIN Benar! Layar HP terbuka.");
        return;
      }
    }
    toast.error("PIN salah! Cek kembali petunjuk cerita.");
    setEnteredPin("");
  };

  const handlePinDigit = (digit: string) => {
    const next = (enteredPin + digit).slice(0, passcodeLength);
    setEnteredPin(next);
    if (next.length === passcodeLength) {
      handleUnlockAttempt(next);
    }
  };

  const openApp = (app: PhoneScreenState, key: string) => {
    if (appStatus[key] === "locked" && !unlockedPin) {
      toast.info("Aplikasi ini dikunci dengan PIN!");
      setScreen("passcode");
      return;
    }
    setScreen(app);
  };

  // Find if current checkpoint has an incoming call or blackout scene
  const callScene = scenes.find((s) => s?.type === "call");
  const blackoutScene = scenes.find((s) => s?.type === "blackout");

  return (
    <div className="flex flex-col items-center py-3 select-none">
      {/* Realistic Phone Bezel */}
      <div className="w-full max-w-[380px] h-[720px] rounded-[42px] border-[6px] border-zinc-800 bg-zinc-950 text-white shadow-2xl overflow-hidden flex flex-col relative">
        {/* Top Status Bar & Dynamic Island */}
        <div className="px-6 pt-3 pb-2 flex items-center justify-between text-[11px] font-bold z-20 bg-black/40 backdrop-blur-xs">
          <span>{storyClock}</span>
          <div className="w-20 h-4 rounded-full bg-black border border-zinc-800" />
          <div className="flex items-center gap-1.5">
            <Wifi className="w-3.5 h-3.5" />
            <Battery className="w-4 h-4" />
          </div>
        </div>

        {/* Main Phone Viewport */}
        <div className="flex-1 relative overflow-y-auto flex flex-col">
          {/* 1. LOCKSCREEN */}
          {screen === "lockscreen" && (
            <div
              style={{
                backgroundImage: wallpaperUrl ? `url(${wallpaperUrl})` : undefined,
                backgroundSize: "cover",
                backgroundPosition: "center",
              }}
              className="flex-1 flex flex-col justify-between p-6 bg-gradient-to-b from-indigo-950 via-purple-950 to-zinc-950"
            >
              <div className="text-center mt-8 space-y-1 drop-shadow">
                <div className="text-xs font-semibold text-zinc-200">
                  {storyDate}
                </div>
                <div className="text-6xl font-black tracking-tight">
                  {storyClock}
                </div>
              </div>

              {/* Lockscreen Notification Preview */}
              <div className="space-y-2.5 my-auto">
                <div className="p-3.5 rounded-2xl bg-black/60 backdrop-blur-md border border-white/15 space-y-1">
                  <div className="flex items-center justify-between text-[10px] text-purple-300 font-bold uppercase">
                    <span>Pesan Cerita Masuk</span>
                    <span>Baru saja</span>
                  </div>
                  <div className="text-xs font-bold">
                    {scenes[0]?.sender || "Pesan Rahasia"}
                  </div>
                  <div className="text-xs text-zinc-300 line-clamp-2">
                    {scenes[0]?.text ||
                      "Ketuk untuk membuka HP dan membaca pesan..."}
                  </div>
                </div>
              </div>

              <button
                onClick={() =>
                  setScreen(
                    hasPasscode && !unlockedPin ? "passcode" : "homescreen"
                  )
                }
                className="w-full py-3.5 rounded-2xl bg-white/20 hover:bg-white/30 backdrop-blur-md text-xs font-extrabold flex items-center justify-center gap-2 transition cursor-pointer"
              >
                {hasPasscode && !unlockedPin ? (
                  <>
                    <Lock className="w-4 h-4" />
                    <span>Masukkan Passcode HP</span>
                  </>
                ) : (
                  <>
                    <Unlock className="w-4 h-4" />
                    <span>Ketuk untuk Masuk ke Homescreen</span>
                  </>
                )}
              </button>
            </div>
          )}

          {/* 2. PASSCODE SCREEN */}
          {screen === "passcode" && (
            <div className="flex-1 flex flex-col justify-between p-6 bg-zinc-950/95">
              <div className="space-y-3 text-center mt-4">
                <Lock className="w-7 h-7 mx-auto text-purple-400" />
                <div className="text-base font-extrabold">Masukkan PIN HP</div>
                <div className="p-3 rounded-xl bg-purple-950/50 border border-purple-500/30 text-[11px] text-purple-200">
                  <strong>Clue:</strong> {passcodeClue}
                </div>
                <div className="flex justify-center gap-3 py-2">
                  {Array.from({ length: passcodeLength }).map(
                    (_, i) => (
                      <div
                        key={i}
                        className={`w-3.5 h-3.5 rounded-full border ${
                          i < enteredPin.length
                            ? "bg-purple-400 border-purple-400"
                            : "border-zinc-600"
                        }`}
                      />
                    )
                  )}
                </div>
              </div>

              {/* Numeric Keypad */}
              <div className="grid grid-cols-3 gap-3 max-w-[240px] mx-auto w-full my-auto">
                {["1", "2", "3", "4", "5", "6", "7", "8", "9"].map((d) => (
                  <button
                    key={d}
                    onClick={() => handlePinDigit(d)}
                    className="h-14 rounded-full bg-zinc-800/80 hover:bg-zinc-700 text-lg font-extrabold flex items-center justify-center cursor-pointer"
                  >
                    {d}
                  </button>
                ))}
                <button
                  onClick={() => setScreen("lockscreen")}
                  className="h-14 rounded-full bg-zinc-900 text-[11px] font-bold flex items-center justify-center cursor-pointer"
                >
                  Batal
                </button>
                <button
                  onClick={() => handlePinDigit("0")}
                  className="h-14 rounded-full bg-zinc-800/80 hover:bg-zinc-700 text-lg font-extrabold flex items-center justify-center cursor-pointer"
                >
                  0
                </button>
                <button
                  onClick={() => {
                    setUnlockedPin(true);
                    setScreen("homescreen");
                  }}
                  className="h-14 rounded-full bg-purple-600/30 text-purple-300 text-[10px] font-bold flex items-center justify-center cursor-pointer"
                  title="Lewati PIN"
                >
                  Lewati
                </button>
              </div>
            </div>
          )}

          {/* 3. HOMESCREEN */}
          {screen === "homescreen" && (
            <div
              style={{
                backgroundImage: wallpaperUrl ? `url(${wallpaperUrl})` : undefined,
                backgroundSize: "cover",
                backgroundPosition: "center",
              }}
              className="flex-1 flex flex-col justify-between p-6 bg-gradient-to-b from-slate-900 via-indigo-950 to-zinc-950"
            >
              <div className="space-y-4">
                {/* Weather / Story Widget */}
                <div className="p-4 rounded-2xl bg-black/50 backdrop-blur-md border border-white/10 flex items-center justify-between">
                  <div>
                    <div className="text-[11px] text-zinc-400">{storyDate}</div>
                    <div className="text-xl font-black">{storyClock}</div>
                    <div className="text-[11px] text-purple-300 font-semibold mt-0.5">
                      {currentCheckpoint?.title || "Alur Aktif"}
                    </div>
                  </div>
                  {callScene && (
                    <button
                      onClick={() => {
                        setCallAccepted(false);
                        setScreen("call");
                      }}
                      className="px-3 py-1.5 rounded-xl bg-emerald-500 text-white text-[11px] font-extrabold animate-pulse flex items-center gap-1 cursor-pointer"
                    >
                      <Phone className="w-3.5 h-3.5" />
                      <span>Panggilan</span>
                    </button>
                  )}
                </div>

                {/* App Icons Grid */}
                <div className="grid grid-cols-4 gap-4 pt-2">
                  <button
                    onClick={() => openApp("messages", "messages")}
                    className="flex flex-col items-center gap-1.5 cursor-pointer group"
                  >
                    <div className="w-14 h-14 rounded-2xl bg-emerald-500 flex items-center justify-center shadow-lg group-hover:scale-105 transition">
                      <MessageSquare className="w-7 h-7 text-white" />
                    </div>
                    <span className="text-[11px] font-bold">Pesan</span>
                  </button>

                  <button
                    onClick={() => openApp("instagram", "instagram")}
                    className="flex flex-col items-center gap-1.5 cursor-pointer group"
                  >
                    <div className="w-14 h-14 rounded-2xl bg-gradient-to-tr from-amber-500 via-pink-500 to-purple-600 flex items-center justify-center shadow-lg group-hover:scale-105 transition">
                      <Camera className="w-7 h-7 text-white" />
                    </div>
                    <span className="text-[11px] font-bold">InstaFeed</span>
                  </button>

                  <button
                    onClick={() => openApp("notes", "notes")}
                    className="flex flex-col items-center gap-1.5 cursor-pointer group"
                  >
                    <div className="w-14 h-14 rounded-2xl bg-amber-400 flex items-center justify-center shadow-lg group-hover:scale-105 transition">
                      <FileText className="w-7 h-7 text-zinc-900" />
                    </div>
                    <span className="text-[11px] font-bold">Catatan</span>
                  </button>

                  <button
                    onClick={() => openApp("photos", "photos")}
                    className="flex flex-col items-center gap-1.5 cursor-pointer group"
                  >
                    <div className="w-14 h-14 rounded-2xl bg-sky-500 flex items-center justify-center shadow-lg group-hover:scale-105 transition">
                      <ImageIcon className="w-7 h-7 text-white" />
                    </div>
                    <span className="text-[11px] font-bold">Galeri</span>
                  </button>

                  <button
                    onClick={() => openApp("safari", "safari")}
                    className="flex flex-col items-center gap-1.5 cursor-pointer group"
                  >
                    <div className="w-14 h-14 rounded-2xl bg-indigo-500 flex items-center justify-center shadow-lg group-hover:scale-105 transition">
                      <Compass className="w-7 h-7 text-white" />
                    </div>
                    <span className="text-[11px] font-bold">Checkpoint</span>
                  </button>
                </div>
              </div>

              {/* Bottom Dock */}
              <div className="p-3 rounded-3xl bg-white/15 backdrop-blur-md flex items-center justify-around">
                <button
                  onClick={() => setScreen("messages")}
                  className="p-2.5 rounded-2xl bg-emerald-500 text-white cursor-pointer"
                >
                  <MessageSquare className="w-5 h-5" />
                </button>
                <button
                  onClick={() => setScreen("instagram")}
                  className="p-2.5 rounded-2xl bg-pink-500 text-white cursor-pointer"
                >
                  <Camera className="w-5 h-5" />
                </button>
                <button
                  onClick={() => setScreen("notes")}
                  className="p-2.5 rounded-2xl bg-amber-400 text-zinc-900 cursor-pointer"
                >
                  <FileText className="w-5 h-5" />
                </button>
                <button
                  onClick={() => setScreen("lockscreen")}
                  className="p-2.5 rounded-2xl bg-zinc-800 text-zinc-200 cursor-pointer"
                  title="Kunci Layar"
                >
                  <Lock className="w-5 h-5" />
                </button>
              </div>
            </div>
          )}

          {/* 4. MESSAGES APP (Checkpoint Scenes) */}
          {screen === "messages" && (
            <div className="flex-1 flex flex-col bg-zinc-950">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-purple-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-extrabold truncate">
                  {currentCheckpoint?.title || "Ruang Obrolan"}
                </span>
                <span className="text-[10px] text-zinc-400">
                  {scenes.length} pesan
                </span>
              </div>

              <div className="flex-1 p-4 space-y-3 overflow-y-auto">
                {scenes.length === 0 ? (
                  <div className="text-center text-xs text-zinc-500 py-12">
                    Belum ada percakapan di checkpoint ini.
                  </div>
                ) : (
                  scenes.map((sc: any, idx: number) => {
                    const stype = String(sc.type || "chat").toLowerCase();
                    if (stype === "narasi" || stype === "narrative") {
                      return (
                        <div
                          key={idx}
                          className="p-3 rounded-xl bg-zinc-900 border border-zinc-800 text-center italic text-xs text-zinc-300"
                        >
                          {sc.text || sc.content}
                        </div>
                      );
                    }
                    if (stype === "call") {
                      return (
                        <button
                          key={idx}
                          onClick={() => {
                            setCallAccepted(false);
                            setScreen("call");
                          }}
                          className="w-full p-3 rounded-xl bg-emerald-950/60 border border-emerald-500/40 text-emerald-300 text-xs font-bold flex items-center justify-center gap-2 cursor-pointer"
                        >
                          <Phone className="w-4 h-4" />
                          <span>
                            Panggilan Masuk dari {sc.caller || sc.sender || "Misterius"} (Ketuk)
                          </span>
                        </button>
                      );
                    }
                    if (stype === "blackout") {
                      return (
                        <button
                          key={idx}
                          onClick={() => setScreen("blackout")}
                          className="w-full p-3 rounded-xl bg-purple-950/60 border border-purple-500/40 text-purple-200 text-xs font-bold cursor-pointer"
                        >
                          Lihat Adegan Penutup (Blackout)
                        </button>
                      );
                    }
                    const isMe = Boolean(sc.is_me || sc.align === "right");
                    return (
                      <div
                        key={idx}
                        className={`flex flex-col ${
                          isMe ? "items-end" : "items-start"
                        }`}
                      >
                        {!isMe && sc.sender && (
                          <span className="text-[10px] font-bold text-purple-400 mb-0.5 px-1">
                            {sc.sender}
                          </span>
                        )}
                        <div
                          className={`max-w-[80%] px-3.5 py-2 rounded-2xl text-xs leading-relaxed ${
                            isMe
                              ? "bg-purple-600 text-white rounded-br-xs"
                              : "bg-zinc-800 text-zinc-100 rounded-bl-xs"
                          }`}
                        >
                          {sc.text || sc.content}
                        </div>
                      </div>
                    );
                  })
                )}
              </div>
            </div>
          )}

          {/* 5. INSTAGRAM APP */}
          {screen === "instagram" && (
            <div className="flex-1 flex flex-col bg-zinc-950">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-pink-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-extrabold">InstaFeed</span>
                <span className="text-[10px] text-zinc-400">
                  {instaPosts.length} post
                </span>
              </div>

              <div className="flex-1 p-3 space-y-4 overflow-y-auto">
                {instaPosts.length === 0 ? (
                  <div className="text-center text-xs text-zinc-500 py-12">
                    Belum ada postingan Instagram di HP ini.
                  </div>
                ) : (
                  instaPosts.map((post: any, i: number) => {
                    const img = resolveMediaUrl(post.image_url || post.image);
                    return (
                      <div
                        key={i}
                        className="rounded-2xl border border-zinc-800 bg-zinc-900 overflow-hidden space-y-2"
                      >
                        <div className="px-3 pt-2.5 flex items-center justify-between text-xs font-bold">
                          <span>@{post.username || post.author || "karakter"}</span>
                          <span className="text-[10px] text-zinc-400">
                            {post.location || ""}
                          </span>
                        </div>
                        {img && (
                          <img
                            src={img}
                            alt={post.caption || "Insta"}
                            className="w-full aspect-square object-cover"
                          />
                        )}
                        <div className="px-3 pb-3 space-y-1 text-xs">
                          <div className="flex items-center gap-1.5 text-rose-400 font-bold">
                            <Heart className="w-3.5 h-3.5 fill-current" />
                            <span>{post.likes ?? 128} suka</span>
                          </div>
                          <p className="text-zinc-200 leading-relaxed">
                            <strong className="mr-1.5">
                              {post.username || "karakter"}
                            </strong>
                            {post.caption || post.text}
                          </p>
                        </div>
                      </div>
                    );
                  })
                )}
              </div>
            </div>
          )}

          {/* 6. NOTES APP */}
          {screen === "notes" && (
            <div className="flex-1 flex flex-col bg-zinc-950">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-amber-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-extrabold">Catatan Pribadi</span>
                <span className="text-[10px] text-zinc-400">{notes.length}</span>
              </div>

              <div className="flex-1 p-4 space-y-3 overflow-y-auto">
                {notes.length === 0 ? (
                  <div className="text-center text-xs text-zinc-500 py-12">
                    Belum ada catatan tersimpan.
                  </div>
                ) : (
                  notes.map((n: any, idx: number) => (
                    <div
                      key={idx}
                      className="p-3.5 rounded-2xl bg-amber-500/10 border border-amber-400/25 space-y-1"
                    >
                      <div className="text-xs font-extrabold text-amber-300">
                        {n.title || `Catatan #${idx + 1}`}
                      </div>
                      <p className="text-xs text-zinc-200 whitespace-pre-line leading-relaxed">
                        {n.content || n.body || n.text}
                      </p>
                    </div>
                  ))
                )}
              </div>
            </div>
          )}

          {/* 7. PHOTOS APP */}
          {screen === "photos" && (
            <div className="flex-1 flex flex-col bg-zinc-950">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-sky-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-extrabold">Galeri Foto</span>
                <span className="text-[10px] text-zinc-400">{photos.length}</span>
              </div>

              <div className="flex-1 p-3 grid grid-cols-2 gap-2.5 overflow-y-auto">
                {photos.length === 0 ? (
                  <div className="col-span-2 text-center text-xs text-zinc-500 py-12">
                    Belum ada foto di galeri HP ini.
                  </div>
                ) : (
                  photos.map((ph: any, idx: number) => {
                    const url = resolveMediaUrl(ph.url || ph.image_url || ph);
                    return (
                      <div
                        key={idx}
                        className="rounded-xl overflow-hidden border border-zinc-800 bg-zinc-900 flex flex-col"
                      >
                        {url && (
                          <img
                            src={url}
                            alt={ph.caption || "Foto"}
                            className="w-full aspect-square object-cover"
                          />
                        )}
                        {ph.caption && (
                          <div className="p-2 text-[11px] text-zinc-300">
                            {ph.caption}
                          </div>
                        )}
                      </div>
                    );
                  })
                )}
              </div>
            </div>
          )}

          {/* 8. SAFARI / CHECKPOINT SWITCHER */}
          {screen === "safari" && (
            <div className="flex-1 flex flex-col bg-zinc-950">
              <div className="px-4 py-3 border-b border-zinc-800 flex items-center justify-between bg-zinc-900">
                <button
                  onClick={() => setScreen("homescreen")}
                  className="flex items-center gap-1 text-xs font-bold text-indigo-400 cursor-pointer"
                >
                  <ChevronLeft className="w-4 h-4" />
                  <span>Home</span>
                </button>
                <span className="text-xs font-extrabold">
                  Pilih Checkpoint Alur
                </span>
                <span />
              </div>

              <div className="p-4 space-y-2.5">
                {checkpoints.length === 0 ? (
                  <div className="text-center text-xs text-zinc-500 py-8">
                    Hanya ada 1 checkpoint utama pada episode ini.
                  </div>
                ) : (
                  checkpoints.map((cp: any, idx: number) => (
                    <button
                      key={idx}
                      onClick={() => {
                        setActiveCheckpointIdx(idx);
                        setScreen("messages");
                      }}
                      className={`w-full p-3.5 rounded-2xl border text-left text-xs font-bold flex items-center justify-between cursor-pointer ${
                        activeCheckpointIdx === idx
                          ? "bg-indigo-600/30 border-indigo-400 text-white"
                          : "bg-zinc-900 border-zinc-800 text-zinc-300"
                      }`}
                    >
                      <span>{cp.title || `Checkpoint #${idx + 1}`}</span>
                      <span className="text-[10px] opacity-75">
                        {Array.isArray(cp.scenes) ? cp.scenes.length : 0} scene
                      </span>
                    </button>
                  ))
                )}
              </div>
            </div>
          )}

          {/* 9. INCOMING CALL OVERLAY */}
          {screen === "call" && (
            <div className="flex-1 flex flex-col justify-between p-6 bg-gradient-to-b from-emerald-950 via-zinc-950 to-black text-center">
              <div className="mt-10 space-y-2">
                <div className="text-xs uppercase tracking-widest text-emerald-400 font-bold">
                  {callAccepted ? "Panggilan Terhubung" : "Panggilan Masuk..."}
                </div>
                <div className="text-2xl font-black">
                  {callScene?.caller || callScene?.sender || "Nomor Tak Dikenal"}
                </div>
              </div>

              {callAccepted && (
                <div className="p-4 rounded-2xl bg-white/10 border border-white/15 text-xs leading-relaxed">
                  {callScene?.dialogue ||
                    callScene?.text ||
                    "Halo? Jangan percaya siapa pun malam ini..."}
                </div>
              )}

              <div className="flex items-center justify-around pb-6">
                {!callAccepted && (
                  <button
                    onClick={() => setCallAccepted(true)}
                    className="w-16 h-16 rounded-full bg-emerald-500 text-white flex items-center justify-center shadow-lg cursor-pointer"
                  >
                    <Phone className="w-7 h-7" />
                  </button>
                )}
                <button
                  onClick={() => setScreen("homescreen")}
                  className="w-16 h-16 rounded-full bg-rose-600 text-white flex items-center justify-center shadow-lg cursor-pointer"
                >
                  <PhoneOff className="w-7 h-7" />
                </button>
              </div>
            </div>
          )}

          {/* 10. ENDING BLACKOUT */}
          {screen === "blackout" && (
            <div className="flex-1 flex flex-col items-center justify-center p-8 bg-black text-center space-y-6">
              <p className="font-display text-base italic text-zinc-200 leading-relaxed">
                {blackoutScene?.text ||
                  blackoutScene?.content ||
                  "Layar HP tiba-tiba mati... Bersambung ke episode berikutnya."}
              </p>
              <button
                onClick={() => setScreen("homescreen")}
                className="px-4 py-2 rounded-xl border border-zinc-700 text-xs font-bold text-zinc-300 cursor-pointer"
              >
                Kembali ke Homescreen
              </button>
            </div>
          )}
        </div>

        {/* Bottom Home Indicator Bar */}
        <div className="py-2 bg-black flex justify-center">
          <button
            onClick={() => setScreen("homescreen")}
            className="flex items-center gap-1.5 px-4 py-1 rounded-full bg-zinc-800 hover:bg-zinc-700 text-[10px] font-bold text-zinc-300 cursor-pointer"
          >
            <Home className="w-3 h-3" />
            <span>Home</span>
          </button>
        </div>
      </div>
    </div>
  );
}
