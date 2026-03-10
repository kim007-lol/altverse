import type { Metadata } from "next";
import { PrivacyPolicyPageView } from "@/components/shared/legal-page";

export const metadata: Metadata = {
  title: "Privacy Policy - AltVerse",
  description:
    "Official Privacy Policy for AltVerse (Alternative Universe) - com.altverse.app in compliance with Google Play Store standards and user data protection.",
};

export default function PrivacyPolicyPage() {
  return <PrivacyPolicyPageView />;
}
