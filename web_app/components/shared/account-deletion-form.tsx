"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState, type FormEvent } from "react";
import { toast } from "sonner";
import { useAuthStore } from "@/lib/auth-store";
import { useTranslation } from "@/lib/use-translation";

const RETURN_TO_DELETION = "/login?next=%2Fdelete-account";

type DeletionOptions = {
  password_required: boolean;
  google_reauth_required?: boolean;
};

export function AccountDeletionForm() {
  const ready = useAuthStore((state) => state.isInitialized);
  const userId = useAuthStore((state) => state.user?.id);
  const { legal } = useTranslation();
  const f = legal.deleteAccount.form;

  if (!ready) return <p role="status">{f.checkingSession}</p>;
  if (!userId) {
    return (
      <Link href={RETURN_TO_DELETION} className="pop-btn-primary inline-block px-4 py-2">
        {f.signInToDelete}
      </Link>
    );
  }
  return <ConfirmedDeletion key={userId} userId={userId} />;
}

function ConfirmedDeletion({ userId }: { userId: number }) {
  const router = useRouter();
  const logout = useAuthStore((state) => state.logout);
  const { locale, legal } = useTranslation();
  const f = legal.deleteAccount.form;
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
          credentials: "same-origin",
          cache: "no-store",
          headers: { "Accept-Language": locale },
          signal: controller.signal,
        });
        const json = await response.json();
        if (
          !response.ok ||
          json?.success !== true ||
          typeof json?.data?.password_required !== "boolean"
        ) {
          throw new Error(f.optionsUnavailable);
        }
        if (!controller.signal.aborted) setOptions(json.data);
      } catch {
        if (!controller.signal.aborted) setLoadError(true);
      }
    }
    void load();
    return () => controller.abort();
  }, [attempt, locale, f.optionsUnavailable]);

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (
      pending.current ||
      !options ||
      !confirmed ||
      !answer ||
      useAuthStore.getState().user?.id !== userId
    ) {
      return;
    }
    const normalizedConfirm = answer.trim().toUpperCase();
    if (
      !options.password_required &&
      normalizedConfirm !== "DELETE" &&
      normalizedConfirm !== "HAPUS"
    ) {
      setError(f.confirmKeywordError);
      return;
    }
    pending.current = true;
    setSending(true);
    setError("");
    try {
      const response = await fetch("/api/proxy/auth/account", {
        method: "DELETE",
        credentials: "same-origin",
        headers: {
          "Content-Type": "application/json",
          "Accept-Language": locale,
        },
        body: JSON.stringify(
          options.password_required
            ? { password: answer }
            : { confirmation: normalizedConfirm }
        ),
      });
      const json =
        response.status === 204
          ? { success: true }
          : await response.json().catch(() => null);
      if (!response.ok || json?.success !== true) {
        if (json?.code === "google_reauth_required") {
          setOptions({ password_required: true, google_reauth_required: true });
          setAnswer("");
        }
        setError(json?.message || f.deleteFailedFallback);
        return;
      }
      if (useAuthStore.getState().user?.id !== userId) return;
      await logout({ localOnly: true });
      toast.success(f.deletedSuccessToast);
      router.replace("/");
      router.refresh();
    } catch {
      setError(f.networkError);
    } finally {
      pending.current = false;
      setSending(false);
    }
  }

  if (loadError) {
    return (
      <div role="alert" className="space-y-2">
        <p>{f.loadErrorText}</p>
        <button
          type="button"
          className="pop-btn-outline px-3 py-2"
          onClick={() => {
            setLoadError(false);
            setAttempt((value) => value + 1);
          }}
        >
          {f.retry}
        </button>
      </div>
    );
  }
  if (!options) return <p role="status">{f.loadingOptions}</p>;

  return (
    <form
      onSubmit={submit}
      className="space-y-4 rounded-xl border border-[var(--border-color)] p-4"
    >
      <h2>{f.heading}</h2>
      {options.google_reauth_required && (
        <p>
          {f.googleReauthPrefix}
          <button
            className="underline"
            type="button"
            onClick={async () => {
              if (pending.current) return;
              pending.current = true;
              setSending(true);
              await logout();
              router.replace(RETURN_TO_DELETION);
            }}
          >
            {f.googleReauthAction}
          </button>
          .
        </p>
      )}
      <label className="block space-y-1">
        <span>
          {options.password_required ? f.passwordLabel : f.confirmKeywordLabel}
        </span>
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
        <input
          type="checkbox"
          checked={confirmed}
          disabled={sending}
          required
          onChange={(event) => setConfirmed(event.target.checked)}
          className="mt-1"
        />
        <span>{f.permanentCheckbox}</span>
      </label>
      {error && (
        <p className="text-[var(--danger)]" role="alert">
          {error}
        </p>
      )}
      <button
        type="submit"
        disabled={sending || !confirmed || !answer}
        className="rounded-lg bg-red-700 px-4 py-2 font-bold text-white disabled:opacity-60"
      >
        {sending ? f.processing : f.submitButton}
      </button>
    </form>
  );
}
