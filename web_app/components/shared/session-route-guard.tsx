"use client";

import { Fragment, useEffect, useRef, type ReactNode } from "react";
import { usePathname, useRouter } from "next/navigation";
import { readSafeNextPathFromLocation } from "@/components/shared/google-sign-in-button";
import { useAuthStore } from "@/lib/auth-store";
import { useTranslation } from "@/lib/use-translation";

export function SessionRouteGuard({
  children,
  entry = false,
  requiredRole,
}: {
  children: ReactNode;
  entry?: boolean;
  requiredRole?: "author";
}) {
  const router = useRouter();
  const pathname = usePathname();
  const { tr } = useTranslation();
  const isInitialized = useAuthStore((state) => state.isInitialized);
  const userId = useAuthStore((state) => state.user?.id);
  const role = useAuthStore((state) => state.user?.role);
  const checkedInitialEntry = useRef(false);

  useEffect(() => {
    if (!isInitialized) return;

    if (entry) {
      if (checkedInitialEntry.current) return;
      checkedInitialEntry.current = true;
      if (userId) {
        const fallback = role === "author" ? "/author/dashboard" : "/";
        router.replace(readSafeNextPathFromLocation() ?? fallback);
      }
      return;
    }

    if (!userId) {
      const next = pathname + window.location.search + window.location.hash;
      router.replace(`/login?next=${encodeURIComponent(next)}`);
    } else if (requiredRole && role !== requiredRole) {
      router.replace("/?notice=author-required");
    }
  }, [entry, isInitialized, pathname, requiredRole, role, router, userId]);

  if (!isInitialized || (entry ? userId : !userId) || (!entry && requiredRole && role !== requiredRole)) {
    return (
      <p className="p-4 text-center text-sm" role="status">
        {tr("Checking account session...", "Memeriksa sesi akun...")}
      </p>
    );
  }

  return <Fragment key={`${userId ?? "guest"}:${role ?? "guest"}`}>{children}</Fragment>;
}
