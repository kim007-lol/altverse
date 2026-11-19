"use client";

import React, { useState } from "react";
import { ImagePlus, Plus, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { apiUploadMedia } from "@/lib/api-client";
import {
  CLASSIC_LIMITS,
  rewriteMediaForSameOriginCapture,
} from "@/lib/classic-render-engine";
import {
  makeClassicUid,
  type ClassicCastMember,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "@/lib/classic-studio-logic";
import {
  extractPostDoc,
  upsertPostReply,
  type ClassicPostReplyDoc,
} from "@/lib/classic-post-logic";

export interface ClassicPostInspectorProps {
  panel: ClassicPanelRecord;
  cast: ClassicCastMember[];
  onPatchDoc: (patch: Partial<ClassicPanelDocJson>) => void;
}

export const ClassicPostInspector: React.FC<ClassicPostInspectorProps> = ({
  panel,
  cast,
  onPatchDoc,
}) => {
  const post = extractPostDoc(panel.doc_json);
  const [replyAuthorId, setReplyAuthorId] = useState(
    cast[1]?.char_key || cast[0]?.char_key || "c_lead",
  );
  const [replyText, setReplyText] = useState("");
  const [replyTime, setReplyTime] = useState("2m");

  const handleUploadPostPhoto = async (file?: File) => {
    if (!file) return;
    if (post.photos.length >= CLASSIC_LIMITS.maxPhotosPerPanel) {
      toast.error("Maksimal 6 foto per slide post.");
      return;
    }
    const res = await apiUploadMedia(file, "page");
    if (res.success && res.data?.url) {
      const safe = rewriteMediaForSameOriginCapture(res.data.url);
      if (safe) {
        onPatchDoc({ photos: [...post.photos, safe] });
        toast.success("Foto post terpasang.");
        return;
      }
    }
    toast.error(res.message || "Gagal mengunggah foto.");
  };

  const handleAddReply = (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = replyText.trim();
    if (!trimmed) return;
    const nextDoc = upsertPostReply(panel.doc_json, {
      id: makeClassicUid("rep"),
      authorId: replyAuthorId,
      text: trimmed,
      time: replyTime.trim() || "2m",
      likes: "24",
    });
    onPatchDoc({ replies: nextDoc.replies });
    setReplyText("");
  };

  const rawMetrics =
    (panel.doc_json.metrics as Record<string, any> | undefined) ?? {};

  return (
    <div className="space-y-4">
      {/* Main Post Caption & Meta */}
      <section className="space-y-3 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
        <div className="flex items-center justify-between">
          <span className="text-xs font-semibold text-slate-300">
            Isi Postingan ({panel.skin})
          </span>
          <label className="flex items-center gap-1.5 text-[11px] text-slate-400">
            <input
              type="checkbox"
              checked={post.repliesOnly}
              onChange={(e) => onPatchDoc({ repliesOnly: e.target.checked })}
            />
            Hanya Balasan
          </label>
        </div>

        <textarea
          rows={3}
          value={post.text}
          onChange={(e) => onPatchDoc({ postText: e.target.value })}
          placeholder="Tulis status, cuitan, atau caption (mendukung #hashtag dan @mention)..."
          className="w-full rounded-xl border border-white/10 bg-black/30 px-3 py-2 text-xs text-white outline-none focus:border-indigo-400"
        />

        <div className="grid grid-cols-2 gap-2">
          <input
            value={post.time}
            onChange={(e) => onPatchDoc({ time: e.target.value })}
            placeholder="Waktu (mis. 21:15)"
            className="rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
          />
          <input
            value={String(panel.doc_json.date ?? "")}
            onChange={(e) => onPatchDoc({ date: e.target.value })}
            placeholder="Tanggal (mis. 16 Nov 2026)"
            className="rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
          />
        </div>
        {panel.skin === "tiktok_post" ? (
          <input
            value={post.musicTitle}
            onChange={(e) => onPatchDoc({ musicTitle: e.target.value })}
            placeholder="Judul Audio / Musik"
            className="w-full rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
          />
        ) : (
          <input
            value={post.location}
            onChange={(e) => onPatchDoc({ location: e.target.value })}
            placeholder="Lokasi (opsional IG)"
            className="w-full rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
          />
        )}

        {/* Media Photos + IG Carousel Index */}
        <div className="space-y-2">
          <div className="flex flex-wrap items-center gap-2">
            <label className="inline-flex cursor-pointer items-center gap-1.5 rounded-xl border border-white/10 px-3 py-1.5 text-xs hover:bg-white/5">
              <ImagePlus className="h-3.5 w-3.5 text-indigo-300" />
              Foto Media ({post.photos.length}/6)
              <input
                type="file"
                accept="image/*"
                className="hidden"
                onChange={(e) => handleUploadPostPhoto(e.target.files?.[0])}
              />
            </label>
            {post.photos.length > 1 ? (
              <div className="flex items-center gap-1 text-[11px] text-slate-300">
                <span>Slide Foto:</span>
                {post.photos.map((_, idx) => (
                  <button
                    key={idx}
                    type="button"
                    onClick={() => onPatchDoc({ carouselIndex: idx })}
                    className={`rounded px-2 py-0.5 ${
                      post.carouselIndex === idx
                        ? "bg-indigo-500 text-white"
                        : "bg-white/10"
                    }`}
                  >
                    {idx + 1}
                  </button>
                ))}
              </div>
            ) : null}
          </div>
          {post.photos.length > 0 ? (
            <div className="flex flex-wrap gap-2">
              {post.photos.map((src, idx) => (
                <div
                  key={idx}
                  className="relative h-14 w-14 overflow-hidden rounded-lg border border-white/15"
                >
                  <img
                    src={src}
                    alt=""
                    className="h-full w-full object-cover"
                  />
                  <button
                    type="button"
                    onClick={() =>
                      onPatchDoc({
                        photos: post.photos.filter((_, i) => i !== idx),
                        carouselIndex: 0,
                      })
                    }
                    className="absolute right-0.5 top-0.5 rounded bg-black/75 px-1 text-[10px] text-rose-300"
                    title="Hapus foto"
                  >
                    ✕
                  </button>
                </div>
              ))}
            </div>
          ) : null}
        </div>

        {/* Engagement Metrics */}
        <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
          <label className="space-y-1 text-[10.5px] text-slate-400">
            <span>Likes</span>
            <input
              value={String(rawMetrics.likes ?? "12400")}
              onChange={(e) =>
                onPatchDoc({
                  metrics: { ...rawMetrics, likes: e.target.value },
                })
              }
              className="w-full rounded-lg border border-white/10 bg-black/30 px-2 py-1 text-xs text-white"
            />
          </label>
          <label className="space-y-1 text-[10.5px] text-slate-400">
            <span>Komentar</span>
            <input
              value={String(rawMetrics.comments ?? "0")}
              onChange={(e) =>
                onPatchDoc({
                  metrics: { ...rawMetrics, comments: e.target.value },
                })
              }
              className="w-full rounded-lg border border-white/10 bg-black/30 px-2 py-1 text-xs text-white"
            />
          </label>
          <label className="space-y-1 text-[10.5px] text-slate-400">
            <span>Repost/Share</span>
            <input
              value={String(rawMetrics.reposts ?? "3200")}
              onChange={(e) =>
                onPatchDoc({
                  metrics: { ...rawMetrics, reposts: e.target.value },
                })
              }
              className="w-full rounded-lg border border-white/10 bg-black/30 px-2 py-1 text-xs text-white"
            />
          </label>
          <label className="space-y-1 text-[10.5px] text-slate-400">
            <span>Views</span>
            <input
              value={String(rawMetrics.views ?? "48.2K")}
              onChange={(e) =>
                onPatchDoc({
                  metrics: { ...rawMetrics, views: e.target.value },
                })
              }
              className="w-full rounded-lg border border-white/10 bg-black/30 px-2 py-1 text-xs text-white"
            />
          </label>
        </div>
      </section>

      {/* Quote Post Section */}
      <section className="space-y-2.5 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
        <label className="flex items-center justify-between text-xs font-semibold text-slate-300">
          <span>Sematkan Quote Post</span>
          <input
            type="checkbox"
            checked={Boolean(post.quotePost?.enabled)}
            onChange={(e) =>
              onPatchDoc({
                quotePost: {
                  enabled: e.target.checked,
                  authorId:
                    post.quotePost?.authorId ||
                    cast[1]?.char_key ||
                    cast[0]?.char_key ||
                    "c_lead",
                  body:
                    post.quotePost?.body ||
                    "Bukannya tadi malam dia bilang masih di kantor?",
                  time: post.quotePost?.time || "18m",
                },
              })
            }
          />
        </label>
        {post.quotePost?.enabled ? (
          <div className="space-y-2">
            <select
              value={post.quotePost.authorId}
              onChange={(e) =>
                onPatchDoc({
                  quotePost: { ...post.quotePost, authorId: e.target.value },
                })
              }
              className="w-full rounded-xl border border-white/10 bg-[#151822] px-2.5 py-1.5 text-xs text-white"
            >
              {cast.map((c) => (
                <option key={c.char_key} value={c.char_key}>
                  {c.display_name} (@{c.handle || c.char_key})
                </option>
              ))}
            </select>
            <textarea
              rows={2}
              value={post.quotePost.body}
              onChange={(e) =>
                onPatchDoc({
                  quotePost: { ...post.quotePost, body: e.target.value },
                })
              }
              placeholder="Teks tweet / post yang dikutip..."
              className="w-full rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
            />
          </div>
        ) : null}
      </section>

      {/* Thread Replies Stack */}
      <section className="space-y-3 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
        <span className="text-xs font-semibold text-slate-300">
          Balasan Thread / Komentar ({post.replies.length}/20)
        </span>

        {post.replies.map((rep: ClassicPostReplyDoc) => {
          const who = cast.find((c) => c.char_key === rep.authorId);
          return (
            <div
              key={rep.id}
              className="flex items-center justify-between gap-2 rounded-xl border border-white/10 bg-black/25 px-2.5 py-1.5 text-xs"
            >
              <div className="min-w-0 flex-1">
                <span className="font-semibold text-indigo-300">
                  {who?.display_name || rep.authorId}:
                </span>{" "}
                <span className="text-slate-200">{rep.text}</span>
              </div>
              <button
                type="button"
                onClick={() =>
                  onPatchDoc({
                    replies: post.replies.filter((r) => r.id !== rep.id),
                  })
                }
                className="rounded p-1 text-rose-400 hover:bg-rose-500/20"
              >
                <Trash2 className="h-3.5 w-3.5" />
              </button>
            </div>
          );
        })}

        <form onSubmit={handleAddReply} className="space-y-2">
          <div className="flex gap-2">
            <select
              value={replyAuthorId}
              onChange={(e) => setReplyAuthorId(e.target.value)}
              className="flex-1 rounded-xl border border-white/10 bg-[#151822] px-2.5 py-1.5 text-xs text-white"
            >
              {cast.map((c) => (
                <option key={c.char_key} value={c.char_key}>
                  {c.display_name}
                </option>
              ))}
            </select>
            <input
              value={replyTime}
              onChange={(e) => setReplyTime(e.target.value)}
              placeholder="2m"
              className="w-16 rounded-xl border border-white/10 bg-black/30 px-2 py-1.5 text-xs text-white"
            />
          </div>
          <div className="flex gap-2">
            <input
              value={replyText}
              onChange={(e) => setReplyText(e.target.value)}
              placeholder="Tulis balasan di bawah thread..."
              className="flex-1 rounded-xl border border-white/10 bg-black/30 px-2.5 py-1.5 text-xs text-white"
            />
            <button
              type="submit"
              className="inline-flex items-center gap-1 rounded-xl bg-indigo-500 px-3 py-1.5 text-xs font-semibold text-white hover:bg-indigo-400"
            >
              <Plus className="h-3.5 w-3.5" /> Balas
            </button>
          </div>
        </form>
      </section>
    </div>
  );
};
