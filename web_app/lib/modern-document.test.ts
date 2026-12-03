import { readFileSync } from "node:fs";
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  addScene,
  normalizeModernDocument,
  updateScene,
  removeScene,
  readModernRecovery,
  replaceCharacters,
  characterList,
  validateModernDocument,
  modernMediaIssue,
} from "./modern-document.ts";
import {
  initialModernFlow,
  stepModernFlow,
  chooseModernFlow,
  acceptModernGate,
  activeModernScene,
  restoreModernFlow,
  resolvedModernEnding,
  modernAppStatus,
  modernPhotoChoices,
  modernPhotoUrl,
  withModernAppStatus,
} from "./modern-flow.ts";
test('QC10 terminal metadata and transcript arrays reopen without ambiguous nodes', () => {
  const doc = normalizeModernDocument({ phone: {format_version:2}, script: { format_version:2, flow: { scenes: [{id:'call', type:'call', transcript:[{sender:'Arka',text:'Halo'}, 'Aku di sini'],next:'end'}, {id:'end',type:'blackout',text:'Tamat'}],endings:{end:{title:'Akhir',presentation:'note'}} } } });
  assert.equal(doc.script.flow.scenes[0].transcript, 'Halo\nAku di sini');
  assert.equal(doc.script.flow.scenes[1].title, 'Akhir');
  assert.deepEqual(doc.script.flow.endings, {});
  const changed = updateScene(doc, 'end', {title:'Akhir baru'});
  assert.equal(changed.script.flow.scenes[1].title, 'Akhir baru');
  assert.deepEqual(changed.script.flow.endings, {});
});

test('QC10 media validation distinguishes HTTPS source media from internal app pages', () => {
  for (const raw of ['http://example.com/clip','https://altverse.web.id/page','https://localhost/clip','https://127.0.0.1/clip','https://[::1]/clip']) assert.ok(modernMediaIssue(raw),raw);
  for (const raw of ['https://example.com/video#bab-3','assets/photo.png','https://img.altverse.web.id/assets/photo.png','https://api.altverse.web.id/api/v1/images/assets/photo.png']) assert.equal(modernMediaIssue(raw),null,raw);
});

const fixture = () =>
  normalizeModernDocument({
    format_version: 2,
    unknown_root: { retain: true },
    phone: {
      format_version: 2,
      device: {
        owner: "Laras",
        start_minute: 1397,
        start_date: "Senin, 16 November 2026",
        custom: { keep: 1 },
        home_screen: { apps: ["chat", "notes"], dock: ["phone"], widgets: [] },
      },
      characters: {
        owner: { id: "laras", name: "Laras", role: "owner" },
        companion: { id: "raka", name: "Raka", role: "companion" },
        people: [],
      },
      apps: {
        notes: [{ id: "note1", title: "Lampu", body: "JENDELA" }],
        social: { posts: [{ id: "post1", text: "Hujan" }] },
        mail: [{ id: "m", subject: "Arsip", body: "Menunggu" }],
        custom_app: { retained: 42 },
      },
    },
    script: {
      format_version: 2,
      custom_script: true,
      flow: {
        start: "a",
        scenes: [
          {
            id: "a",
            type: "chat",
            contact: "raka",
            messages: [
              {
                sender: "them",
                text: "Satu",
                media_url: "episodes/photo.jpg",
                time: "23:17",
                attachments: [{ name: "x" }],
              },
              { sender: "me", text: "Dua" },
            ],
            next: "b",
          },
          {
            id: "b",
            type: "choice",
            text: "Jalan mana?",
            choices: [
              {
                text: "Depan",
                to: "endA",
                point: 2,
                responses: [
                  { sender: "them", text: "Tunggu aku" },
                  { sender: "me", text: "Baik" },
                ],
              },
              { text: "Samping", to: "c", point: -1 },
            ],
          },
          {
            id: "c",
            type: "send_photo",
            photo: "episodes/photo.jpg",
            next: "endB",
          },
        ],
        endings: {
          endA: { title: "Jendela", summary: "Terbuka" },
          endB: { title: "Privat", summary: "Tetap dijaga" },
        },
      },
    },
  });
test("canonical load preserves clock, date, apps, unknown fields, and rich messages", () => {
  const d = fixture();
  const round = normalizeModernDocument(JSON.parse(JSON.stringify(d)));
  assert.deepEqual(round, d);
  assert.equal(round.phone.device.start_minute, 1397);
  assert.equal(round.phone.apps.notes[0].body, "JENDELA");
  assert.equal(round.phone.apps.social.posts.length, 1);
  assert.equal(
    round.script.flow.scenes[0].messages[0].attachments[0].name,
    "x",
  );
  assert.equal(round.unknown_root.retain, true);
});
test("editing one scene and reordering preserve other apps and unknown scene fields", () => {
  const d = fixture();
  const n = updateScene(d, "a", { title: "Baru" });
  assert.equal(n.script.flow.scenes[0].title, "Baru");
  assert.deepEqual(n.phone, d.phone);
  assert.equal(n.script.flow.scenes[0].messages.length, 2);
  assert.equal(d.script.flow.scenes[0].title, undefined);
});
test("legacy checkpoint migration preserves scene metadata and app payloads", () => {
  const d = normalizeModernDocument(
    { phone_owner: "Laras", story_clock: "23:17" },
    {
      checkpoints: [
        {
          id: 1,
          scenes: [
            {
              id: "x",
              scene_type: "call",
              audio_url: "episodes/call.mp3",
              text: "Halo",
              custom: 1,
            },
            {
              id: "y",
              type: "chat",
              messages: [{ sender: "me", text: "Ya", delay_ms: 250 }],
            },
          ],
        },
      ],
      notes: [{ title: "Catatan" }],
    },
  );
  assert.equal(d.script.flow.scenes[0].type, "call");
  assert.equal(d.script.flow.scenes[0].audio_url, "episodes/call.mp3");
  assert.equal(d.script.flow.scenes[0].custom, 1);
  assert.equal(d.script.flow.scenes[0].next, "y");
  assert.equal(d.phone.apps.notes[0].title, "Catatan");
});
test("recovery is account/episode scoped data and corrupted payload cannot be applied", () => {
  assert.equal(readModernRecovery("{"), null);
  assert.equal(readModernRecovery("{}"), null);
  const d = fixture();
  assert.deepEqual(
    readModernRecovery(
      JSON.stringify({ document: d, revision: 4, updatedAt: "now" }),
    )?.document,
    d,
  );
});
test("scene add links prior linear scene and deletion repairs incoming targets", () => {
  let d = normalizeModernDocument({
    phone: { format_version: 2 },
    script: { format_version: 2, flow: { scenes: [] } },
  });
  d = addScene(d);
  const first = d.script.flow.scenes[0].id;
  d = addScene(d);
  const second = d.script.flow.scenes[1].id;
  assert.equal(d.script.flow.scenes[0].next, second);
  d = removeScene(d, second);
  assert.equal(d.script.flow.scenes[0].next, "");
  assert.equal(d.script.flow.start, first);
});
test("cast role change retains member metadata and unique IDs", () => {
  const d = fixture();
  const people = characterList(d.phone).map((p) => ({
    ...p,
    name: p.name + " edited",
    custom: 3,
  }));
  const phone = replaceCharacters(d.phone, people);
  assert.equal(phone.characters.owner.custom, 3);
  assert.equal(phone.device.owner, "Laras edited");
  assert.equal(characterList(phone).length, 2);
});
test("flow reveals all messages before moving to next scene", () => {
  const d = fixture();
  let st = initialModernFlow(d);
  st = stepModernFlow(d, st);
  assert.equal(st.scene_id, "a");
  assert.equal(st.history.length, 1);
  st = stepModernFlow(d, st);
  assert.equal(st.scene_id, "a");
  assert.equal(st.history.length, 2);
  st = stepModernFlow(d, st);
  assert.equal(st.scene_id, "b");
});
test("legacy tweet alias normalizes to the gated post-on-X action", () => {
  const d = normalizeModernDocument({
    phone: { format_version: 2 },
    script: {
      format_version: 2,
      flow: { start: "old-post", scenes: [{ id: "old-post", type: "tweet", text: "Post lama", next: "done" }, { id: "done", type: "ending" }] },
    },
  });
  assert.equal(d.script.flow.scenes[0].type, "post_on_x");
  let state = initialModernFlow(d);
  state = stepModernFlow(d, state);
  assert.equal(state.message_index, 1);
  assert.equal(stepModernFlow(d, state), state, "legacy post must wait for author action gate");
  state = acceptModernGate(d, state, "Dikirim pembaca");
  assert.deepEqual(state.gate_accepted, ["old-post"]);
  state = stepModernFlow(d, state);
  assert.equal(state.scene_id, "done");
  assert.equal(state.finished, true);
});
test("choice question gate, responses, points and explicit ending destination", () => {
  const d = fixture();
  let st = initialModernFlow(d);
  st = stepModernFlow(d, stepModernFlow(d, stepModernFlow(d, st)));
  assert.equal(chooseModernFlow(d, st, 0), st);
  st = stepModernFlow(d, st);
  st = chooseModernFlow(d, st, 0);
  assert.equal(st.points, 2);
  assert.equal(st.scene_id, "b");
  assert.equal(st.pending_target, "endA");
  assert.equal(st.responses.length, 2);
  assert.equal(chooseModernFlow(d, st, 0), st);
  st = stepModernFlow(d, st);
  assert.equal(st.history.at(-1)?.text, "Tunggu aku");
  assert.equal(st.scene_id, "b");
  st = stepModernFlow(d, st);
  assert.equal(st.history.at(-1)?.text, "Baik");
  st = stepModernFlow(d, st);
  assert.equal(st.finished, true);
  assert.equal(resolvedModernEnding(d, st)?.title, "Jendela");
});
test("photo gate requires matching selected photo; reload retains choice and progress", () => {
  const d = fixture();
  let st = initialModernFlow(d);
  for (let i = 0; i < 4; i++) st = stepModernFlow(d, st);
  st = chooseModernFlow(d, st, 1);
  st = stepModernFlow(d, st);
  assert.equal(st.scene_id, "c");
  assert.equal(stepModernFlow(d, st), st);
  assert.equal(acceptModernGate(d, st, "wrong"), st);
  st = acceptModernGate(d, st, "episodes/photo.jpg");
  const loaded = restoreModernFlow(d, JSON.parse(JSON.stringify(st)));
  assert.equal(loaded.points, -1);
  assert.equal(loaded.choices.b, 1);
  assert.deepEqual(loaded.gate_accepted, ["c"]);
  st = stepModernFlow(d, loaded);
  assert.equal(resolvedModernEnding(d, st)?.title, "Privat");
});
test("note unlock requires correct code and empty written actions cannot advance", () => {
  const d = fixture();
  d.script.flow.scenes = [
    { id: "n", type: "note_unlock", passcode: "JENDELA", next: "w" },
    { id: "w", type: "write_note" },
  ];
  d.script.flow.start = "n";
  let st = initialModernFlow(d);
  assert.equal(acceptModernGate(d, st, "x"), st);
  st = acceptModernGate(d, st, " jendela ");
  st = stepModernFlow(d, st);
  assert.equal(st.scene_id, "w");
  assert.equal(acceptModernGate(d, st, ""), st);
  st = acceptModernGate(d, st, "Isi pembaca");
  st = stepModernFlow(d, st);
  assert.equal(st.finished, true);
});

test("a send-photo scene can finish with only its own uploaded photo", () => {
  const d = fixture();
  d.phone.apps.photos = { sections: [] };
  d.script.photos = [];
  const scene = { id: "photo", type: "send_photo", photo: "  ", image_url: "/media/pintu.webp" };
  d.script.flow.scenes = [scene];
  d.script.flow.start = scene.id;
  const [photo] = modernPhotoChoices(d, scene);
  const flow = acceptModernGate(d, initialModernFlow(d), modernPhotoUrl(photo));
  assert.deepEqual(flow.gate_accepted, ["photo"]);
  assert.equal(stepModernFlow(d, flow).finished, true);
  d.phone.apps.photos = { sections: [{ photos: [{ url: scene.image_url, caption: "Pintu" }] }] };
  assert.deepEqual(modernPhotoChoices(d, scene), [{ url: scene.image_url, caption: "Pintu" }]);
});

test("blank imported message rows do not hide legacy scene text or ending destinations", () => {
  const d = normalizeModernDocument({
    phone: { format_version: 2 },
    script: {
      format_version: 2,
      endings: { final: { title: "Pulang" } },
      flow: { start: "hello", scenes: [{ id: "hello", type: "chat", text: " ", dialogue: "Halo", messages: [{}], next: "final" }] },
    },
  });
  const shown = stepModernFlow(d, initialModernFlow(d));
  assert.equal(shown.history[0].text, "Halo");
  assert.equal(resolvedModernEnding(d, stepModernFlow(d, shown)).title, "Pulang");
});

test("app access changes survive reopening and respect legacy aliases", () => {
  const d = fixture();
  d.phone.device.home_screen.hidden = ["safari"];
  d.phone.app_status = { messages: "locked", notes: "active" };
  assert.equal(modernAppStatus(d.phone, "chat"), "locked");
  assert.equal(modernAppStatus(d.phone, "browser"), "hidden");
  d.phone = withModernAppStatus(d.phone, "browser", "active");
  d.phone = withModernAppStatus(d.phone, "chat", "hidden");
  const reopened = normalizeModernDocument(JSON.parse(JSON.stringify(d)));
  assert.equal(modernAppStatus(reopened.phone, "safari"), "active");
  assert.equal(modernAppStatus(reopened.phone, "messages"), "hidden");
  assert.equal(modernAppStatus(reopened.phone, "notes"), "active");
});
test("fresh invalid saved scene resets to current start instead of stale node", () => {
  const d = fixture();
  assert.equal(
    restoreModernFlow(d, { scene_id: "deleted", points: 99 }).scene_id,
    "a",
  );
});
test("graph validates destinations into endings and rejects unknown target", () => {
  const d = fixture();
  assert.deepEqual(validateModernDocument(d), []);
  d.script.flow.scenes[1].choices[0].to = "missing";
  assert.ok(validateModernDocument(d).some((e) => e.includes("tidak ada")));
});

test("ending ranges and threshold have deterministic precedence", () => {
  const d = fixture();
  d.script.flow.ending_threshold = 3;
  const st = { ...initialModernFlow(d), finished: true, points: 1 };
  assert.equal(resolvedModernEnding(d, st)?.title, "Privat");
  st.points = 3;
  assert.equal(resolvedModernEnding(d, st)?.title, "Jendela");
  d.script.flow.endings.endB.min_points = 5;
  d.script.flow.endings.endB.max_points = 10;
  assert.equal(resolvedModernEnding(d, st), null);
  st.points = 8;
  assert.equal(resolvedModernEnding(d, st)?.title, "Privat");
  st.ending_id = "endA";
  assert.equal(resolvedModernEnding(d, st)?.title, "Jendela");
});

test('shared Go Flutter Web fixture is preserved and playable',()=>{const raw=JSON.parse(readFileSync(new URL('../../contracts/modern-studio-fixture.json',import.meta.url),'utf8'));const d=normalizeModernDocument(raw);assert.equal(d.phone.device.start_minute,0);assert.equal(d.phone.apps.mail.messages[0].id,'mail1');assert.equal(d.phone.apps.voice.memos[0].transcript,'Bring tickets');assert.equal(d.meta_extension.preserved,true);assert.deepEqual(d.script.future_script,{retain:['a','b']});let st=initialModernFlow(d);st=stepModernFlow(d,stepModernFlow(d,stepModernFlow(d,st)));st=chooseModernFlow(d,st,1);st=stepModernFlow(d,st);assert.equal(resolvedModernEnding(d,st)?.title,'At the station');assert.deepEqual(normalizeModernDocument(JSON.parse(JSON.stringify(d))),d);});

test("Q13-05 choice reply deduplicates identical owner echo in responses and target scene", () => {
  const d = normalizeModernDocument({
    phone: {
      format_version: 2,
      characters: {
        owner: { id: "rani", name: "Rani", role: "owner" },
        companion: { id: "dimas", name: "Dimas", role: "companion" },
      },
    },
    script: {
      format_version: 2,
      flow: {
        start: "c1",
        scenes: [
          {
            id: "c1",
            type: "choice",
            text: "Apa keputusanmu?",
            choices: [
              {
                text: "Cek pesan lama dulu",
                to: "s2",
                responses: [
                  { sender: "me", text: "Cek pesan lama dulu" },
                  { sender: "them", text: "Oke, hati-hati." },
                ],
              },
              {
                text: "Langsung berangkat",
                to: "s3",
                responses: [],
              },
            ],
          },
          {
            id: "s2",
            type: "chat",
            messages: [{ sender: "them", text: "Sudah ketemu?" }],
          },
          {
            id: "s3",
            type: "chat",
            messages: [
              { sender: "rani", text: "Langsung berangkat" },
              { sender: "dimas", text: "Aku tunggu di depan." },
            ],
          },
        ],
      },
    },
  });
  // Branch 0: leading duplicate owner response is stripped cleanly
  let st = stepModernFlow(d, initialModernFlow(d));
  st = chooseModernFlow(d, st, 0, "Cek pesan lama dulu");
  st = stepModernFlow(d, st);
  assert.deepEqual(
    st.history.map((h) => h.text),
    ["Apa keputusanmu?", "Cek pesan lama dulu", "Oke, hati-hati."],
  );
  // Branch 1: leading duplicate owner message in target scene is skipped cleanly
  let st2 = stepModernFlow(d, initialModernFlow(d));
  st2 = chooseModernFlow(d, st2, 1, "Langsung berangkat");
  st2 = stepModernFlow(d, st2); // enter s3
  st2 = stepModernFlow(d, st2); // skips duplicate "Langsung berangkat", emits Dimas line
  assert.deepEqual(
    st2.history.map((h) => h.text),
    ["Apa keputusanmu?", "Langsung berangkat", "Aku tunggu di depan."],
  );
});
