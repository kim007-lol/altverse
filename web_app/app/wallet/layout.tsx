import type { ReactNode } from "react";
import { SessionRouteGuard } from "@/components/shared/session-route-guard";

export default function WalletLayout({ children }: { children: ReactNode }) {
  return <SessionRouteGuard>{children}</SessionRouteGuard>;
}
