import type { Metadata } from "next";
import { TermsPageView } from "@/components/shared/legal-page";

export const metadata: Metadata = { title: "AltVerse Terms of Service" };

export default function TermsPage() {
  return <TermsPageView />;
}
