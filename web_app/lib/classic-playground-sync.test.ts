import { test } from "node:test";
import assert from "node:assert/strict";
import {
  buildCloudSyncPlan,
  createEmptyLocalClassicDraft,
  loadLocalClassicDraft,
  playgroundTargetsEpisode,
  type StorageLike,
} from "./classic-local-draft.ts";
import { prepareClassicPlaygroundSync } from "./classic-playground-sync.ts";

function store(): StorageLike {
  const map = new Map<string, string>();
  return {
    getItem: (key) => map.get(key) ?? null,
    setItem: (key, value) => { map.set(key, value); },
    removeItem: (key) => { map.delete(key); },
  };
}

test("handoff resumes episode and cast failures without duplicating the serial or episode", async () => {
  const storage = store();
  let series = 0, episodes = 0, characters = 0;
  const draft = {
    ...createEmptyLocalClassicDraft("Hujan"),
    characters: [{ char_key: "raka", display_name: "Raka" }],
  };
  const cloud = {
    series: async () => { series++; return 50; },
    episode: async () => { if (++episodes === 1) throw Error("episode rejected"); return 77; },
    character: async () => { if (++characters === 1) throw Error("cast rejected"); },
  };
  const run = (account: string) => prepareClassicPlaygroundSync(
    loadLocalClassicDraft(storage) ?? draft, account, cloud, storage,
  );
  await assert.rejects(run("1"), /episode rejected/);
  assert.equal(loadLocalClassicDraft(storage)?.cloudTarget?.seriesId, 50);
  await assert.rejects(run("2"), /akun lain/);
  await assert.rejects(run("1"), /cast rejected/);
  assert.equal(playgroundTargetsEpisode(loadLocalClassicDraft(storage)!, "1", 50, 77), false);
  const target = await run("1");
  assert.equal(target.episodeId, 77);
  await run("1");
  assert.deepEqual([series, episodes, characters], [1, 2, 2]);
  const saved = loadLocalClassicDraft(storage)!;
  assert.equal(saved.title, "Hujan");
  assert.equal(playgroundTargetsEpisode(saved, "1", 50, 77), true);
  assert.equal(playgroundTargetsEpisode(saved, "2", 50, 77), false);
  assert.equal(playgroundTargetsEpisode(saved, "1", 50, 99), false);
});

test("old Playground post and narration drafts import content the canvas can display", () => {
  const draft = createEmptyLocalClassicDraft("Hujan");
  const messages = [
    { text: "Hujan turun", senderId: "raka", time: "21:16" },
    { text: "Tunggu aku", senderId: "me", time: "21:17" },
  ];
  draft.panels = [
    { local_id: "p1", mode: "post", skin: "twitter", doc_json: { messages } },
    { local_id: "p2", mode: "narration", skin: "light", doc_json: { messages } },
  ];
  const [post, note] = buildCloudSyncPlan(draft).panelPayloads;
  assert.equal(post.doc_json.postText, "Hujan turun");
  assert.equal((post.doc_json.replies as { text: string }[])[0].text, "Tunggu aku");
  assert.equal((note.doc_json as Record<string, unknown>).title, "Hujan");
  assert.deepEqual((note.doc_json as Record<string, unknown>).paragraphs, ["Hujan turun", "Tunggu aku"]);
});

test("selected existing series creates the next episode and namespaces cast without overwriting original identities", async () => {
  const storage = store();
  const draft = { ...createEmptyLocalClassicDraft("Hujan"), characters: [{ char_key: "lead", display_name: "Raka" }], panels: [{ local_id: "p1", mode: "chat", skin: "whatsapp", doc_json: { contactId: "lead", messages: [{ senderId: "lead", text: "Hai" }], participantNameOverrides: { lead: "Kak Raka" } } }] };
  let validated = 0;
  const target = await prepareClassicPlaygroundSync(draft, "1", {
    series: async () => { throw new Error("must not create series"); },
    episode: async (id, payload) => { assert.equal(id, 50); assert.equal(payload.episode_number, 4); return 77; },
    character: async (_, payload) => { assert.notEqual(payload.char_key, "lead"); },
    validateDestination: async () => { validated++; },
  }, storage, { seriesId: 50, episodeNumber: 4 });
  assert.equal(validated, 1);
  assert.equal(target.episodeId, 77);
  const pending = loadLocalClassicDraft(storage)!;
  const renamed = pending.characters[0].char_key;
  assert.equal(pending.panels[0].doc_json.contactId, renamed);
  assert.deepEqual(pending.panels[0].doc_json.participantNameOverrides, { [renamed]: "Kak Raka" });
  assert.equal(draft.characters[0].char_key, "lead");
});

test("existing episode validation failure never checkpoints or overwrites a draft", async () => {
  const storage = store();
  const draft = createEmptyLocalClassicDraft("Hujan");
  const cloud = {
    series: async () => { throw new Error("unexpected write"); },
    episode: async () => { throw new Error("unexpected write"); },
    character: async () => { throw new Error("unexpected write"); },
    validateDestination: async () => { throw new Error("Episode sudah berisi slide"); },
  };
  await assert.rejects(prepareClassicPlaygroundSync(draft, "1", cloud, storage, { seriesId: 50, episodeId: 77, episodeNumber: 2 }), /sudah berisi slide/);
  assert.equal(loadLocalClassicDraft(storage), null);
});
