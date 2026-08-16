import { redirect } from "next/navigation";

const ADMIN_PORTAL_URL =
  process.env.NEXT_PUBLIC_ADMIN_URL || "https://admin.altverse.web.id/login";

export default function AdminPortalRedirectPage() {
  redirect(ADMIN_PORTAL_URL);
}
