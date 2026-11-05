import type { Metadata } from "next";
import "./globals.css";
import { AppProviders } from "@/lib/providers";

export const metadata: Metadata = {
  title: "Altverse — Platform Baca & Studio AU Interaktif",
  description:
    "Baca komik, cerita Alternative Universe (AU) Klasik & Modern Phone interaktif, atau bangun karyamu di Altverse Studio.",
};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html lang="id" suppressHydrationWarning>
      <body>
        <AppProviders>{children}</AppProviders>
      </body>
    </html>
  );
}

