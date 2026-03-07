import type { Metadata } from "next";
import { DeleteAccountPageView } from "@/components/shared/legal-page";

export const metadata: Metadata = { title: "Delete AltVerse Account and Data" };

export default function DeleteAccountPage() {
  return <DeleteAccountPageView />;
}
