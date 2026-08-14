import test from "node:test";
import assert from "node:assert/strict";
import { buildUserRestriction, restrictionLabel } from "./user-restriction.ts";

test("temporary bans send a future RFC3339 deadline and permanent bans stay explicit", () => {
  const now = Date.parse("2026-11-21T12:00:00Z");
  for (const [mode, days] of [["day", 1], ["week", 7], ["month", 30]] as const) {
    assert.deepEqual(buildUserRestriction(mode, "", now), {
      status: "suspended", banned_until: new Date(now + days * 86_400_000).toISOString(),
    });
  }
  assert.deepEqual(buildUserRestriction("permanent", "", now), { status: "banned" });
});

test("custom deadlines preserve the instant and reject invalid or elapsed dates", () => {
  const now = Date.parse("2026-11-21T12:00:00Z");
  assert.deepEqual(buildUserRestriction("custom", "2026-11-22T19:00:00+07:00", now), {
    status: "suspended", banned_until: "2026-11-22T12:00:00.000Z",
  });
  for (const value of ["", "not-a-date", "2026-11-20T12:00:00Z", "2026-11-21T12:00:00Z"]) {
    assert.throws(() => buildUserRestriction("custom", value, now), /masih akan datang/);
  }
});

test("temporary restrictions are never labeled as a permanent ban", () => {
  assert.equal(restrictionLabel({ status: "suspended" }), "Ban sementara");
  assert.equal(restrictionLabel({ status: "banned" }), "Ban permanen");
  assert.equal(restrictionLabel({ status: "active" }), "Aktif");
});
