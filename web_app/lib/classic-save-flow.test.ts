import { test } from "node:test";
import assert from "node:assert/strict";
import {
  saveClassicEpisode,
  lockClassicRatio,
  type ClassicSaveDependencies,
} from "./classic-save-flow.ts";
import { duplicateClassicPanel, type ClassicPanelRecord } from "./classic-studio-logic.ts";
const panel = (id: string, uid?: string): ClassicPanelRecord => ({
  client_uid: id,
  panel_uid: uid,
  sort_order: 1,
  mode: "chat",
  skin: "whatsapp",
  theme: "light",
  aspect_ratio: "4:5",
  doc_json: {
    messages: [],
    statusBar: { time: "23:17", battery: 24, network: "Wi-Fi", carrier: "" },
  },
  needs_rerender: true,
});
function fixture(initial: ClassicPanelRecord[] = []) {
  let rows = initial;
  let local: ClassicPanelRecord[] = [];
  let creates = 0;
  let failSave = 0;
  let failReorder = false;
  let failRender = false;
  let failSettings = false;
  let failDelete = false;
  let mismatch = false;
  let mismatchContent = false;
  let renders = 0;
  const known = new Set(initial.map((p) => p.panel_uid!));
  const deps: ClassicSaveDependencies = {
    settings: async () => ({
      success: !failSettings,
      message: "settings failed",
    }),
    save: async (p) => {
      if (failSave && p.client_uid === "two") return null;
      const uid = p.panel_uid || "server-" + ++creates;
      const result = {
        ...p,
        panel_uid: uid,
        doc_hash: "hash-" + p.client_uid,
        render_status: "stale",
      };
      rows = [...rows.filter((x) => x.panel_uid !== uid), result];
      return result;
    },
    remove: async (uid) => {
      if (failDelete) return { success: false, message: "delete failed" };
      rows = rows.filter((p) => p.panel_uid !== uid);
      return { success: true };
    },
    reorder: async (uids) => {
      if (failReorder) return { success: false, message: "reorder failed" };
      rows = uids.map((uid) => rows.find((p) => p.panel_uid === uid)!);
      return { success: true };
    },
    render: async (p) => {
      renders++;
      if (failRender) throw new Error("render failed");
      const result = {
        ...p,
        render_status: "rendered",
        render_r2_key: "classic/" + p.panel_uid + ".png",
        rendered_doc_hash: p.doc_hash,
        needs_rerender: false,
      };
      rows = rows.map((x) => (x.panel_uid === p.panel_uid ? result : x));
      return result;
    },
    read: async () => (mismatch ? [] : mismatchContent ? rows.map((p,index)=>index===0?{...p,doc_json:{...p.doc_json,caption:"Unexpected server edit"}}:p) : rows),
    checkpoint: (p) => {
      local = p;
    },
  };
  return {
    known,
    deps,
    get local() {
      return local;
    },
    get rows() {
      return rows;
    },
    get creates() {
      return creates;
    },
    get renders() { return renders; },
    setFailSave: (v: number) => (failSave = v),
    setFailReorder: (v: boolean) => (failReorder = v),
    setFailRender: (v: boolean) => (failRender = v),
    setFailSettings: (v: boolean) => (failSettings = v),
    setFailDelete: (v: boolean) => (failDelete = v),
    setMismatch: (v: boolean) => (mismatch = v),
    setMismatchContent: (v: boolean) => (mismatchContent = v),
  };
}
test("confirmed Quick Upload UID is updated instead of creating another record", async () => {
  const p = panel("upload", "imported");
  const f = fixture([p]);
  await saveClassicEpisode([p], f.known, "4:5", f.deps);
  assert.equal(f.creates, 0);
  assert.equal(f.rows.length, 1);
  assert.equal(f.rows[0].panel_uid, "imported");
});

test("duplicating a rendered panel creates and renders a separate server slide", async () => {
  const original = { ...panel("original", "existing"), render_status: "rendered", render_r2_key: "classic/original.webp", rendered_doc_hash: "original-hash" };
  const copy = duplicateClassicPanel(original);
  assert.equal(copy.panel_uid, undefined);
  assert.equal(copy.render_r2_key, undefined);
  assert.equal(copy.rendered_doc_hash, undefined);
  assert.notEqual(copy.client_uid, original.client_uid);
  const f = fixture([original]);
  const saved = await saveClassicEpisode([original, copy], f.known, "4:5", f.deps);
  assert.equal(f.creates, 1);
  assert.equal(new Set(saved.map(p => p.panel_uid)).size, 2);
  assert.ok(saved.every(p => p.render_status === "rendered"));
  assert.deepEqual(original.doc_json, copy.doc_json);
  assert.notEqual(original.doc_json, copy.doc_json);
});
test("partial create failure checkpoints UID and retry creates only missing panel", async () => {
  const f = fixture();
  f.setFailSave(1);
  await assert.rejects(
    saveClassicEpisode([panel("one"), panel("two")], f.known, "4:5", f.deps),
  );
  assert.equal(f.creates, 1);
  assert.equal(f.local[0].panel_uid, "server-1");
  assert.ok(f.known.has("server-1"));
  f.setFailSave(0);
  await saveClassicEpisode(f.local, f.known, "4:5", f.deps);
  assert.equal(f.creates, 2);
  assert.equal(f.rows.length, 2);
});
test("render failure retains identities and retry never creates replacement panels", async () => {
  const f = fixture();
  f.setFailRender(true);
  await assert.rejects(
    saveClassicEpisode([panel("one")], f.known, "4:5", f.deps),
    /render failed/,
  );
  f.setFailRender(false);
  await saveClassicEpisode(f.local, f.known, "4:5", f.deps);
  assert.equal(f.creates, 1);
  assert.equal(f.rows[0].panel_uid, "server-1");
});
test("settings failure prevents panel writes and does not claim success", async () => {
  const f = fixture();
  f.setFailSettings(true);
  await assert.rejects(
    saveClassicEpisode([panel("one")], f.known, "4:5", f.deps),
    /Pengaturan episode belum tersimpan/,
  );
  assert.equal(f.creates, 0);
});
test("reorder and delete failures stop before render confirmation", async () => {
  const f = fixture([panel("old", "old")]);
  f.setFailDelete(true);
  await assert.rejects(
    saveClassicEpisode([panel("new")], f.known, "4:5", f.deps),
    /Slide yang dihapus belum tersinkron/,
  );
  assert.ok(f.known.has("old"));
  f.setFailDelete(false);
  f.setFailReorder(true);
  await assert.rejects(
    saveClassicEpisode(f.local, f.known, "4:5", f.deps),
    /Urutan slide belum tersimpan/,
  );
});
test("success requires read-back matching panel IDs and rendered state", async () => {
  const f = fixture();
  f.setMismatch(true);
  await assert.rejects(
    saveClassicEpisode([panel("one")], f.known, "4:5", f.deps),
    /belum cocok/,
  );
  assert.equal(f.local[0].render_status, "rendered");
});
test("episode ratio overrides story panels and preserves content", () => {
  const p = {
    ...panel("story"),
    mode: "story",
    skin: "ig_story",
    aspect_ratio: "9:16" as const,
    doc_json: { caption: "Keep me" },
  };
  const [locked] = lockClassicRatio([p], "4:5");
  assert.equal(locked.aspect_ratio, "4:5");
  assert.equal(locked.doc_json.aspectRatio, "4:5");
  assert.equal(locked.doc_json.caption, "Keep me");
  assert.equal(locked.needs_rerender, true);
  assert.equal(p.aspect_ratio, "9:16");
});

test("native AI save confirms document content and order without rendering or clearing stale images",async()=>{
  const one=panel("one","first"),two=panel("two","second"),f=fixture([one,two]);
  one.doc_json.messages=[{id:"m1",senderId:"me",isMe:true,text:"Saved author text"}];
  const confirmed=await saveClassicEpisode([two,one],f.known,"4:5",f.deps,{render:false});
  assert.equal(f.renders,0);assert.deepEqual(confirmed.map(p=>p.panel_uid),["second","first"]);
  assert.equal(confirmed[1].doc_json.messages?.[0].text,"Saved author text");
  assert.ok(confirmed.every(p=>p.needs_rerender&&p.render_status==="stale"));assert.deepEqual(f.local,confirmed);
  assert.deepEqual([...f.known],["second","first"]);
  const rendered=await saveClassicEpisode(confirmed,f.known,"4:5",f.deps);
  assert.equal(f.renders,2);assert.ok(rendered.every(p=>p.render_status==="rendered"&&!p.needs_rerender));
});

test("native document-only save rejects mismatched read-back and retains recoverable checkpoint",async()=>{
  const f=fixture();f.setMismatchContent(true);
  await assert.rejects(saveClassicEpisode([panel("one")],f.known,"4:5",f.deps,{render:false}),/belum cocok/);
  assert.equal(f.renders,0);assert.equal(f.local[0].panel_uid,"server-1");assert.ok(f.local[0].needs_rerender);
  f.setMismatchContent(false);await saveClassicEpisode(f.local,f.known,"4:5",f.deps,{render:false});
  assert.equal(f.creates,1);assert.equal(f.renders,0);
});

test("native document-only partial save retains stable IDs and retries only the missing panel",async()=>{
  const f=fixture();f.setFailSave(1);
  await assert.rejects(saveClassicEpisode([panel("one"),panel("two")],f.known,"4:5",f.deps,{render:false}));
  assert.equal(f.local[0].panel_uid,"server-1");assert.equal(f.creates,1);assert.equal(f.renders,0);
  f.setFailSave(0);await saveClassicEpisode(f.local,f.known,"4:5",f.deps,{render:false});
  assert.equal(f.creates,2);assert.equal(f.rows.length,2);assert.equal(f.renders,0);
});

test("read-back comparison ignores JSON property ordering while preserving every author value",async()=>{
  const f=fixture();const read=f.deps.read;f.deps.read=async()=>{const rows=await read();return rows?.map(p=>({...p,doc_json:Object.fromEntries(Object.entries(p.doc_json).reverse())}))||null;};
  const confirmed=await saveClassicEpisode([panel("one")],f.known,"4:5",f.deps,{render:false});
  assert.equal(confirmed.length,1);assert.equal(f.renders,0);
});

test("document-only read-back accepts API-injected matching metadata but rejects inconsistent values",async()=>{
  const f=fixture(),save=f.deps.save;
  f.deps.save=async p=>save({...p,doc_json:{...p.doc_json,theme:p.theme,aspectRatio:p.aspect_ratio}});
  const source=panel("one");source.doc_json.messages=[{id:"m",isMe:true,text:"Keep exactly this text"}];
  const confirmed=await saveClassicEpisode([source],f.known,"4:5",f.deps,{render:false});
  assert.equal(f.renders,0);assert.equal(confirmed[0].doc_json.theme,"light");assert.equal(confirmed[0].doc_json.messages?.[0].text,"Keep exactly this text");
  const read=f.deps.read;f.deps.read=async()=>{const rows=await read();return rows?.map(p=>({...p,doc_json:{...p.doc_json,theme:"dark"}}))||null;};
  await assert.rejects(saveClassicEpisode(confirmed,f.known,"4:5",f.deps,{render:false}),/belum cocok/);
});
