"use client";

import React, { Suspense } from "react";
import { ClassicStudioWorkspace } from "@/components/studio/classic/ClassicStudioWorkspace";

export default function ClassicStudioPage() {
  return (
    <Suspense
      fallback={
        <div className="flex min-h-screen items-center justify-center bg-[#0D0F14] text-sm text-slate-400">
          Memuat AU Classic Studio...
        </div>
      }
    >
      <ClassicStudioWorkspace />
    </Suspense>
  );
}
