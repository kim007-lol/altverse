"use client";

import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { useState, useEffect } from "react";
import { Toaster } from "@/components/ui/sonner";
import { rehydrateAuth } from "./auth-store";

export function Providers({ children }: { children: React.ReactNode }) {
  const [client] = useState(() => new QueryClient({
    defaultOptions: {
      queries: {
        retry: 1,
        staleTime: 30_000,
        // Bawaan React Query menahan cache 5 menit setelah komponen terakhir
        // lepas; dua menit cukup untuk navigasi antar halaman admin dan
        // menjaga entri pencarian lama tidak menumpuk tanpa batas.
        gcTime: 120_000,
        // Tanpa ini, setiap alt-tab memicu ulang SEMUA query yang sudah stale
        // — di halaman finance itu tiga request sekaligus hanya karena kembali
        // ke jendela browser. Data admin dibaca ulang lewat invalidation
        // setelah mutasi, bukan lewat fokus jendela.
        refetchOnWindowFocus: false,
      },
    },
  }));

  useEffect(() => {
    rehydrateAuth();
  }, []);

  return (
    <QueryClientProvider client={client}>
      {children}
      <Toaster richColors position="top-right" />
    </QueryClientProvider>
  );
}
