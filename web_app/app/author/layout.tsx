import type { ReactNode } from "react";
import { SessionRouteGuard } from "@/components/shared/session-route-guard";

export default function AuthorLayout({ children }: { children: ReactNode }) {
  return <SessionRouteGuard>{children}</SessionRouteGuard>;
}
