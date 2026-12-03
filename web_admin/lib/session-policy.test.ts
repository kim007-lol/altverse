import test from "node:test";
import assert from "node:assert/strict";
import { adminSessionUsable } from "./session-policy.ts";

test("Admin UI expires the original eight-hour session across refresh", () => {
  const now = Date.now();
  const token = (claims: object) => `header.${Buffer.from(JSON.stringify(claims)).toString("base64url")}.signature`;
  assert.equal(adminSessionUsable(token({ role: "admin", iat: now / 1000, exp: now / 1000 + 3600 }), now), true);
  assert.equal(adminSessionUsable(token({ role: "admin", iat: now / 1000 + 10, exp: now / 1000 + 3600 }), now), true);
  assert.equal(adminSessionUsable(token({ role: "admin", iat: now / 1000 + 3600, exp: now / 1000 + 7200 }), now), false);
  assert.equal(adminSessionUsable(token({ role: "admin", auth_time: now / 1000 - 9 * 3600, iat: now / 1000, exp: now / 1000 + 3600 }), now), false);
  assert.equal(adminSessionUsable(token({ role: "admin", iat: now / 1000 - 5 * 86400, exp: now / 1000 + 3600 }), now), false);
  assert.equal(adminSessionUsable(token({ role: "reader", iat: now / 1000, exp: now / 1000 + 3600 }), now), false);
  assert.equal(adminSessionUsable("broken", now), false);
});
