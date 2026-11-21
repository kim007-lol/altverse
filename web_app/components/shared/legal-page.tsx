import Link from "next/link";
import type { ReactNode } from "react";

export function LegalPage({ title, children }: { title: string; children: ReactNode }) {
  return (
    <main className="mx-auto w-full max-w-3xl px-4 py-8 sm:py-12">
      <Link href="/" className="text-sm font-semibold underline">Kembali ke beranda</Link>
      <article className="pop-card mt-4 space-y-5 p-5 text-sm leading-relaxed sm:p-8 [&_h2]:font-display [&_h2]:text-base [&_h2]:font-bold [&_section]:space-y-2">
        <h1 className="font-display text-2xl font-extrabold sm:text-3xl">{title}</h1>
        {children}
      </article>
    </main>
  );
}
