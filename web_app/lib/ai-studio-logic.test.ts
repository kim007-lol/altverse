import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { AI_BIBLE_FIELDS, AI_STAGES, AI_JOB_STATUSES, aiGuards, aiStateMatches, aiBibleError, aiRecapError, aiBlueprintError, editAIBeat, moveAIBeat, emptyAIBible, aiFriendlyError, aiTargetUnchanged, aiJobFinished, aiProposalCards, aiProviderReady, AI_GOALS, aiGoalRequest, aiQuotaForAction, aiCanRequest, aiCopy, type AIState, type AIBlueprint } from "./ai-studio-logic.ts";
const fixture = JSON.parse(readFileSync(new URL('../../contracts/ai-studio-fixture.json', import.meta.url), 'utf8')) as AIState;
test('configured provider health independently disables AI while preserving manual edits', () => {
  assert.equal(aiProviderReady(fixture), true);
  const unavailable = {...fixture, capabilities:{...fixture.capabilities,configured:true,available:false,availability:'exhausted'}};
  assert.equal(aiProviderReady(unavailable), false);
  assert.equal(unavailable.capabilities.can_apply, fixture.capabilities.can_apply);
  assert.match(aiFriendlyError('provider_unavailable'), /sibuk/);
  assert.match(aiFriendlyError('not_found'), /tidak ditemukan/);
  assert.equal(aiFriendlyError('not_found').includes('format'), false);
});
test('incomplete AI output has an actionable message without upstream details', () => {
  const message = aiFriendlyError('incomplete_output', 'sensitive-upstream-canary');
  assert.match(message, /terhenti sebelum selesai/);
  assert.match(message, /Drafmu belum diubah/);
  assert.match(message, /lebih singkat/);
  assert.doesNotMatch(message, /sensitive-upstream-canary|provider|token|6000|API/);
});
test('AI Web states, guards and bible follow the shared server contract', () => {
  const contract = JSON.parse(readFileSync(new URL('../../contracts/ai-studio-contract.json', import.meta.url), 'utf8'));
  assert.deepEqual(AI_STAGES, contract.stages); assert.deepEqual(AI_JOB_STATUSES, contract.job_statuses); assert.deepEqual(AI_BIBLE_FIELDS, contract.memory_bible_fields);
  assert.deepEqual(aiGuards(fixture), {expected_session_revision:1,expected_memory_revision:4,expected_canvas_fingerprint:'fixture-canvas-v1'});
  assert.equal(aiStateMatches(fixture,103,10),true); assert.equal(aiStateMatches(fixture,103,11),false); assert.equal(aiStateMatches(fixture,104,10),false);
});
test('blueprint edits invalidate approval and preserve stable beat ids', () => {
  const b: AIBlueprint = {title:'Next',summary:'',approved:true,beats:[{id:'a',title:'A',description:'First',type:'chat',character_keys:['laras']},{id:'b',title:'B',description:'Next',type:'chat',character_keys:[]}]};
  assert.equal(aiBlueprintError(b),''); const changed=editAIBeat(b,'a',{description:'Changed',id:'wrong'}); assert.equal(changed.approved,false); assert.equal(changed.beats[0].id,'a'); assert.equal(b.beats[0].description,'First');
  const moved=moveAIBeat(b,'b',-1); assert.equal(moved.approved,false); assert.equal(moved.beats[0].id,'b'); assert.equal(moveAIBeat(b,'a',-1),b);
  assert.match(aiBlueprintError({...b,beats:[]}),/1 sampai 12/);
});
test('manual memory is editable, stale canvas fails closed, and provider errors stay understandable', () => {
  assert.equal(emptyAIBible({pinned_notes:'Keep'}).pinned_notes,'Keep'); assert.equal(emptyAIBible().premise,'');
  assert.equal(aiTargetUnchanged('old','new'),false); assert.equal(aiTargetUnchanged('same','same'),true); assert.equal(aiTargetUnchanged('',''),false);
  assert.match(aiFriendlyError('provider_unconfigured'),/manual/); assert.match(aiFriendlyError('quota_exhausted'),/tetap/); assert.equal(aiJobFinished({id:'j',action:'chat',status:'running'}),false); assert.equal(aiJobFinished({id:'j',action:'chat',status:'failed'}),true);
  assert.match(aiFriendlyError('attachment_limit'),/unggahan screenshot/); assert.equal(aiFriendlyError('attachment_limit').includes('hari ini'),false);
});
test('proposal review exposes real Classic dialogue and Modern choices without a JSON editor',()=>{
  const classic={panels:[{skin:'imessage_glass',doc:{messages:[{text:'Jangan jawab dulu.'}]}}]};
  assert.deepEqual(aiProposalCards(classic)[0].lines,['Jangan jawab dulu.']);
  assert.deepEqual(aiProposalCards({scenes:[{title:'Pilihan',type:'choice',text:'Jawab?',choices:[{text:'Ya',to:'end'}]}]})[0].choices,['Ya → Another scene']);
  assert.equal(aiProposalCards({unknown:'text'}).length,0);
});

test('manual AI fields validate the same character boundaries as Go before saving',()=>{
  assert.equal(aiBibleError(emptyAIBible({premise:'😀'.repeat(4000)})),'');
  assert.match(aiBibleError(emptyAIBible({premise:'a'.repeat(4001)})),/4.000/);
  assert.match(aiBibleError(emptyAIBible({premise:'a'.repeat(4000),tone:'a'.repeat(4000),world_rules:'a'.repeat(4000),pinned_notes:'a'})),/12.000/);
  assert.equal(aiRecapError('😀'.repeat(1600),'a'.repeat(2400)),'');
  assert.match(aiRecapError('a'.repeat(1601),'Penutup'),/1.600/);
  assert.match(aiRecapError('Ringkasan','a'.repeat(2401)),/2.400/);
  const b: AIBlueprint={title:'Alur',summary:'',approved:false,beats:[{id:'b1',title:'Bagian',description:'Isi',type:'chat',character_keys:[]}]};
  assert.match(aiBlueprintError({...b,title:'a'.repeat(121)}),/120/);
  assert.match(aiBlueprintError({...b,summary:'a'.repeat(1601)}),/1.600/);
  assert.match(aiBlueprintError({...b,beats:[{...b.beats[0],title:'a'.repeat(121)}]}),/120/);
  assert.match(aiBlueprintError({...b,beats:[{...b.beats[0],description:'a'.repeat(1601)}]}),/1.600/);
});

test('four explicit goals use the current brief and correct transport contract',()=>{
  assert.deepEqual(AI_GOALS,['ideas','continue','plan','polish']);
  assert.deepEqual(aiGoalRequest('ideas','  My exact idea  '),{action:'chat',body:{message:'My exact idea'}});
  for(const goal of ['continue','plan'] as const)assert.deepEqual(aiGoalRequest(goal,'My exact direction'),{action:'chat',body:{message:'My exact direction',intent:'blueprint'}});
  assert.deepEqual(aiGoalRequest('polish','Keep every speaker','scene-7'),{action:'inline-assist',body:{target_id:'scene-7',instruction:'Keep every speaker'}});
  assert.throws(()=>aiGoalRequest('ideas','  '));assert.throws(()=>aiGoalRequest('polish','Polish'));
});

test('action gates use real buckets, active jobs, capabilities and remaining canvas capacity',()=>{
  assert.equal(aiQuotaForAction(fixture,'chat'),fixture.quota.chat);
  for(const action of ['prepare','generate','inline','inline-assist'])assert.equal(aiQuotaForAction(fixture,action),fixture.quota.apply);
  assert.equal(aiQuotaForAction(fixture,'digest'),fixture.quota.digest);
  const state=structuredClone(fixture);state.canvas.max_new_units=0;
  assert.equal(aiCanRequest(state,'prepare'),false);assert.equal(aiCanRequest(state,'chat'),true);assert.equal(aiCanRequest(state,'inline-assist'),true);
  delete state.canvas.max_new_units;assert.equal(aiCanRequest(state,'prepare'),true);
  state.quota.apply.remaining=0;assert.equal(aiCanRequest(state,'inline-assist'),false);assert.equal(aiCanRequest(state,'chat'),true);
  state.session.active_job={id:'j',action:'chat',status:'running'};assert.equal(aiCanRequest(state,'chat'),false);
  state.session.active_job.status='failed';assert.equal(aiCanRequest(state,'chat'),true);
  state.capabilities.can_digest=false;assert.equal(aiCanRequest(state,'digest'),false);
});

test('semantic previews preserve long calls, all panels, speaker names, media and branch responses',()=>{
  const transcript=Array.from({length:65},(_,i)=>({sender:i%2?'other':'hero',text:`Line ${i+1}`}));
  const content={scenes:[{type:'call',title:'Call',transcript,audio_url:'owned/call.mp3',next:'choice'},{type:'choice',text:'Reply?',choices:[{text:'Yes',to:'ending',responses:[{sender:'hero',text:'I will.'}]}]},{type:'mail',mail:{subject:'Letter',body:'Meet at noon.'}},{type:'photo',photo:'owned/photo.jpg'}]};
  const cards=aiProposalCards(content,{hero:'Laras',other:'Arka'});
  assert.equal(cards.length,4);assert.equal(cards[0].lines.length,65);assert.equal(cards[0].lines[0],'Laras: Line 1');assert.equal(cards[0].lines[64],'Laras: Line 65');
  assert.deepEqual(cards[0].media,['owned/call.mp3']);assert.match(cards[1].choices[0],/Yes → Another scene\nLaras: I will\./);assert.deepEqual(cards[2].lines,['Meet at noon.','Letter']);assert.deepEqual(cards[3].media,['owned/photo.jpg']);assert.ok(cards.every(card=>card.readable));
  assert.equal(aiProposalCards({panels:Array.from({length:17},(_,i)=>({mode:'chat',doc:{messages:[{senderId:'hero',text:`Panel ${i}`,photos:['owned/a.jpg','owned/b.jpg']}]}}))},{hero:'Laras'}).length,17);
  assert.equal(aiProposalCards({scenes:[{type:'unknown',unknown:'cannot preview'}]})[0].readable,false);
});

test('AI copy defaults to English and switches messages without translating authored content',()=>{
  assert.equal(aiCopy('Rencana episode'),'Episode plan');assert.equal(aiCopy('Rencana episode','id'),'Rencana episode');
  assert.equal(aiCopy('Target: {target}. Polesan mencakup seluruh slide atau adegan terpilih, termasuk dialognya.','en',{target:'Laras'}),'Target: Laras. Polishing covers the entire selected slide or scene, including its dialogue.');
  assert.equal(aiCopy('Plan saved; it is not approved yet.','id'),'Rencana tersimpan; belum disetujui.');
  assert.match(aiCopy(aiFriendlyError('canvas_limit_reached')),/scene or plan limits/);
  assert.equal(aiCopy('Judul cerita asli'),'Judul cerita asli');
});

test('legacy speaker references and plan connections use human fallbacks instead of internal IDs',()=>{
  const cards=aiProposalCards({scenes:[{type:'chat',messages:[{sender:'hidden-cast-key',text:'Halo'},{sender:'hidden-cast-key',text:'Still here'},{senderId:'c_laras',sender:'Laras',text:'Classic readable fallback'},{sender:'hidden-other',sender_name:'Arka',text:'Explicit name'}],next:'hidden-node'}]});
  assert.deepEqual(cards[0].lines,['Saved character 1: Halo','Saved character 1: Still here','Laras: Classic readable fallback','Arka: Explicit name']);
  assert.deepEqual(cards[0].choices,['→ Another scene']);assert.doesNotMatch(cards[0].lines.join('\n'),/hidden-|c_laras/);
  assert.equal(aiProposalCards({scenes:[{type:'chat',messages:[{sender:'hidden',text:'Halo'}]}]}, {}, [],'id')[0].lines[0],'Tokoh tersimpan 1: Halo');
});

test('Classic canonical post, narration and extended panel documents remain readable in proposal review',()=>{
  const cards=aiProposalCards({panels:[{mode:'post',doc:{postText:'The actual post',quotePost:{body:'Quoted text',imageUrl:'owned/quote.jpg'}}},{mode:'narration',doc:{sceneHeader:'Night',paragraphs:['First paragraph','Second paragraph']}},{mode:'story_notes',doc:{notes:[{name:'Laras',note:'An actual note'}],replyText:'An actual reply'}},{mode:'corpo',doc:{subject:'Meeting',emails:[{senderName:'Arka',body:'Meet at noon.',attachmentName:'Invitation.pdf'}]}},{mode:'inbox',doc:{inboxRows:[{name:'Laras',preview:'Wait for my call.'}]}},{mode:'live',doc:{titleText:'Live title',liveComments:[{author:'Arka',text:'Live comment'}]}},{mode:'profile',doc:{bio:'Short bio',gridPhotos:[{caption:'Photo caption',url:'owned/photo.jpg'}]}}]});
  assert.equal(cards.length,7);assert.ok(cards.every(card=>card.readable));
  for(const text of ['The actual post','Quoted text','First paragraph','Second paragraph','Laras: An actual note','An actual reply','Arka: Meet at noon.','Arka: Invitation.pdf','Laras: Wait for my call.','Arka: Live comment','Photo caption'])assert.ok(cards.some(card=>card.lines.includes(text)),text);
  assert.ok(cards[0].media.includes('owned/quote.jpg'));assert.ok(cards[6].media.includes('owned/photo.jpg'));
});

test('Q13 character label resolution resolves Classic display names and me/them without leaking opaque IDs',()=>{
  const cards=aiProposalCards(
    {panels:[{mode:'chat',doc:{messages:[{senderId:'me',text:'Halo'},{senderId:'them',text:'Iya'},{senderId:'Aru',text:'Aku di sini'},{senderId:'opaque_xyz_99',text:'Rahasia'}]}}]},
    {c_aru:'Aru'},
    [],
    'id',
  );
  assert.deepEqual(cards[0].lines,['Kamu: Halo','Lawan bicara: Iya','Aru: Aku di sini','Tokoh tersimpan 1: Rahasia']);
});
