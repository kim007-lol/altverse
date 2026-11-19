import test from "node:test";
import assert from "node:assert/strict";
import { safePublicHttpsUrl, safeMusicSource, externalReaderDecision, accumulateForegroundMs,
  EXTERNAL_FRAME_SANDBOX, EXTERNAL_READ_DWELL_MS } from "./external-link-reader.ts";

test("external reader refuses non-public URLs and unapproved sources", () => {
  for (const url of ["javascript:alert(1)", "http://example.com", "https://user:pass@example.com", "https://127.0.0.1", "https://2130706433", "https://[::1]", "https://localhost", "https://localhost.", "https://app.local", "https://example.com:8443"]) {
    assert.equal(safePublicHttpsUrl(url), null, url);
  }
  assert.equal(safePublicHttpsUrl("https://altverse.web.id/read/1"), null);
  assert.equal(safePublicHttpsUrl("https://arbitrary.altverse.web.id/read/1"), null);
  assert.equal(safePublicHttpsUrl("https://altverse.web.id./read/1"), null);
  assert.equal(safePublicHttpsUrl("https://nested.any.altverse.web.id./read/1"), null);
  const base = { external_url: "https://stories.example.com/story", external_embeddable: true };
  assert.equal(externalReaderDecision(base).mode, "unavailable");
  assert.equal(externalReaderDecision({ ...base, external_review_status: "pending_review" }).url, null);
  assert.equal(externalReaderDecision({ ...base, external_review_status: "approved" }).mode, "iframe");
  assert.equal(externalReaderDecision({ ...base, external_embeddable: false, external_review_status: "approved" }).mode, "external_card");
  assert.equal(externalReaderDecision({ ...base, external_review_status: "approved" }, "https://stories.example.com").mode, "unavailable");
  assert.equal(EXTERNAL_FRAME_SANDBOX, "allow-scripts allow-same-origin");
});

test("BGM accepts safe upload keys or public HTTPS, not script/private refs", () => {
  assert.equal(safeMusicSource("episodes/sound.mp3"), "episodes/sound.mp3");
  assert.equal(safeMusicSource("https://cdn.example.com/sound.mp3?token=x"), "https://cdn.example.com/sound.mp3?token=x");
  assert.equal(safeMusicSource("https://img.altverse.web.id/episodes/song.mp3"), "https://img.altverse.web.id/episodes/song.mp3");
  for (const prefix of ["episodes", "avatars", "banners", "covers", "classic", "music", "assets", "wallpapers"]) {
    assert.equal(safeMusicSource(`${prefix}/song.mp3`), `${prefix}/song.mp3`);
    assert.equal(safeMusicSource(`r2://${prefix}/song.mp3`), `r2://${prefix}/song.mp3`);
  }
  for (const url of ["javascript:alert(1)", "data:audio/mp3,a", "http://cdn.example.com/a.mp3", "proofs/private.mp3", "r2://proofs/private.mp3", "audio/song.mp3", "episodes/../proofs/x", "https://10.1.1.1/a.mp3", "https://cdn.example.com/proofs/private.png", "https://cdn.example.com/prefix/proofs/private.png", "https://cdn.example.com/private/a.mp3", "https://cdn.example.com/%70roofs/a.png", "https://cdn.example.com/song.mp3#fragment", `r2://music/${"a".repeat(503)}`]) assert.equal(safeMusicSource(url), null, url);
});

test("qualified dwell requires fifteen foreground seconds and pauses hidden/unfocused time", () => {
  let elapsed = 0;
  for (let n = 0; n < 14; n++) elapsed = accumulateForegroundMs(elapsed, 1000, true, true);
  assert.ok(elapsed < EXTERNAL_READ_DWELL_MS);
  elapsed = accumulateForegroundMs(elapsed, 20000, false, true);
  elapsed = accumulateForegroundMs(elapsed, 20000, true, false);
  assert.equal(elapsed, 14000);
  elapsed = accumulateForegroundMs(elapsed, 1000, true, true);
  assert.equal(elapsed, EXTERNAL_READ_DWELL_MS);
});
