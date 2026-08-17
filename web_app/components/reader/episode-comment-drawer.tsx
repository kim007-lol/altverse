"use client";

import React, { useCallback, useEffect, useRef, useState } from "react";
import Link from "next/link";
import {
  CornerDownRight,
  Flag,
  Heart,
  Loader2,
  MessageSquare,
  Send,
  Trash2,
  X,
} from "lucide-react";
import { toast } from "sonner";
import {
  apiDelete,
  apiGet,
  apiPost,
  applyMediaFallbackOnError,
  invalidateApiCache,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useTranslation } from "@/lib/use-translation";

interface CommentUser {
  id?: number;
  name?: string;
  display_name?: string;
  username?: string;
  pen_name?: string;
  avatar_url?: string | null;
  role?: string;
}

export interface EpisodeComment {
  id: number;
  user_id?: number;
  episode_id?: number;
  parent_id?: number | null;
  content: string;
  likes_count?: number;
  like_count?: number;
  is_liked?: boolean;
  liked?: boolean;
  created_at?: string;
  user?: CommentUser;
  replies?: EpisodeComment[];
}

interface EpisodeCommentDrawerProps {
  open: boolean;
  episodeId: number;
  episodeTitle?: string;
  tokens: any;
  user: any;
  onClose: () => void;
  onCountChange?: (count: number) => void;
}

function getCommentDisplayName(c: EpisodeComment, fallback: string): string {
  return (
    c.user?.display_name ||
    c.user?.pen_name ||
    c.user?.name ||
    c.user?.username ||
    fallback
  );
}

function getCommentAvatar(c: EpisodeComment): string {
  return resolveMediaUrl(c.user?.avatar_url || "");
}

function getCommentLikes(c: EpisodeComment): number {
  return Number(c.likes_count ?? c.like_count ?? 0);
}

function isCommentLiked(c: EpisodeComment): boolean {
  return Boolean(c.is_liked ?? c.liked ?? false);
}

export function EpisodeCommentDrawer({
  open,
  episodeId,
  episodeTitle,
  tokens,
  user,
  onClose,
  onCountChange,
}: EpisodeCommentDrawerProps) {
  const { tr, formatNumber, formatDate } = useTranslation();

  const [sort, setSort] = useState<"top" | "newest">("top");
  const [comments, setComments] = useState<EpisodeComment[]>([]);
  const [totalCount, setTotalCount] = useState<number>(0);
  const [isLoading, setIsLoading] = useState<boolean>(false);
  const [newComment, setNewComment] = useState<string>("");
  const [isPosting, setIsPosting] = useState<boolean>(false);
  const [replyingTo, setReplyingTo] = useState<EpisodeComment | null>(null);
  const [reportingComment, setReportingComment] =
    useState<EpisodeComment | null>(null);
  const [reportReason, setReportReason] = useState<string>("spam");
  const [isReporting, setIsReporting] = useState<boolean>(false);

  const inputRef = useRef<HTMLInputElement>(null);

  const fetchComments = useCallback(async () => {
    if (!episodeId) return;
    setIsLoading(true);
    try {
      const res = await apiGet(
        `episodes/${episodeId}/comments`,
        { sort, per_page: 50 },
        { forceRefresh: true }
      );
      if (res.success && res.data) {
        const list: EpisodeComment[] = Array.isArray(res.data)
          ? res.data
          : Array.isArray(res.data?.data)
          ? res.data.data
          : Array.isArray(res.data?.comments)
          ? res.data.comments
          : [];
        setComments(list);
        const totalFromMeta = Number(
          res.data?.meta?.total ?? res.data?.total ?? list.length
        );
        const resolvedTotal = Number.isFinite(totalFromMeta)
          ? totalFromMeta
          : list.length;
        setTotalCount(resolvedTotal);
        onCountChange?.(resolvedTotal);
      }
    } finally {
      setIsLoading(false);
    }
  }, [episodeId, sort, onCountChange]);

  useEffect(() => {
    if (open && episodeId) {
      fetchComments();
    }
  }, [open, episodeId, sort, fetchComments]);

  // Close on Escape
  useEffect(() => {
    if (!open) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        if (reportingComment) {
          setReportingComment(null);
        } else {
          onClose();
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [open, onClose, reportingComment]);

  const promptLogin = (msg: string) => {
    toast.info(msg, {
      action: {
        label: tr("Sign In", "Masuk"),
        onClick: () => {
          if (typeof window !== "undefined") {
            window.location.href = `/login?next=${encodeURIComponent(
              window.location.pathname
            )}`;
          }
        },
      },
    });
  };

  const handlePostComment = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!user) {
      promptLogin(tr("Sign in to post a comment.", "Masuk dulu untuk menulis komentar."));
      return;
    }
    const content = newComment.trim();
    if (!content || !episodeId || isPosting) return;

    setIsPosting(true);
    try {
      const payload: Record<string, any> = { content };
      if (replyingTo?.id) {
        payload.parent_id = replyingTo.id;
      }
      const res = await apiPost(`episodes/${episodeId}/comments`, payload);
      if (res.success) {
        setNewComment("");
        setReplyingTo(null);
        invalidateApiCache(`episodes/${episodeId}/comments`);
        toast.success(
          replyingTo
            ? tr("Reply posted!", "Balasan terkirim!")
            : tr("Comment posted!", "Komentar terkirim!")
        );
        await fetchComments();
      } else {
        toast.error(
          res.message || tr("Failed to post comment.", "Gagal mengirim komentar.")
        );
      }
    } finally {
      setIsPosting(false);
    }
  };

  const handleToggleLikeComment = async (comment: EpisodeComment) => {
    if (!user) {
      promptLogin(tr("Sign in to like comments.", "Masuk dulu untuk menyukai komentar."));
      return;
    }
    const updateTree = (
      list: EpisodeComment[],
      targetId: number,
      liked: boolean,
      count: number
    ): EpisodeComment[] =>
      list.map((item) => {
        if (item.id === targetId) {
          return { ...item, is_liked: liked, liked, likes_count: count, like_count: count };
        }
        if (Array.isArray(item.replies) && item.replies.length > 0) {
          return {
            ...item,
            replies: updateTree(item.replies, targetId, liked, count),
          };
        }
        return item;
      });

    const prevLiked = isCommentLiked(comment);
    const prevCount = getCommentLikes(comment);
    const optimisticLiked = !prevLiked;
    const optimisticCount = optimisticLiked
      ? prevCount + 1
      : Math.max(0, prevCount - 1);

    setComments((prev) =>
      updateTree(prev, comment.id, optimisticLiked, optimisticCount)
    );

    const res = await apiPost(`comments/${comment.id}/like`, {});
    if (res.success && res.data) {
      const serverLiked = Boolean(res.data.liked ?? optimisticLiked);
      const serverCount = Number(
        res.data.likes_count ?? res.data.like_count ?? optimisticCount
      );
      setComments((prev) =>
        updateTree(prev, comment.id, serverLiked, serverCount)
      );
    } else {
      setComments((prev) => updateTree(prev, comment.id, prevLiked, prevCount));
      toast.error(
        res.message || tr("Failed to like comment.", "Gagal menyukai komentar.")
      );
    }
  };

  const handleDeleteComment = async (commentId: number) => {
    if (!user) return;
    const res = await apiDelete(`comments/${commentId}`);
    if (res.success) {
      invalidateApiCache(`episodes/${episodeId}/comments`);
      toast.success(tr("Comment deleted.", "Komentar dihapus."));
      await fetchComments();
    } else {
      toast.error(
        res.message || tr("Failed to delete comment.", "Gagal menghapus komentar.")
      );
    }
  };

  const handleSubmitReport = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!reportingComment || !user) return;
    setIsReporting(true);
    try {
      const res = await apiPost("reports", {
        target_type: "comment",
        target_id: reportingComment.id,
        reason: reportReason,
      });
      if (res.success) {
        toast.success(tr("Report submitted. Thank you!", "Laporan terkirim. Terima kasih!"));
        setReportingComment(null);
      } else {
        toast.error(res.message || tr("Failed to submit report.", "Gagal mengirim laporan."));
      }
    } finally {
      setIsReporting(false);
    }
  };

  const startReply = (comment: EpisodeComment) => {
    if (!user) {
      promptLogin(tr("Sign in to reply to comments.", "Masuk dulu untuk membalas komentar."));
      return;
    }
    setReplyingTo(comment);
    setTimeout(() => inputRef.current?.focus(), 50);
  };

  if (!open) return null;

  const renderCommentCard = (comment: EpisodeComment, isReply = false) => {
    const authorName = getCommentDisplayName(
      comment,
      tr("Reader", "Pembaca")
    );
    const avatar = getCommentAvatar(comment);
    const liked = isCommentLiked(comment);
    const likesCount = getCommentLikes(comment);
    const isOwn =
      user &&
      (Number(user.id) === Number(comment.user_id) ||
        Number(user.id) === Number(comment.user?.id));

    return (
      <div
        key={comment.id}
        className={isReply ? "pl-3.5 ml-4 border-l-2 space-y-2" : "space-y-2.5"}
        style={isReply ? { borderColor: tokens.border } : undefined}
      >
        <div
          style={{
            backgroundColor: isReply ? tokens.surface : tokens.surfaceAlt,
            borderColor: tokens.border,
          }}
          className="rounded-2xl border p-3.5 space-y-2"
        >
          <div className="flex items-start justify-between gap-2">
            <div className="flex items-center gap-2.5 min-w-0">
              {avatar ? (
                <img
                  src={avatar}
                  alt={authorName}
                  onError={(e) => {
                    applyMediaFallbackOnError(e.currentTarget);
                  }}
                  className="w-7 h-7 rounded-full object-cover shrink-0 border"
                  style={{ borderColor: tokens.border }}
                />
              ) : (
                <div
                  style={{
                    backgroundColor: tokens.accent,
                    color: "#ffffff",
                  }}
                  className="w-7 h-7 rounded-full flex items-center justify-center text-[11px] font-extrabold shrink-0"
                >
                  {authorName.slice(0, 1).toUpperCase()}
                </div>
              )}
              <div className="min-w-0">
                <div className="text-xs font-extrabold truncate">
                  {authorName}
                </div>
                {comment.created_at && (
                  <div
                    style={{ color: tokens.textSecondary }}
                    className="text-[10px] font-medium"
                  >
                    {formatDate(comment.created_at)}
                  </div>
                )}
              </div>
            </div>

            <div className="flex items-center gap-1 shrink-0">
              {isOwn ? (
                <button
                  type="button"
                  onClick={() => handleDeleteComment(comment.id)}
                  title={tr("Delete comment", "Hapus komentar")}
                  className="p-1.5 rounded-lg text-rose-500 hover:bg-rose-500/10 transition cursor-pointer"
                >
                  <Trash2 className="w-3.5 h-3.5" />
                </button>
              ) : user ? (
                <button
                  type="button"
                  onClick={() => {
                    setReportReason("spam");
                    setReportingComment(comment);
                  }}
                  title={tr("Report comment", "Laporkan komentar")}
                  style={{ color: tokens.textSecondary }}
                  className="p-1.5 rounded-lg hover:bg-black/5 transition cursor-pointer"
                >
                  <Flag className="w-3.5 h-3.5" />
                </button>
              ) : null}
            </div>
          </div>

          <p className="text-xs sm:text-[13px] leading-relaxed whitespace-pre-wrap break-words">
            {comment.content}
          </p>

          <div className="flex items-center gap-3 pt-1">
            <button
              type="button"
              onClick={() => handleToggleLikeComment(comment)}
              style={{
                color: liked ? "#f43f5e" : tokens.textSecondary,
              }}
              className="inline-flex items-center gap-1 text-[11px] font-bold hover:opacity-80 transition cursor-pointer"
            >
              <Heart className={`w-3.5 h-3.5 ${liked ? "fill-current" : ""}`} />
              <span className="tabular-nums">{formatNumber(likesCount)}</span>
            </button>

            {!isReply && (
              <button
                type="button"
                onClick={() => startReply(comment)}
                style={{ color: tokens.textSecondary }}
                className="inline-flex items-center gap-1 text-[11px] font-bold hover:opacity-80 transition cursor-pointer"
              >
                <CornerDownRight className="w-3.5 h-3.5" />
                <span>{tr("Reply", "Balas")}</span>
              </button>
            )}
          </div>
        </div>

        {/* Nested replies */}
        {!isReply &&
          Array.isArray(comment.replies) &&
          comment.replies.length > 0 && (
            <div className="space-y-2">
              {comment.replies.map((reply) => renderCommentCard(reply, true))}
            </div>
          )}
      </div>
    );
  };

  return (
    <div
      className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-end sm:items-stretch sm:justify-end"
      onClick={onClose}
    >
      <div
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
          color: tokens.textPrimary,
        }}
        onClick={(e) => e.stopPropagation()}
        className="w-full sm:max-w-md h-[84dvh] sm:h-full rounded-t-3xl sm:rounded-none sm:border-l border-t sm:border-t-0 flex flex-col shadow-2xl overflow-hidden"
      >
        {/* Mobile drag indicator */}
        <div className="sm:hidden flex justify-center pt-2.5 pb-1">
          <div
            style={{ backgroundColor: tokens.border }}
            className="w-10 h-1 rounded-full opacity-70"
          />
        </div>

        {/* Header */}
        <div
          style={{ borderColor: tokens.border }}
          className="px-4 py-3.5 border-b flex items-center justify-between gap-3 shrink-0"
        >
          <div className="min-w-0">
            <div className="flex items-center gap-2">
              <MessageSquare
                style={{ color: tokens.accent }}
                className="w-4 h-4 shrink-0"
              />
              <h3 className="font-display font-extrabold text-sm truncate">
                {tr("Episode Comments", "Komentar Episode")}
              </h3>
              <span
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-2 py-0.5 rounded-full border text-[11px] font-extrabold tabular-nums"
              >
                {formatNumber(totalCount)}
              </span>
            </div>
            {episodeTitle && (
              <p
                style={{ color: tokens.textSecondary }}
                className="text-[11px] truncate mt-0.5"
              >
                {episodeTitle}
              </p>
            )}
          </div>

          <button
            type="button"
            onClick={onClose}
            aria-label={tr("Close comments", "Tutup komentar")}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-2 rounded-xl border hover:opacity-80 transition cursor-pointer shrink-0"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Sort Bar */}
        <div
          style={{ borderColor: tokens.border }}
          className="px-4 py-2 border-b flex items-center justify-between gap-2 shrink-0"
        >
          <span
            style={{ color: tokens.textSecondary }}
            className="text-[11px] font-bold"
          >
            {tr("Sort by", "Urutkan")}
          </span>
          <div
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="inline-flex p-0.5 rounded-xl border"
          >
            <button
              type="button"
              onClick={() => setSort("top")}
              style={{
                backgroundColor: sort === "top" ? tokens.accent : "transparent",
                color: sort === "top" ? "#ffffff" : tokens.textSecondary,
              }}
              className="px-3 py-1 rounded-lg text-[11px] font-bold transition cursor-pointer"
            >
              {tr("Top", "Teratas")}
            </button>
            <button
              type="button"
              onClick={() => setSort("newest")}
              style={{
                backgroundColor:
                  sort === "newest" ? tokens.accent : "transparent",
                color: sort === "newest" ? "#ffffff" : tokens.textSecondary,
              }}
              className="px-3 py-1 rounded-lg text-[11px] font-bold transition cursor-pointer"
            >
              {tr("Newest", "Terbaru")}
            </button>
          </div>
        </div>

        {/* Comment List */}
        <div className="flex-1 overflow-y-auto p-4 space-y-3">
          {isLoading ? (
            <div className="py-12 flex flex-col items-center justify-center gap-2 opacity-70">
              <Loader2 className="w-6 h-6 animate-spin" />
              <span className="text-xs font-semibold">
                {tr("Loading comments...", "Memuat komentar...")}
              </span>
            </div>
          ) : comments.length === 0 ? (
            <div className="py-12 text-center space-y-2">
              <MessageSquare
                style={{ color: tokens.textSecondary }}
                className="w-8 h-8 mx-auto opacity-50"
              />
              <div className="font-display font-bold text-sm">
                {tr("No comments yet", "Belum ada komentar")}
              </div>
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs max-w-[240px] mx-auto"
              >
                {tr(
                  "Be the first to share your thoughts on this episode!",
                  "Jadilah yang pertama berkomentar di episode ini!"
                )}
              </p>
            </div>
          ) : (
            comments.map((c) => renderCommentCard(c, false))
          )}
        </div>

        {/* Composer Footer */}
        <div
          style={{ borderColor: tokens.border, backgroundColor: tokens.surface }}
          className="border-t p-3.5 space-y-2 shrink-0"
        >
          {replyingTo && (
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="px-3 py-1.5 rounded-xl border flex items-center justify-between gap-2 text-[11px]"
            >
              <span className="truncate font-semibold">
                {tr("Replying to", "Membalas")}{" "}
                <strong>
                  @{getCommentDisplayName(replyingTo, tr("Reader", "Pembaca"))}
                </strong>
              </span>
              <button
                type="button"
                onClick={() => setReplyingTo(null)}
                className="p-0.5 rounded hover:bg-black/10 cursor-pointer shrink-0"
              >
                <X className="w-3.5 h-3.5" />
              </button>
            </div>
          )}

          {user ? (
            <form onSubmit={handlePostComment} className="flex items-center gap-2">
              <input
                ref={inputRef}
                type="text"
                value={newComment}
                onChange={(e) => setNewComment(e.target.value)}
                placeholder={
                  replyingTo
                    ? tr("Write a reply...", "Tulis balasan...")
                    : tr("Write a comment...", "Tulis komentar...")
                }
                maxLength={1000}
                className="pop-input flex-1 text-xs py-2.5"
              />
              <button
                type="submit"
                disabled={isPosting || !newComment.trim()}
                className="pop-btn-primary px-3.5 py-2.5 text-xs inline-flex items-center justify-center gap-1.5 cursor-pointer shrink-0"
              >
                {isPosting ? (
                  <Loader2 className="w-4 h-4 animate-spin" />
                ) : (
                  <Send className="w-4 h-4" />
                )}
              </button>
            </form>
          ) : (
            <div className="flex items-center justify-between gap-3 py-1">
              <span
                style={{ color: tokens.textSecondary }}
                className="text-xs font-medium"
              >
                {tr("Sign in to join the discussion", "Masuk untuk ikut berkomentar")}
              </span>
              <Link
                href="/login"
                className="pop-btn-primary px-4 py-2 text-xs shrink-0"
              >
                {tr("Sign In", "Masuk")}
              </Link>
            </div>
          )}
        </div>
      </div>

      {/* Inline Report Modal */}
      {reportingComment && (
        <div
          className="fixed inset-0 z-[60] bg-black/60 flex items-center justify-center p-4"
          onClick={() => setReportingComment(null)}
        >
          <form
            onSubmit={handleSubmitReport}
            onClick={(e) => e.stopPropagation()}
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
            }}
            className="w-full max-w-sm rounded-2xl border p-5 space-y-4 shadow-2xl"
          >
            <div className="flex items-center justify-between">
              <h4 className="font-display font-extrabold text-sm">
                {tr("Report Comment", "Laporkan Komentar")}
              </h4>
              <button
                type="button"
                onClick={() => setReportingComment(null)}
                className="p-1 rounded-lg hover:bg-black/10 cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="space-y-2">
              {[
                { key: "spam", label: tr("Spam or promotion", "Spam atau promosi") },
                {
                  key: "harassment",
                  label: tr("Harassment or hate speech", "Pelecehan atau ujaran kebencian"),
                },
                { key: "spoiler", label: tr("Unmarked spoiler", "Spoiler tanpa peringatan") },
                {
                  key: "inappropriate",
                  label: tr("Inappropriate content", "Konten tidak pantas"),
                },
              ].map((opt) => (
                <label
                  key={opt.key}
                  style={{
                    backgroundColor:
                      reportReason === opt.key ? tokens.surfaceAlt : "transparent",
                    borderColor:
                      reportReason === opt.key ? tokens.accent : tokens.border,
                  }}
                  className="flex items-center gap-2.5 p-2.5 rounded-xl border text-xs font-semibold cursor-pointer"
                >
                  <input
                    type="radio"
                    name="commentReportReason"
                    value={opt.key}
                    checked={reportReason === opt.key}
                    onChange={() => setReportReason(opt.key)}
                  />
                  <span>{opt.label}</span>
                </label>
              ))}
            </div>

            <div className="flex items-center justify-end gap-2">
              <button
                type="button"
                onClick={() => setReportingComment(null)}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-3.5 py-2 rounded-xl border text-xs font-bold cursor-pointer"
              >
                {tr("Cancel", "Batal")}
              </button>
              <button
                type="submit"
                disabled={isReporting}
                className="pop-btn-primary px-4 py-2 text-xs cursor-pointer"
              >
                {isReporting
                  ? tr("Sending...", "Mengirim...")
                  : tr("Submit Report", "Kirim Laporan")}
              </button>
            </div>
          </form>
        </div>
      )}
    </div>
  );
}
