import type { Metadata } from "next";
import { EulaPageView } from "@/components/shared/legal-page";

export const metadata: Metadata = { title: "AltVerse User Agreement (EULA)" };

export default function EulaPage() {
  return <EulaPageView />;
}
