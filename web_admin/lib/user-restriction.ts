export type UserRestrictionMode = "day" | "week" | "month" | "custom" | "permanent";
export type UserRestriction = { status: "active" | "banned" | "suspended"; banned_until?: string | null };

export function buildUserRestriction(mode: UserRestrictionMode, customUntil: string, now = Date.now()): UserRestriction {
  if (mode === "permanent") return { status: "banned" };
  const days = mode === "day" ? 1 : mode === "week" ? 7 : mode === "month" ? 30 : null;
  const until = days === null ? new Date(customUntil).getTime() : now + days * 86_400_000;
  if (!Number.isFinite(until) || until <= now) {
    throw new Error("Pilih tanggal dan waktu berakhir yang masih akan datang.");
  }
  return { status: "suspended", banned_until: new Date(until).toISOString() };
}

export function restrictionLabel(user: UserRestriction): string {
  if (user.status === "active") return "Aktif";
  if (user.status === "suspended") return "Ban sementara";
  return "Ban permanen";
}
