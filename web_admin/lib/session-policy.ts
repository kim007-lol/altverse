// These checks only hide stale UI. The API validates the signature and deadline.
const CLOCK_SKEW_MS = 5 * 60 * 1000;

export function adminSessionUsable(token: string, now = Date.now()): boolean {
  try {
    const part = token.split(".")[1];
    if (!part) return false;
    const claims = JSON.parse(atob(part.replace(/-/g, "+").replace(/_/g, "/")));
    const started = Number(claims.auth_time || claims.iat);
    return claims.role === "admin" && Number(claims.exp) * 1000 > now &&
      Number.isFinite(started) && started > 0 && started * 1000 <= now + CLOCK_SKEW_MS &&
      now < started * 1000 + 8 * 60 * 60 * 1000;
  } catch { return false; }
}
