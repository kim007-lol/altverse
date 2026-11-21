"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState, type FormEvent } from "react";
import { toast } from "sonner";
import { useAuthStore } from "@/lib/auth-store";

const RETURN_TO_DELETION = "/login?next=%2Fdelete-account";

type DeletionOptions = {
  password_required: boolean;
  google_reauth_required?: boolean;
};

export function AccountDeletionForm() {
  const ready = useAuthStore((state) => state.isInitialized);
  const userId = useAuthStore((state) => state.user?.id);
  if (!ready) return <p role="status">Memeriksa sesi akun...</p>;
  if (!userId) {
    return <Link href={RETURN_TO_DELETION} className="pop-btn-primary inline-block px-4 py-2">Masuk untuk menghapus akun</Link>;
  }
  return <ConfirmedDeletion key={userId} userId={userId} />;
}

function ConfirmedDeletion({ userId }: { userId: number }) {
  const router = useRouter();
  const logout = useAuthStore((state) => state.logout);
  const [options, setOptions] = useState<DeletionOptions | null>(null);
  const [attempt, setAttempt] = useState(0);
  const [loadError, setLoadError] = useState(false);
  const [confirmed, setConfirmed] = useState(false);
  const [answer, setAnswer] = useState("");
  const [sending, setSending] = useState(false);
  const [error, setError] = useState("");
  const pending = useRef(false);

  useEffect(() => {
    const controller = new AbortController();
    async function load() {
      try {
        const response = await fetch("/api/proxy/auth/account", {
          credentials: "same-origin", cache: "no-store", signal: controller.signal,
        });
        const json = await response.json();
        if (!response.ok || json?.success !== true || typeof json?.data?.password_required !== "boolean") {
          throw new Error("Opsi konfirmasi tidak tersedia");
        }
        if (!controller.signal.aborted) setOptions(json.data);
      } catch {
        if (!controller.signal.aborted) setLoadError(true);
      }
    }
    void load();
    return () => controller.abort();
  }, [attempt]);

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (pending.current || !options || !confirmed || !answer || useAuthStore.getState().user?.id !== userId) return;
    if (!options.password_required && answer !== "HAPUS") {
      setError("Ketik HAPUS untuk mengonfirmasi.");
      return;
    }
    pending.current = true;
    setSending(true);
    setError("");
    try {
      const response = await fetch("/api/proxy/auth/account", {
        method: "DELETE",
        credentials: "same-origin",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(options.password_required ? { password: answer } : { confirmation: answer }),
      });
      const json = response.status === 204 ? { success: true } : await response.json().catch(() => null);
      if (!response.ok || json?.success !== true) {
        if (json?.code === "google_reauth_required") {
          setOptions({ password_required: true, google_reauth_required: true });
          setAnswer("");
        }
        setError(json?.message || "Akun belum dihapus. Periksa konfirmasi atau coba masuk kembali.");
        return;
      }
      if (useAuthStore.getState().user?.id !== userId) return;
      await logout();
      toast.success("Akun berhasil dihapus.");
      router.replace("/");
      router.refresh();
    } catch {
      setError("Gagal menghubungi server. Periksa koneksi lalu coba lagi.");
    } finally {
      pending.current = false;
      setSending(false);
    }
  }

  if (loadError) return (
    <div role="alert" className="space-y-2">
      <p>Belum bisa memuat pilihan konfirmasi. Periksa koneksi atau masuk kembali.</p>
      <button type="button" className="pop-btn-outline px-3 py-2" onClick={() => {
        setLoadError(false);
        setAttempt((value) => value + 1);
      }}>Coba lagi</button>
    </div>
  );
  if (!options) return <p role="status">Memuat pilihan konfirmasi...</p>;

  return (
    <form onSubmit={submit} className="space-y-4 rounded-xl border border-[var(--border-color)] p-4">
      <h2>Konfirmasi penghapusan</h2>
      {options.google_reauth_required && (
        <p>
          Jika kamu masuk dengan Google dan tidak memiliki kata sandi Altverse,{" "}
          <button className="underline" type="button" onClick={async () => {
            if (pending.current) return;
            pending.current = true;
            setSending(true);
            await logout();
            router.replace(RETURN_TO_DELETION);
          }}>keluar dan masuk kembali dengan Google</button>.
        </p>
      )}
      <label className="block space-y-1">
        <span>{options.password_required ? "Kata sandi akun" : "Ketik HAPUS untuk melanjutkan"}</span>
        <input
          className="pop-input w-full"
          type={options.password_required ? "password" : "text"}
          autoComplete={options.password_required ? "current-password" : "off"}
          value={answer}
          onChange={(event) => setAnswer(event.target.value)}
          disabled={sending}
          required
        />
      </label>
      <label className="flex items-start gap-2">
        <input type="checkbox" checked={confirmed} disabled={sending} required
          onChange={(event) => setConfirmed(event.target.checked)} className="mt-1" />
        <span>Saya ingin menghapus akun ini secara permanen.</span>
      </label>
      {error && <p className="text-[var(--danger)]" role="alert">{error}</p>}
      <button
        type="submit"
        disabled={sending || !confirmed || !answer}
        className="rounded-lg bg-red-700 px-4 py-2 font-bold text-white disabled:opacity-60"
      >
        {sending ? "Memproses..." : "Hapus akun permanen"}
      </button>
    </form>
  );
}
