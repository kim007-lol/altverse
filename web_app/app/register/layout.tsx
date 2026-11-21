import type { ReactNode } from "react";
import { SessionRouteGuard } from "@/components/shared/session-route-guard";

export default function RegisterLayout({ children }: { children: ReactNode }) {
  return <SessionRouteGuard entry>{children}</SessionRouteGuard>;
}
