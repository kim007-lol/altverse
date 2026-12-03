"use client";

import { useEffect } from "react";
import { useRouter } from "next/navigation";
import { useAuthStore } from "@/lib/auth-store";
import { Sidebar } from "@/components/shared/sidebar";

export default function DashboardLayout({ children }: { children: React.ReactNode }) {
  const router = useRouter();
  const { user, hydrated } = useAuthStore();

  useEffect(() => {
    if (hydrated && (!user || user.role !== "admin")) {
      router.replace("/login");
    }
  }, [hydrated, user, router]);

  // Wait for localStorage rehydration before deciding; redirecting on the
  // first paint used to bounce authenticated admins back to /login on refresh.
  if (!hydrated || !user || user.role !== "admin") return null;

  return (
    <div className="flex h-dvh flex-col overflow-hidden md:flex-row">
      <Sidebar />
      <main className="min-h-0 min-w-0 flex-1 overflow-y-auto bg-muted/30 p-4 md:p-6">{children}</main>
    </div>
  );
}
