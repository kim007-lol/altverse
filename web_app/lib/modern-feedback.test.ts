import{test}from'node:test';import assert from'node:assert/strict';import{modernIssues,friendlyModernError,isAuthorProRestrictionMessage}from'./modern-feedback.ts';import{normalizeModernDocument}from'./modern-document.ts';import{acceptModernGate,initialModernFlow}from'./modern-flow.ts';
test('draft permits unfinished graph while publish points to its precise scene and target field',()=>{const d=normalizeModernDocument({phone:{format_version:2,device:{}},script:{format_version:2,flow:{start:'c',scenes:[{id:'c',type:'choice',title:'Pintu',choices:[{text:'Masuk',to:''}]}]}}});assert.deepEqual(modernIssues(d),[]);const issue=modernIssues(d,true).find(i=>i.path.endsWith('.to'))!;assert.equal(issue.sceneId,'c');assert.equal(issue.step,2);assert.equal(issue.label,'Tujuan pilihan');assert.ok(issue.message.includes('Pintu'));});
test('invalid PIN maps to Detail step exact field without leaking technical schema terms',()=>{const d=normalizeModernDocument({phone:{format_version:2,device:{passcode:'ab12'}},script:{format_version:2}});const issue=modernIssues(d)[0];assert.equal(issue.path,'phone.device.passcode');assert.equal(issue.step,0);assert.equal(issue.message,'PIN cerita harus berisi 4 sampai 8 angka.');});
test('photo and empty chat publish failures include author action',()=>{const d=normalizeModernDocument({phone:{format_version:2},script:{format_version:2,flow:{scenes:[{id:'a',type:'chat',title:'Pembuka',messages:[],next:'b'},{id:'b',type:'send_photo',title:'Label lemari'}]}}});assert.equal(modernIssues(d,true).length,2);assert.ok(modernIssues(d,true).some(x=>x.action==='Pilih foto'));});
test('network statuses produce actionable Indonesian and never expose raw server errors',()=>{for(const statusCode of[401,403,409,413,422,429,500,503]){const msg=friendlyModernError({statusCode,message:'sql constraint internal stack error'});assert.ok(msg.length>25);assert.equal(msg.includes('sql'),false);}assert.ok(friendlyModernError({statusCode:409}).includes('perangkat lain'));});

test("incomplete media and choices can be saved as draft and get precise corrections before publish", () => {
  const d = normalizeModernDocument({
    phone: { format_version: 2, device: { passcode: "12" } },
    script: { format_version: 2, flow: { scenes: [
      { id: "opening", type: "chat", text: " ", messages: [{ sender: "me", text: " " }] },
      { id: "choice", type: "reply_choices", choices: [{ text: "  ", to: "" }] },
      { id: "image", type: "image", image_url: "  " },
      { id: "call", type: "incoming_call", messages: [{}], transcript: " " },
    ] } },
  });
  assert.deepEqual(modernIssues(d), []);
  assert.deepEqual(modernIssues(d, true).map(({ path }) => path), [
    "phone.device.passcode",
    "script.flow.scenes.opening.messages",
    "script.flow.scenes.choice.choices.0.text",
    "script.flow.scenes.choice.choices.0.to",
    "script.flow.scenes.image.photo",
    "script.flow.scenes.call.transcript",
  ]);
});

test("publish accepts legacy dialogue, media fallbacks, and authored nested call messages", () => {
  const d = normalizeModernDocument({
    phone: { format_version: 2 },
    script: { format_version: 2, flow: { scenes: [
      { id: "opening", type: "linear", text: " ", dialogue: "Halo" },
      { id: "photo", type: "photo", photo: " ", image_url: "/media/a.webp" },
      { id: "nested", type: "incoming_call", messages: [{ text: "Aku di sini" }] },
      { id: "audio", type: "call", audio_url: "/media/audio.mp3" },
      { id: "video", type: "facetime", video_url: "/media/video.mp4" },
      { id: "choice", type: "reply_choices", choices: [{ text: "Pulang", to: "ending" }] },
    ], endings: { ending: {} } } },
  });
  assert.deepEqual(modernIssues(d, true), []);
});

test('QC10 invalid media is caught during autosave, not deferred to publish', () => {
  const d = normalizeModernDocument({phone:{format_version:2},script:{format_version:2,flow:{scenes:[{id:'video',type:'youtube',video_url:'http://example.com/video'}]}}});
  const issues = modernIssues(d, false);
  assert.equal(issues.length, 1);
  assert.equal(issues[0].sceneId, 'video');
  assert.match(issues[0].message, /HTTPS/);
});

test("quota errors tell authors the actual limit and validation errors retain the requested correction", () => {
  for (const message of [
    "Akun gratis dibatasi maksimal 15 adegan per episode AU Modern. Aktifkan Author Pro untuk adegan tanpa batas.",
    "Audio panggilan telepon kustom memerlukan akun Author Pro.",
  ]) assert.equal(friendlyModernError({ statusCode: 403, message }), message);

  const message = "Alur cerita belum siap diterbitkan: Adegan Pintu membutuhkan foto.";
  assert.equal(friendlyModernError({ statusCode: 422, message }), message);
});

test("known Author Pro restrictions show upgrade action while unrelated access errors do not", () => {
  for (const message of [
    "Akun gratis dibatasi maksimal 3 episode untuk serial AU Modern. Aktifkan Author Pro untuk episode tanpa batas.",
    "Aplikasi chat kedua memerlukan akun Author Pro.",
    "Audio panggilan telepon kustom memerlukan akun Author Pro.",
    "Penjadwalan rilis episode otomatis khusus untuk akun Author Pro.",
    "Ekspor laporan CSV analitik khusus untuk akun Author Pro.",
    "Free accounts are limited to 15 scenes per AU Modern episode. Activate Author Pro for unlimited scenes.",
    "Free accounts are limited to 3 episodes per AU Modern series. Activate Author Pro for unlimited episodes.",
    "Custom phone call audio requires an Author Pro account. View Author Pro plans to upgrade.",
  ]) assert.equal(isAuthorProRestrictionMessage(message), true, message);
  assert.equal(
    friendlyModernError({
      statusCode: 403,
      message: "Free accounts are limited to 15 scenes per AU Modern episode. Activate Author Pro for unlimited scenes.",
    }),
    "Free accounts are limited to 15 scenes per AU Modern episode. Activate Author Pro for unlimited scenes.",
  );
  assert.equal(isAuthorProRestrictionMessage("Seri ini bukan milik Anda."), false);
});

test("Q12-05 warns when an ending or scene is placed after a terminal blackout", () => {
  const d = normalizeModernDocument({
    phone: { format_version: 2 },
    script: {
      format_version: 2,
      flow: {
        start: "s1",
        scenes: [
          { id: "s1", type: "chat", title: "Pembuka", messages: [{ sender: "me", text: "Halo" }], next: "s2" },
          { id: "s2", type: "blackout", title: "Layar padam", text: "Gelap" },
          { id: "s3", type: "ending", title: "Akhir: Pesan Pertama", text: "Tamat" },
        ],
      },
    },
  });
  const issues = modernIssues(d, true);
  const orphan = issues.find((i) => i.path === "script.flow.scenes.s3.unreachable");
  assert.ok(orphan, "expected unreachable issue for ending placed after blackout");
  assert.equal(orphan.sceneId, "s3");
  assert.match(orphan.message, /Layar padam/);
});

test("Q12-06 note_unlock appends unlocked note text into visible flow history", () => {
  const d = normalizeModernDocument({
    phone: {
      format_version: 2,
      apps: { notes: [{ id: "n1", title: "Catatan Dimas", body: "Temui aku di stasiun jam 8." }] },
    },
    script: {
      format_version: 2,
      flow: {
        start: "nu1",
        scenes: [
          {
            id: "nu1",
            type: "note_unlock",
            title: "Catatan terkunci Dimas",
            note_id: "n1",
            passcode: "pesanpertama",
            note_text: "Isi rahasia catatan Dimas.",
          },
        ],
      },
    },
  });
  const flow = initialModernFlow(d);
  assert.equal(acceptModernGate(d, flow, "salah"), flow);
  const unlocked = acceptModernGate(d, flow, "pesanpertama");
  assert.ok(unlocked.gate_accepted.includes("nu1"));
  const noteBubble = unlocked.history.find((h) => h.id === "nu1:note_unlock");
  assert.ok(noteBubble, "expected unlocked note bubble in history");
  assert.equal(noteBubble.kind, "note_unlock");
  assert.equal(noteBubble.text, "Isi rahasia catatan Dimas.");
});
