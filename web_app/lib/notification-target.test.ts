import test from "node:test";
import assert from "node:assert/strict";
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import {
  parseWebNotificationData,
  resolveWebNotificationTarget,
} from "./notification-target.ts";
import { buildPromoCaption, sanitizeFase6Text } from "./classic-fase6-logic.ts";

test("parseWebNotificationData handles object and serialized JSON string", () => {
  assert.deepEqual(parseWebNotificationData({ series_id: 5 }), { series_id: 5 });
  assert.deepEqual(
    parseWebNotificationData('{"series_id":12,"episode_id":34}'),
    { series_id: 12, episode_id: 34 }
  );
  assert.deepEqual(parseWebNotificationData("not-json"), {});
});

test("resolveWebNotificationTarget maps reader, author, and admin backlinks in en default and id", () => {
  assert.deepEqual(
    resolveWebNotificationTarget({
      type: "new_episode",
      data: { series_id: 5, episode_id: 11 },
    }),
    { href: "/read/5/11", label: "Read Episode" }
  );
  assert.deepEqual(
    resolveWebNotificationTarget(
      {
        type: "new_episode",
        data: { series_id: 5, episode_id: 11 },
      },
      "reader",
      "id"
    ),
    { href: "/read/5/11", label: "Baca Episode" }
  );
  assert.deepEqual(
    resolveWebNotificationTarget({
      type: "new_series",
      data: { series_id: 9, author_id: 42 },
    }),
    { href: "/series/9", label: "Read Series" }
  );
  assert.deepEqual(
    resolveWebNotificationTarget({
      type: "new_follower",
      data: { follower_id: 10 },
    }),
    { href: "/u/10", label: "View Profile" }
  );
  assert.deepEqual(
    resolveWebNotificationTarget({
      type: "announcement",
      data: { category: "withdrawal_processed" },
    }),
    { href: "/author/withdrawals", label: "View Withdrawals" }
  );
  assert.deepEqual(
    resolveWebNotificationTarget({
      type: "announcement",
      data: { action_url: "/author/42" },
    }),
    { href: "/author-profile/42", label: "View Author" }
  );
  assert.deepEqual(
    resolveWebNotificationTarget({
      type: "announcement",
      data: { action_url: "https://altverse.web.id/series/senja-kampus/2?panel=pan-a" },
    }),
    { href: "/series/senja-kampus/2?panel=pan-a", label: "Read Episode" }
  );
  assert.deepEqual(
    resolveWebNotificationTarget({
      type: "announcement",
      data: { action_url: "https://altverse.web.id/series/5/episodes/11?panel=p1" },
    }),
    { href: "/series/5/11?panel=p1", label: "Read Episode" }
  );
  assert.equal(
    resolveWebNotificationTarget({
      type: "announcement",
      data: { action_url: "https://evil.example/series/1" },
    }),
    null
  );
});

test("studio text sanitizer and promo caption never emit em dash", () => {
  assert.equal(sanitizeFase6Text("Tes \u2014 caption"), "Tes - caption");
  const caption = buildPromoCaption({
    seriesTitle: "Judul \u2014 A",
    episodeTitle: "Ep 1",
    panelCount: 3,
  });
  assert.equal(caption.includes("\u2014"), false);
});

test("web_app source contains zero literal em dash characters", () => {
  const offenders: string[] = [];
  const walk = (dir: string) => {
    for (const entry of readdirSync(dir)) {
      if (entry === "node_modules" || entry === ".next") continue;
      const full = join(dir, entry);
      const st = statSync(full);
      if (st.isDirectory()) {
        walk(full);
      } else if (/\.(ts|tsx|js|jsx|css)$/.test(entry)) {
        const content = readFileSync(full, "utf8");
        if (content.includes("\u2014")) {
          offenders.push(full);
        }
      }
    }
  };
  for (const sub of ["../app", "../components", "../lib"]) {
    walk(fileURLToPath(new URL(sub, import.meta.url)));
  }
  assert.deepEqual(offenders, []);
});
